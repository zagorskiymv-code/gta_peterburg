#!/usr/bin/env bash
# Scratch verification branch only; no secrets or production workflow changes.
set -euo pipefail
out="$RUNNER_TEMP/measure"
engine="$RUNNER_TEMP/godot"
probe="$GITHUB_WORKSPACE/probe/qa"
mkdir -p "$out"
check_log() {
  local log="$1"
  if grep -E '^SCRIPT ERROR|^SHADER ERROR|^ERROR:' "$log"; then return 1; fi
}
isolate() {
  local key="$1"
  export TRI_QA_PROFILE="$RUNNER_TEMP/profile/$key" M1_RELEASE_SANDBOX="$RUNNER_TEMP/profile/$key"
  export HOME="$TRI_QA_PROFILE" XDG_DATA_HOME="$TRI_QA_PROFILE/data"
  export XDG_CONFIG_HOME="$TRI_QA_PROFILE/config" XDG_CACHE_HOME="$TRI_QA_PROFILE/cache"
  mkdir -p "$HOME" "$XDG_DATA_HOME" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
}
test "$("$engine" --version | head -1)" = '4.7.2.stable.official.ed1daf0bf'
test "$(git -C base rev-parse HEAD)" = "$BASE_SHA"
test "$(git -C base rev-parse 'HEAD^{tree}')" = "$BASE_TREE"
revs=(base)
if [[ $PAIR == 1 ]]; then
  test "$(git -C game rev-parse HEAD)" = "$GAME_SHA"
  test "$(git -C game rev-parse 'HEAD^{tree}')" = "$GAME_TREE"
  revs=(base game)
fi
for rev in "${revs[@]}"; do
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
case "$SET" in
  live|headless)
    if [[ $PAIR == 1 ]] && [[ $CASE == wet_night || $CASE == winter ]]; then revs=(game base); fi
    if [[ $SET == live ]]; then
      launcher=(timeout 390 xvfb-run -a -s '-screen 0 2048x1200x24' "$engine"
        --windowed --resolution "$RES" --disable-vsync --rendering-method forward_plus --rendering-driver vulkan)
    else
      launcher=("$engine" --headless)
    fi
    for rev in "${revs[@]}"; do
      isolate "$rev-$CASE-$TIER"
      "${launcher[@]}" --path "$rev" --fixed-fps 60 --audio-driver Dummy --script "$probe/live.gd" -- \
        --probe=1 --case="$CASE" --preset="$TIER" --routes="$probe/routes.json" --warm=8 --frames="$FRAMES" \
        --clock=stepped --out="$out/$rev" 2>&1 | tee "$out/$rev.log"
      check_log "$out/$rev.log"
    done
    if [[ $PAIR == 1 ]]; then
      if [[ $RUNNER_OS == Linux ]]; then /usr/bin/python3 "$probe/compare.py" "$out"; else python3 "$probe/compare.py" "$out"; fi
    fi
    ;;
  menu)
    for rev in "${revs[@]}"; do
      for target in free:0 free:1 free:2 free:3 free:4 story:3 continue:3; do
        mode="${target%:*}"; tier="${target#*:}"
        isolate "$rev-$mode-$tier"
        if [[ $mode == continue ]]; then
          dir="$XDG_DATA_HOME/godot/app_userdata/GTA_PETERSBURG"
          mkdir -p "$dir"
          cp "$RUNNER_TEMP/profile/base-story-3/data/godot/app_userdata/GTA_PETERSBURG/missions.cfg" "$dir/"
        fi
        log="$out/$rev-$mode-$tier.log"
        timeout 190 "$engine" --headless --path "$rev" --fixed-fps 60 --audio-driver Dummy --script "$probe/menu.gd" -- "$mode" "$tier" > "$log" 2>&1 || { cat "$log"; exit 1; }
        check_log "$log"
        grep '^PRESET_MENU' "$log"
      done
    done
    ;;
  audio-audit)
    for rev in "${revs[@]}"; do
      isolate "$rev-audio-differential"
      log="$out/$rev-audio.log"
      timeout 180 "$engine" --verbose --headless --path "$rev" --fixed-fps 60 --frame-delay 1 --audio-driver Dummy \
       --script "$GITHUB_WORKSPACE/game/scripts/tools/test_human_locomotion.gd" > "$log" 2>&1 || { tail -100 "$log"; exit 1; }
      grep 'HUMAN LOCOMOTION 60 Hz: 0 failures' "$log"
      grep -Ei 'SCRIPT ERROR|^ERROR:|Leaked instance:|Resource still in use' "$log" || true
      if grep -q '^SCRIPT ERROR' "$log"; then exit 1; fi
      if grep '^ERROR:' "$log" | grep -vE '^ERROR: [0-9]+ resources still in use at exit'; then exit 1; fi
    done
    ;;
  regress)
    IFS=',' read -r -a tests <<< "$CASE"
    for t in "${tests[@]}"; do
      [[ "$t" =~ ^[a-z0-9_]+$ ]]; test -f "game/scripts/tools/test_$t.gd"
      isolate "game-$t"
      log="$out/$t.log"
      timeout 180 "$engine" --headless --path game --fixed-fps 60 --frame-delay 1 --audio-driver Dummy --script "res://scripts/tools/test_$t.gd" > "$log" 2>&1 || { tail -45 "$log"; exit 1; }
      check_log "$log"
      tail -12 "$log"
    done
    ;;
  *) echo "Unexpected trial kind $SET"; exit 2;;
esac
