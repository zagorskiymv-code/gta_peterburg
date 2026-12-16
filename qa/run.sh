#!/usr/bin/env bash
# Scratch CI only. No user paths, secrets, workflow writes or paid hardware.
set -euo pipefail
out="$RUNNER_TEMP/measure"
engine="$RUNNER_TEMP/godot"
probe="$GITHUB_WORKSPACE/probe/qa"
mkdir -p "$out"
check_log() {
  local log="$1"
  if grep -E 'SCRIPT ERROR|SHADER ERROR|ERROR:' "$log"; then return 1; fi
}
isolate() {
  local key="$1"
  export M1_RELEASE_SANDBOX="$RUNNER_TEMP/profiles/$key"
  export HOME="$M1_RELEASE_SANDBOX" XDG_DATA_HOME="$M1_RELEASE_SANDBOX/data"
  export XDG_CONFIG_HOME="$M1_RELEASE_SANDBOX/conf" XDG_CACHE_HOME="$M1_RELEASE_SANDBOX/cache"
  mkdir -p "$HOME" "$XDG_DATA_HOME" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
}
test "$("$engine" --version | head -1)" = '4.7.2.stable.official.ed1daf0bf'
test "$(git -C base rev-parse HEAD)" = "$BASE_SHA"
test "$(git -C game rev-parse HEAD)" = "$GAME_SHA"
test "$(git -C base rev-parse 'HEAD^{tree}')" = "$BASE_TREE"
test "$(git -C game rev-parse 'HEAD^{tree}')" = "$GAME_TREE"
for rev in base game; do
  printf '%s\n' "$rev $(git -C "$rev" rev-parse HEAD) $(git -C "$rev" rev-parse 'HEAD^{tree}')" >> "$out/revisions.txt"
  isolate "$rev-import"
  "$engine" --headless --path "$rev" --import > "$out/$rev-import.log" 2>&1 || { tail -100 "$out/$rev-import.log"; exit 1; }
  check_log "$out/$rev-import.log"
done
if [[ $RUNNER_OS == Linux ]]; then
  export VK_ICD_FILENAMES
  VK_ICD_FILENAMES="$(ls /usr/share/vulkan/icd.d/lvp_icd*.json | head -1)"
  lscpu | grep -E 'CPU\(s\):|Model name' > "$out/chip.txt"
else
  uname -m > "$out/chip.txt"
  sysctl -n machdep.cpu.brand_string hw.model >> "$out/chip.txt"
  system_profiler SPDisplaysDataType >> "$out/chip.txt" || true
fi
cat "$out/chip.txt"
if [[ $SET == optics ]]; then
  for backend in vulkan opengl3; do
    method=forward_plus
    if [[ $backend == opengl3 ]]; then method=gl_compatibility; fi
    for rev in base game; do
      isolate "$rev-optics-$backend"
      tests=(rain_contact_pixels)
      if [[ $backend == vulkan ]]; then tests+=(window_lights); fi
      for test in "${tests[@]}"; do
        log="$out/$rev-$backend-$test.log"
        timeout 190 xvfb-run -a -s '-screen 0 1280x720x24' "$engine" --path "$rev" --fixed-fps 60 --audio-driver Dummy --windowed --resolution 960x540 --disable-vsync --rendering-method "$method" --rendering-driver "$backend" --script "res://scripts/tools/test_$test.gd" -- --out="$out/$rev-$backend-$test" > "$log" 2>&1 || { cat "$log"; exit 1; }
        tail -10 "$log"
        check_log "$log"
      done
    done
  done
  exit
fi
if [[ $SET == arm-abba ]]; then
  for leg in 01 02; do
    order=(base game)
    if [[ $leg == 02 ]]; then order=(game base); fi
    for rev in "${order[@]}"; do
      isolate "$rev-$leg"
      "$engine" --headless --path "$rev" --fixed-fps 60 --audio-driver Dummy --script "$probe/m1bench.gd" -- \
        --preset=3 --native=0 --probe=1 --cpu-steps=1 --views="$probe/views.json" \
        --filter=admiralty,nevsky,sadovaya,night,downpour,vasilievsky,petersburg,forest \
        --warm=23 --frames=72 --repeats=3 --proxy-cache="$RUNNER_TEMP/cache-$rev" \
        --out="$out/$leg/$rev" 2>&1 | tee "$out/$leg-$rev.log"
      check_log "$out/$leg-$rev.log"
    done
    echo "ARM_ABBA_LEG $leg"
    python3 "$probe/compare.py" "$out/$leg"
  done
  exit
fi
if [[ $SET == vk-* || $SET == arm-* ]]; then
  filter=""
  res=1280x720
  frames=16
  reps=2
  warm=14
  order=(base game)
  reference=""
  cmd=()
  case "$SET" in
    vk-preflight) filter=merchant-gate,merchant-gate-rain,rental-gate,rental-inside,downpour; frames=8; reps=1; warm=8;;
    vk-reference-080|vk-reference-060)
      if [[ $SET == vk-reference-080 ]]; then reference=0.8; else reference=0.6; fi
      filter=nevsky,downpour,forest,merchant-gate,merchant-gate-rain,rental-inside
      frames=3; reps=1; warm=5;;
    vk-safe1080) res=1920x1080; filter=nevsky,downpour,merchant-gate,rental-gate,rental-inside; frames=4; reps=1; warm=6;;
    vk-safe-*) filter=nevsky,downpour,merchant-gate,rental-gate,rental-inside; frames=5; reps=1; warm=6;;
    vk-low|vk-medium|vk-adaptive) filter=admiralty,nevsky,sadovaya,night,downpour,forest,merchant-gate,merchant-gate-rain,rental-gate,rental-inside;;
    vk-high) filter=admiralty,nevsky,sadovaya,night,downpour,vasilievsky,forest,merchant-gate,merchant-gate-rain,rental-gate,rental-inside;;
    vk-ultra1080) res=1920x1080; filter=nevsky,downpour,winter,isaac,merchant-gate,merchant-gate-rain,rental-gate,rental-inside; frames=12; warm=10;;
    vk-gl) filter=downpour,winter,merchant-gate,rental-gate; frames=8; reps=1; warm=10;;
  esac
  case "$SET" in vk-medium|vk-high|vk-ultra1080|arm-26) order=(game base);; esac
  if [[ $SET == vk-* ]]; then
    method=forward_plus
    renderer=vulkan
    if [[ $SET == vk-gl ]]; then method=gl_compatibility; renderer=opengl3; fi
    cmd=(timeout 1400 xvfb-run -a -s '-screen 0 2048x1200x24' "$engine"
         --disable-vsync --windowed --resolution "$res" --rendering-method "$method" --rendering-driver "$renderer")
    extras=()
  else
    # macOS standard runners are virtual. Test actual gameplay simulation but
    # do not confuse a guest's virtual adapter with a real M1 Metal GPU.
    cmd=("$engine" --headless)
    extras=(--probe=1 --cpu-steps=1)
    warm=25
    frames=96
    reps=3
    filter=admiralty,nevsky,sadovaya,night,downpour,vasilievsky,petersburg,forest,merchant-gate,rental-inside
  fi
  for rev in "${order[@]}"; do
    isolate "$rev-$SET"
    "${cmd[@]}" --path "$rev" --fixed-fps 60 --audio-driver Dummy --script "$probe/m1bench.gd" -- \
      --preset="$TIER" --native=0 --filter="$filter" --views="$probe/views.json" --warm="$warm" --frames="$frames" --repeats="$reps" \
      --proxy-cache="$RUNNER_TEMP/cache-$rev" --out="$out/$rev" --adaptive-reference-scale="$reference" "${extras[@]}" 2>&1 | tee "$out/$rev.log"
    check_log "$out/$rev.log"
  done
  if [[ $RUNNER_OS == Linux ]]; then /usr/bin/python3 "$probe/compare.py" "$out"; else python3 "$probe/compare.py" "$out"; fi
  exit
fi
if [[ $SET == menu ]]; then
  for rev in base game; do
    for target in free:0 free:1 free:2 free:3 free:4 story:3 continue:3; do
      mode="${target%:*}"
      tier="${target#*:}"
      isolate "$rev-$mode-$tier"
      if [[ $mode == continue ]]; then
        dir="$XDG_DATA_HOME/godot/app_userdata/GTA_PETERSBURG"
        mkdir -p "$dir"
        cp "$RUNNER_TEMP/profiles/base-story-3/data/godot/app_userdata/GTA_PETERSBURG/missions.cfg" "$dir/"
      fi
      timeout 240 "$engine" --headless --path "$rev" --fixed-fps 60 --audio-driver Dummy --script "$probe/menu.gd" -- "$mode" "$tier" > "$out/$rev-$mode-$tier.log" 2>&1 || { cat "$out/$rev-$mode-$tier.log"; exit 1; }
      check_log "$out/$rev-$mode-$tier.log"
      grep '^PRESET_MENU' "$out/$rev-$mode-$tier.log"
    done
  done
  exit
fi
if [[ $SET == fixture-gates ]]; then
  for rev in base game; do
    for test in traffic_interactions horse_carriages; do
      isolate "$rev-fixture-$test"
      log="$out/$rev-$test.log"
      timeout 380 "$engine" --headless --path "$rev" --fixed-fps 60 --frame-delay 1 --audio-driver Dummy \
        --script "$GITHUB_WORKSPACE/game/scripts/tools/test_$test.gd" > "$log" 2>&1 || { cat "$log"; exit 1; }
      tail -15 "$log"
      check_log "$log"
    done
  done
  exit
fi
case "$SET" in
  world-gates)
    checks=(center_1899 capital1899 region_1899 island_residential performance_streaming gas_pool_masks district_compounds static_depth_mesh)
    if [[ -f game/scripts/tools/test_resident_court_occlusion.gd ]]; then checks+=(resident_court_occlusion); fi
    ;;
  mobility-safe)
    checks=(mobility_equivalence traffic_visual_lod district_traffic human_crowd horse_stride bridge_wheel_contact bicycle_controls)
    ;;
  mobility-gates)
    checks=(mobility_equivalence traffic_visual_lod district_traffic human_crowd horse_stride horse_carriages bridge_wheel_contact bicycle_controls)
    ;;
  *) echo "Unexpected job $SET"; exit 2;;
esac
failed=0
for t in "${checks[@]}"; do
  isolate "game-$t"
  args=()
  if [[ "$t" == center_1899 ]]; then args=(menu); fi
  timeout 380 "$engine" --headless --path game --fixed-fps 60 --frame-delay 1 --audio-driver Dummy --script "res://scripts/tools/test_$t.gd" -- "${args[@]}" --proxy-cache="$RUNNER_TEMP/cache-$t" > "$out/$t.log" 2>&1 || failed=1
  tail -12 "$out/$t.log"
  check_log "$out/$t.log" || failed=1
done
if [[ $SET == mobility-gates ]]; then
  for rev in base game; do
    isolate "$rev-traffic-interactions"
    log="$out/$rev-traffic-interactions.log"
    code=0
    timeout 380 "$engine" --headless --path "$rev" --fixed-fps 60 --frame-delay 1 --audio-driver Dummy \
      --script res://scripts/tools/test_traffic_interactions.gd > "$log" 2>&1 || code=$?
    grep -E '^TRAFFIC INTERACTIONS:' "$log" || failed=1
    printf '%s\n' "$code" > "$out/$rev-traffic-exit.txt"
    grep -E '^(ERROR:|SCRIPT ERROR)' "$log" > "$out/$rev-traffic-errors.txt" || true
    if [[ $code -gt 1 ]] || grep -q '^SCRIPT ERROR' "$log"; then failed=1; fi
  done
  if cmp -s "$out/base-traffic-errors.txt" "$out/game-traffic-errors.txt" &&
     cmp -s "$out/base-traffic-exit.txt" "$out/game-traffic-exit.txt"; then
    echo "Stock/current interaction assertion outcomes match:"
    cat "$out/game-traffic-errors.txt"
  else
    diff -u "$out/base-traffic-errors.txt" "$out/game-traffic-errors.txt" || true
    failed=1
  fi
fi
exit "$failed"
