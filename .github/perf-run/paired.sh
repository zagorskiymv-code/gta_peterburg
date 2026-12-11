#!/usr/bin/env bash
# Run in a single standard Linux CI VM with public Godot 4.7.2, Mesa, Xvfb, xauth
# and python3-pil. BASE and CANDIDATE are isolated snapshots; no repository credentials.
set -euo pipefail
base=$(realpath "${1:?baseline checkout}")
candidate=$(realpath "${2:?candidate checkout}")
out=$(realpath -m "${3:?output directory}")
engine=$(command -v "${GODOT:-godot}")
mkdir -p "$out"
rel=scripts/tools/benchmark_transport_visibility.gd
if ! cmp -s "$base/$rel" "$candidate/$rel"; then cp "$candidate/$rel" "$base/$rel"; fi
sha256sum "$base/$rel" "$candidate/$rel"
"$engine" --version
lscpu | grep -E 'Model name|CPU\(s\)|Thread\(s\)' || true
# Warm imports before A/B timing. Separate profiles/caches; never load someone's save.
for side in before after; do
  dir="$base"; if [ "$side" = after ]; then dir="$candidate"; fi
  dest="$out/$side"
  mkdir -p "$dest"/{cache,config,data}
  XDG_CACHE_HOME="$dest/cache" XDG_CONFIG_HOME="$dest/config" XDG_DATA_HOME="$dest/data" \
    "$engine" --headless --path "$dir" --import > "$dest/import.log" 2>&1 || { tail -50 "$dest/import.log"; exit 1; }
done
for side in before after; do
  dir="$base"; if [ "$side" = after ]; then dir="$candidate"; fi
  dest="$out/$side"
  export XDG_CACHE_HOME="$dest/cache" XDG_CONFIG_HOME="$dest/config" XDG_DATA_HOME="$dest/data"
  export LIBGL_ALWAYS_SOFTWARE=1 LP_NUM_THREADS=2
  display=(xvfb-run -a -s '-screen 0 640x360x24 +extension GLX +render -noreset')
  args=(--display-driver x11 --rendering-method gl_compatibility --rendering-driver opengl3 --resolution 640x360 --disable-vsync --audio-driver Dummy --fixed-fps 60 --path "$dir")
  "${display[@]}" "$engine" "${args[@]}" --script "res://$rel" -- --require-render=1 --warmup=20 --frames=48 --repeats=3 --output="$dest/fleet.json" --screenshot="$dest/fleet.png" | tee "$dest/fleet.log"
  "${display[@]}" "$engine" "${args[@]}" --script res://scripts/tools/benchmark_city_simulation.gd -- --preset=4 --scenario=traffic --warmup=12 --frames=30 --repeats=2 --output="$dest/city.json" | tee "$dest/city.log"
done
python3 - "$out" <<'PY'
import json, os, sys
from pathlib import Path
from statistics import median
from PIL import Image, ImageChops, ImageStat
out = Path(sys.argv[1])
for side in ('before', 'after'):
    for fixture in ('fleet', 'city'):
        d=json.loads((out/side/(fixture+'.json')).read_text())
        if fixture=='fleet':
            assert d['rendered'] and len(d['scenarios'])==9 and all(r['visible_draws_mean']>0 for r in d['scenarios'] if r['mode']=='visible'), 'missing real rendered fleet'
            assert all((r['actor_centers_in_frustum_mean']==0 if r['mode']=='away' else r['actor_centers_in_frustum_mean']==10) for r in d['scenarios']), 'unexpected fleet visibility'
        else:
            assert not d['headless'] and len(d['scenarios'])==2 and all(r['mean_draw_calls']>0 and r['mean_primitives']>0 for r in d['scenarios']), 'missing real rendered city'
        print('GTA_PERF_JSON '+side+' '+fixture+' '+json.dumps(d,ensure_ascii=False,separators=(',',':')))
        if fixture=='fleet':
            print('GTA_RENDERER '+json.dumps({k:d[k] for k in ('engine','renderer','driver','gpu','display','rendered','cpu','size','render_scale')},separators=(',',':')))
            for mode in ('visible','away','reentry'):
                group=[r for r in d['scenarios'] if r['mode']==mode]
                row={'side':side,'fixture':fixture,'mode':mode,'n_runs':len(group),'frames_per_run':d['frames']}
                for k in ('mean_ms','p50_ms','p95_ms','p99_ms','first_frame_ms','visible_draws_mean','shadow_draws_mean','rendered_primitives_mean','actor_centers_in_frustum_mean'):
                    row[k]=round(median(r[k] for r in group),3)
                row['max_first_four_ms']=round(median(max(r['first_four_frames_ms']) for r in group),3)
                row.update(group[0]['geometry_inventory'])
                print('GTA_AGGREGATE '+json.dumps(row,separators=(',',':')))
        else:
            group=d['scenarios']
            row={'side':side,'fixture':'city','mode':'traffic','n_runs':len(group),'frames_per_run':d['frames'],'rendered':not d['headless']}
            for k in ('mean_ms','p50_ms','p95_ms','p99_ms','mean_draw_calls','mean_primitives','physics_p95_ms'):
                row[k]=round(median(r[k] for r in group),3)
            print('GTA_AGGREGATE '+json.dumps(row,separators=(',',':')))
for name in ['fleet','fleet-car','fleet-coach']:
    a=Image.open(out/'before'/(name+'.png')).convert('RGB'); b=Image.open(out/'after'/(name+'.png')).convert('RGB')
    if a.size!=b.size: raise RuntimeError('unequal screenshot size: '+name)
    box=(a.width//4,a.height//4,3*a.width//4,3*a.height//4)
    for region, aa, bb in [('all',a,b),('center50',a.crop(box),b.crop(box))]:
        diff=ImageChops.difference(aa,bb)
        stats=ImageStat.Stat(diff)
        pixels=list(diff.getdata())
        result={'view':name,'region':region,'size':aa.size,'rgb_mae_0_255':round(sum(stats.mean)/3,4),
                'rgb_rms_0_255':round((sum(v*v for v in stats.rms)/3)**0.5,4),
                'percent_pixels_with_any_channel_diff_gt8':round(100*sum(1 for p in pixels if max(p)>8)/len(pixels),4),
                'percent_pixels_with_any_channel_diff_gt32':round(100*sum(1 for p in pixels if max(p)>32)/len(pixels),4)}
        print('GTA_IMAGE_DIFF '+json.dumps(result,separators=(',',':')))
PY
