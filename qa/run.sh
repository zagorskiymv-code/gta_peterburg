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
  # Temporary visual inspection of R2/R3 before R1 is integrated.
  git -C game apply --index "$probe/preview.diff"
  test "$(git -C game write-tree)" = 0c2502ec8f7f52d4883f1b9c0f3fd52b1c79b013
  revs=(base game)
fi
for rev in "${revs[@]}"; do
  printf '%s\n' "$rev $(git -C "$rev" rev-parse HEAD) $(git -C "$rev" write-tree)" >> "$out/revisions.txt"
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
  optics)
    for rev in "${revs[@]}"; do
      isolate "$rev-optics"
      mkdir -p "$out/$rev"
      timeout 640 xvfb-run -a -s '-screen 0 1280x720x24' "$engine" --path "$rev" \
        --resolution 960x540 --fixed-fps 60 --rendering-method forward_plus --rendering-driver vulkan --audio-driver Dummy \
        --script "$probe/optics.gd" -- --out="$out/$rev" 2>&1 | tee "$out/$rev.log"
      check_log "$out/$rev.log"
      test "$(find "$out/$rev" -name '*.png' | wc -l)" = 19
    done
    ;;
  geography|guard|seams)
    for rev in "${revs[@]}"; do
      case "$SET" in
        geography) cases=(center_1899 capital1899 island_residential neva_lift region_1899);;
        guard) cases=(protected_ensembles minimap_ink_culling gas_pool_masks gas_pool_handoff);;
        seams) cases=(); if [[ $rev == game ]]; then
             for p in $(git -C game ls-files 'scripts/tools/test_*.gd'); do
               test -f "base/$p" || cases+=("$(basename "$p" .gd | sed 's/^test_//')")
             done
             test "${#cases[@]}" -gt 0
           fi;;
      esac
      for c in "${cases[@]}"; do
        isolate "$rev-$c"
        log="$out/$rev-$c.log"
        args=()
        fps=60
        case "$c" in
          center_1899) args=(-- menu);;
          living_nevsky) fps=30;;
          protected_ensembles) args=(-- --write "$out/$rev-protected.json");;
        esac
        echo "Running $rev: $c"
        # Frozen AP4 reference predates the Capital1899 scene; compare
        # exact live geometry in addition to the unmodified legacy result.
        if [[ $c == protected_ensembles ]]; then
           status=0
           timeout 210 "$engine" --headless --path "$rev" --fixed-fps 60 --audio-driver Dummy --script "res://scripts/tools/test_$c.gd" "${args[@]}" > "$log" 2>&1 || status=$?
           tail -20 "$log"
           check_log "$log"
           test "$status" = 1
           grep -Fx 'PROTECTED ENSEMBLES: owners=81, files=22, metre cells=26147, failures=["live protected outlines differ"]' "$log"
           test -s "$out/$rev-protected.json"
           timeout 210 "$engine" --headless --path "$rev" --fixed-fps 60 --audio-driver Dummy --script "$probe/outlines.gd" -- "$out/$rev-outlines.json" > "$out/$rev-outlines.log" 2>&1
           check_log "$out/$rev-outlines.log"
           tail -5 "$out/$rev-outlines.log"
           continue
        fi
        timeout 290 "$engine" --headless --path "$rev" --fixed-fps "$fps" --audio-driver Dummy --script "res://scripts/tools/test_$c.gd" "${args[@]}" > "$log" 2>&1 || { tail -100 "$log"; exit 1; }
        check_log "$log"
        tail -8 "$log"
      done
    done
    if [[ $SET == guard && $PAIR == 1 ]]; then
       cmp "$out/base-protected.json" "$out/game-protected.json"
       cmp "$out/base-outlines.json" "$out/game-outlines.json"
       sha256sum "$out/"*.json
    fi
    ;;
  *) exit 2;;
esac
