#!/usr/bin/env python3
"""Compare the same preset and camera workload on two diagnosed revisions."""
from __future__ import annotations

import hashlib
import json
import math
from pathlib import Path
import statistics
import sys

def pct(values, p):
    s = sorted(values)
    return s[max(0, math.ceil(len(s) * p) - 1)]

def summary(values):
    if not values:
        return None
    return dict(n=len(values), mean=statistics.fmean(values), median=statistics.median(values),
                p95=pct(values, .95), p99=pct(values, .99), maximum=max(values))

def collect(samples, rendered):
    out = {}
    frames = [n for s in samples for run in s["runs"]
              for n in run["ticks_ms" if rendered else "simulation_step_us"]]
    out["ms"] = summary(frames if rendered else [n / 1000 for n in frames])
    for key in ("visible_draws", "shadow_draws", "visible_primitives", "shadow_primitives", "npc_move_calls",
                "npc_decision_ms", "npc_move_ms", "npc_pose_ms"):
        nums = [run[key] for s in samples for run in s["runs"] if key in run]
        if nums:
            out[key] = statistics.fmean(nums)
    for key in ("scales", "render_cpu_ms", "render_gpu_ms"):
        nums = [n for s in samples for run in s["runs"] for n in run.get(key, [])]
        if nums:
            out[key] = {"min": min(nums), "max": max(nums)} if key == "scales" else summary(nums)
    return out

root = Path(sys.argv[1])
a, b = [json.loads((root / k / "metrics.json").read_text()) for k in ("base", "game")]
pair = {s: [r[s] for r in (a, b)] for s in ("engine", "rendered", "adapter", "method", "viewport",
        "preset", "preset_check", "native", "scaling_mode", "ticks_hz", "seed", "atlas_px", "root_occlusion",
        "load_to_ready_ms", "memory_end", "render_scale")}
for key in ("engine", "rendered", "adapter", "method", "viewport", "preset", "preset_check", "native",
            "scaling_mode", "ticks_hz", "seed", "atlas_px", "root_occlusion"):
    assert a[key] == b[key], (key, a[key], b[key])
if a["preset"] == 3 and a["rendered"]:
    assert a["preset_check"]["taa"] and not a["preset_check"]["dynamic"] and a["preset_check"]["reflections"]
    assert a["render_scale"] == b["render_scale"] == 1 and a["atlas_px"] == 4096
rendered = a["rendered"]
if rendered:
    from PIL import Image, ImageChops, ImageDraw
    thumb_box = (416, 248)
    atlas = Image.new("RGB", (thumb_box[0]*3, thumb_box[1]*len(a["views"])), (18, 19, 20))
    draw = ImageDraw.Draw(atlas)
    def paste(image, col, row, label):
        im = image.copy()
        im.thumbnail((thumb_box[0]-4, thumb_box[1]-20), Image.Resampling.LANCZOS)
        x, y = col*thumb_box[0]+2, row*thumb_box[1]
        atlas.paste(im, (x, y+17))
        draw.text((x+4, y+2), label, fill=(225, 225, 222))
pair["total"] = [collect([s for s in r["views"] if s["profile"]], rendered) for r in (a, b)]
pair["views"] = {}
assert len(a["views"]) == len(b["views"])
for i, (x, y) in enumerate(zip(a["views"], b["views"])):
    same = ("name", "minute", "wet", "eye", "look", "track", "fov", "hero", "live_hero", "live_cam", "citizens", "profile")
    assert all(x[k] == y[k] for k in same), [k for k in same if x[k] != y[k]]
    view = x["name"]
    row = dict(base=collect([x], rendered), game=collect([y], rendered), actors=x["citizens"],
               nodes=[x["nodes"], y["nodes"]])
    if rendered:
        pa, pb = [root / k / f"{view}.png" for k in ("base", "game")]
        with Image.open(pa) as p1, Image.open(pb) as p2:
            im1, im2 = p1.convert("RGB"), p2.convert("RGB")
        assert im1.size == im2.size == tuple(a["viewport"]), (view, im1.size, im2.size, a["viewport"])
        diff = ImageChops.difference(im1, im2)
        r, g, bl = diff.split()
        mx = ImageChops.lighter(ImageChops.lighter(r, g), bl)
        hist = mx.histogram()
        pixels = im1.width*im1.height
        n8 = sum(hist[9:])
        row["pix"] = dict(sha256=[hashlib.sha256(p.read_bytes()).hexdigest() for p in (pa,pb)],
             pixels=pixels, changed=pixels-hist[0], above8=n8, above8_pc=100*n8/pixels,
             max=mx.getextrema()[1],
             mean_channel=sum(i*n for i,n in enumerate(diff.histogram()[:256])) / (pixels*3)
                   + sum((i%256)*n for i,n in enumerate(diff.histogram()[256:], 256)) / (pixels*3))
        paste(im1, 0, i, f"{view} / base")
        paste(im2, 1, i, f"{view} / candidate")
        paste(diff.point([min(255, j*9) for j in range(256)] * 3), 2, i, f"diff ×9 / >8: {n8:,} ({100*n8/pixels:.4f}%)".replace("×", "x"))
    pair["views"][view] = row
if rendered:
    atlas.save(root / "pair.jpg", quality=86, optimize=True)
(root / "pair.json").write_text(json.dumps(pair, indent=2)+"\n")
print("M1_PAIR", json.dumps({k:pair[k] for k in ("viewport", "preset", "load_to_ready_ms", "total")}, separators=(",",":")))
for name, view in pair["views"].items():
    print("M1_VIEW", name, json.dumps([view[k]["ms"] for k in ("base","game")], separators=(",",":")),
          json.dumps(view.get("pix",{}),separators=(",",":")))
