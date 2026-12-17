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
if [[ "$SET" == cap_* ]]; then
  revs=("${SET##*_}")
  export SET="${SET%_*}"
  SET="${SET#cap_}"
  export PETERSBURG_VIEWS="$probe/views.json"
elif [[ "$SET" == quarter_* ]]; then
  revs=(game)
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
  center|island|mainland|protected)
    for rev in "${revs[@]}"; do
      isolate "$rev-optics"
      mkdir -p "$out/$rev"
      expected=$(python3 -c 'import json,sys; p=json.load(open(sys.argv[1]))[sys.argv[2]]; print(len(p["scenes"])+len(p.get("atlas",{}).get(sys.argv[3],[])))' "$PETERSBURG_VIEWS" "$SET" "$rev")
      python3 "$probe/capture_readback.py" "$out/$rev" "$expected" xvfb-run -a -s '-screen 0 1280x720x24' "$engine" --path "$rev" \
        --resolution 960x540 --fixed-fps 60 --rendering-method forward_plus --rendering-driver vulkan --audio-driver Dummy \
        --script "$probe/optics.gd" -- --out="$out/$rev"
      check_log "$out/$rev.log"
      test "$(find "$out/$rev" -name '*.png' | wc -l)" = "$expected"
    done
    ;;
  survey)
    python3 -m pip --disable-pip-version-check install --only-binary=:all: --target "$RUNNER_TEMP/geo" 'shapely==2.2.0' 'numpy==2.5.5'
    export PYTHONPATH="$RUNNER_TEMP/geo"
    python3 -c 'import shapely; assert shapely.__version__=="2.2.0" and shapely.geos_version_string=="3.14.1"'
    (
      cd game
      python3 -B scripts/world/capital1899/build_plan.py | tee "$out/rebuild.log"
      git diff --exit-code -- scripts/world/capital1899/{addresses,plan}.json
      python3 -B scripts/world/capital1899/audit_plan.py > "$out/streets.log"
      tail -n 8 "$out/streets.log"
      python3 -B scripts/world/capital1899/audit_island_extension.py
      python3 -B scripts/world/capital1899/audit_campaign_seam.py --base-dir "$GITHUB_WORKSPACE/base"
      python3 - "$probe/views.json" "$out/regional.json" <<'PYMAP'
import json,os,subprocess,sys
from pathlib import Path
areas=json.load(open(sys.argv[1]))
params=[field for k in ('center','island','mainland') for field in ['--zone',*areas[k]['zones']]]
if (Path('scripts/world/capital1899/map_expansion_history.py')).is_file(): params.append('--preserve-existing')
out=subprocess.check_output([sys.executable,'-B','scripts/world/capital1899/audit_expansion_step.py','--base-plan',os.environ['GITHUB_WORKSPACE']+'/base/scripts/world/capital1899/plan.json',*params],text=True)
print(out)
Path(sys.argv[2]).write_text(out)
PYMAP
      if [[ -f scripts/world/capital1899/map_expansion_history.py ]]; then
        git fetch --no-tags --depth=1 origin ea9b057f7f96638019c9d05b7e44f666739692cf 233fdf36ed3c11b4ccb87f840ca8bff44160d1a9
        # The paired base is the ordinary verified second merge.
        git fetch --no-tags --depth=1 origin "$BASE_SHA"
        python3 -B scripts/world/capital1899/map_expansion_history.py --base ea9b057f7f96638019c9d05b7e44f666739692cf \
          --step 233fdf36ed3c11b4ccb87f840ca8bff44160d1a9 --step "$BASE_SHA" --output "$out/three-expansions.svg"
        cmp "$out/three-expansions.svg" docs/petersburg1899/three-expansions.svg
      fi
    )
    ;;
  quarter_*)
    region="${SET#quarter_}"
    mapfile -t cases < <(python3 -c 'import json,sys; print("\n".join(json.load(open(sys.argv[1]))[sys.argv[2]]["tests"]))' "$probe/views.json" "$region")
    test "${#cases[@]}" -ge 1
    for name in "${cases[@]}"; do
        [[ "$name" =~ ^test_[a-z0-9_]+$ ]]
        path="scripts/tools/$name.gd"
        git -C game ls-files --error-unmatch "$path" >/dev/null
        isolate "game-$name"
        log="$out/game-$name.log"
        opts=()
        case "$name" in test_peski_extension|test_parish_extension) opts=(-- menu);; esac
        timeout 650 "$engine" --headless --path game --fixed-fps 60 --audio-driver Dummy --script "res://$path" "${opts[@]}" > "$log" 2>&1 || { tail -100 "$log"; exit 1; }
        check_log "$log"
        tail -n 8 "$log"
    done
    ;;
  entry)
    cmp base/scripts/tools/test_city_walking.gd game/scripts/tools/test_city_walking.gd
    trouble=0
    for rev in "${revs[@]}"; do
      isolate "$rev-original"
      log="$out/$rev-original.log"
      status=0
      echo "Running $rev: city_walking (unmodified, record separately)"
      timeout 180 "$engine" --headless --path "$rev" --fixed-fps 60 --audio-driver Dummy --script res://scripts/tools/test_city_walking.gd > "$log" 2>&1 || status=$?
      echo "$status" > "$out/$rev-original.status"
      cat "$log"
      test "$status" -le 1
      grep -E '^CITY |^ERROR:|^SCRIPT ERROR|^SHADER ERROR' "$log" > "$out/$rev-original.events"
      # Additional live controls beside the Duma and Znamenskaya.
      # Same production start, crowd and ALL existing assertion thresholds.
      for axis in duma station; do
        isolate "$rev-$axis"
        log="$out/$rev-$axis.log"
        echo "Running $rev: city_walking ($axis)"
        tmp="$RUNNER_TEMP/$rev-$axis.gd"
        python3 - "$rev" "$axis" "$tmp" <<'PY'
from pathlib import Path
import sys
src=(Path(sys.argv[1])/"scripts/tools/test_city_walking.gd").read_text()
mark='\t\tfor tick in 20:'
assert src.count(mark)==1
p,bearing={"duma":("9.4, .26, -418","11.,-43."),"station":("165, .26, -378","-1.,0.")}[sys.argv[2]]
start=f"""\t\t_player.respawn_at(Vector3({p}))
\t\t_player.camera_yaw = atan2({bearing})
\t\t_player._update_camera_pivot()
"""
extra="""\t\tif tick % 10 == 0:
\t\t\tfor j in _player.get_slide_collision_count():
\t\t\t\tvar hit := _player.get_slide_collision(j)
\t\t\t\tif absf(hit.get_normal().y) < 0.9:
\t\t\t\t\tprint("BLOCKER ", label," at ", tick," player=", _player.global_position," collider=", hit.get_collider().get_path(), " norm=",hit.get_normal())
"""
src=src.replace('\t\t_sample(_player)',extra+'\t\t_sample(_player)')
Path(sys.argv[3]).write_text(src.replace(mark,start+mark))
PY
        timeout 190 "$engine" --headless --path "$rev" --fixed-fps 60 --audio-driver Dummy --script "$tmp" > "$log" 2>&1 || trouble=1
        check_log "$log" || trouble=1
        cat "$log"
      done
    done
    test "$trouble" = 0
    cmp "$out/base-original.status" "$out/game-original.status"
    python3 - "$out" "$BASE_POP" "$GAME_POP" <<'PYMOTION'
import re,sys,pathlib
root=pathlib.Path(sys.argv[1]); revs=['base','game']
raw=[(root/(rev+'-original.events')).read_text().splitlines() for rev in revs]
assert len(raw[0])==len(raw[1])
counts=list(map(int,sys.argv[2:4]))
for a,b in zip(*raw):
    if a.startswith('CITY WALK '):
        assert a.split(' travel')[0]==b.split(' travel')[0]
        floats=lambda s:list(map(float,re.findall(r'(?<=[=,( ])-?\d+(?:\.\d+)?',s)))
        x,y=floats(a),floats(b)
        assert len(x)==len(y)==4,(a,b)
        assert max(abs(p-q) for p,q in zip(x,y))<0.0005,(a,b)
    elif a.startswith('CITY RESIDENTS '):
        for i,s in enumerate([a,b]):
            m=re.fullmatch(r'CITY RESIDENTS initialized=(\d+) walking=(\d+)',s)
            assert m and int(m[1])==counts[i] and int(m[2])>0,s
    else:
        assert a==b,(a,b)
print('All movement/ankles agree within 0.0005, exact errors, distinct populations',counts)
PYMOTION
    python3 - "$out/game-original.events" <<'PY'
import sys,pathlib
lines=pathlib.Path(sys.argv[1]).read_text().splitlines()
errors=[r for r in lines if "ERROR" in r]
assert errors in ([],["ERROR: Incorrect camera-relative movement: W + Shift","ERROR: Incorrect camera-relative movement: S","ERROR: Feet did not alternate: S"]),errors
assert lines[-1]==f"CITY WALKING: {len(errors)} failures"
print("Matched original game and control events including all",len(errors),"pre-existing failure(s); both new routes passed.")
PY
    ;;
  geography|guard|seams|journey|campaign)
    for rev in "${revs[@]}"; do
      case "$SET" in
        geography) cases=(center_1899 capital1899 island_residential neva_lift region_1899);;
        guard) cases=(protected_ensembles minimap_ink_culling gas_pool_masks gas_pool_handoff);;
        journey) cases=(living_nevsky district_compounds health);;
        campaign)
            isolate "$rev-campaign"
            opt=--write
            if [[ $rev == game ]]; then opt=--compare; fi
            timeout 240 "$engine" --headless --path "$rev" --fixed-fps 60 --audio-driver Dummy --script "$GITHUB_WORKSPACE/game/scripts/tools/test_campaign_seam.gd" -- menu "$opt=$out/legacy.json" 2>&1 | tee "$out/$rev-campaign.log"
            check_log "$out/$rev-campaign.log"
            cases=()
            ;;
        seams)
            cases=(main_map_seams main_map_elevations)
            if [[ $rev == game ]]; then
              while IFS= read -r p; do
                key=$(basename "$p" .gd | sed 's/^test_//')
                if [[ $key != campaign_seam ]] && ! python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); sys.exit(0 if any(sys.argv[2] in g.get("tests",[]) for g in d.values()) else 1)' "$probe/views.json" "test_$key"; then cases+=("$key"); fi
              done < <(git -C game ls-files 'scripts/tools/test_*.gd' | grep -E 'extension|expand|mainland|press|matisov|expansion|island_west|banny|island_lines')
            fi
            ;;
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
           timeout 210 "$engine" --headless --path "$rev" --fixed-fps 60 --audio-driver Dummy --script "$probe/outlines.gd" -- "$out/$rev" > "$out/$rev-outlines.log" 2>&1
           check_log "$out/$rev-outlines.log"
           tail -5 "$out/$rev-outlines.log"
           continue
        fi
        timeout 850 "$engine" --headless --path "$rev" --fixed-fps "$fps" --audio-driver Dummy --script "res://scripts/tools/test_$c.gd" "${args[@]}" > "$log" 2>&1 || { tail -100 "$log"; exit 1; }
        check_log "$log"
        tail -8 "$log"
      done
    done
    if [[ $SET == seams && $PAIR == 1 ]]; then
      isolate game-sweep
      timeout 180 "$engine" --headless --path game --fixed-fps 60 --audio-driver Dummy --script "$probe/gates.gd" 2>&1 | tee "$out/game-sweep.log"
      check_log "$out/game-sweep.log"
    fi
    if [[ $SET == guard && $PAIR == 1 ]]; then
       cmp "$out/base-outlines.json" "$out/game-outlines.json"
       python3 - "$out" <<'PY'
import sys,json,pathlib
root=pathlib.Path(sys.argv[1])
def paired(part):
    return [json.loads((root/(prefix+'-'+part+'.json')).read_text()) for prefix in ('base','game')]
a,b=paired('protected')
assert a.keys()==b.keys()
for key in a:
    assert a[key].keys()==b[key].keys(),key
    delta={k for k in a[key] if a[key][k]!=b[key][k]}
    print(key,len(a[key]),"raw changes",sorted(delta))
    for k in delta:
        assert a[key][k]['count']==b[key][k]['count']
    assert delta <= {'furnishings':{'(-1, -15)','(-4, -10)'},'owners':{'Landmarks/ConnectingFrontages/Bookseller'}}.get(key,set())
a,b=paired('glyphs')
assert a and b
diff=[k for k in a.keys()|b.keys() if a.get(k)!=b.get(k)]
assert all(k.startswith('cache/') for k in diff)
print("Shared font cache-only differences",len(diff),sorted(diff)[:10])
a,b=paired('outlines')
assert a==b
print("Matched",len(a['hulls']),"live outline sets and all",len(a['font']),"TTF/source parameters")
PY
       sha256sum "$out/"*.json
    fi
    ;;
  *) exit 2;;
esac
