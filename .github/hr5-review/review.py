"""Bounded, isolated GitHub runner; no credentials, no in-project data writes."""
from pathlib import Path
import subprocess, sys, os, signal, time, json, resource, hashlib, struct

base = Path(os.environ["RUNNER_TEMP"])
mode, revision = sys.argv[1:3]
output = base / "results" / mode / revision
output.mkdir(parents=True, exist_ok=True)
game = base / revision
method = "forward_plus" if mode in ("forward", "vkshots") else "gl_compatibility"
driver = "vulkan" if method == "forward_plus" else "opengl3"
size = "640x360" if mode in ("compat", "forward") else "960x540"
cmd = ["godot", "--path", str(game), "--display-driver", "x11", "--rendering-method", method, "--rendering-driver", driver,
       "--resolution", size, "--audio-driver", "Dummy", "--disable-vsync", "--fixed-fps", "60", "--script"]
frames, warm, repeats = 180, 90, 2
report = output / "captures.json"
script = "res://scripts/tools/capture_human_realism.gd"
if mode in ("melee","equipment","citizen_combat"):
    script = "res://scripts/tools/test_"+mode+".gd"
    cmd += [script, "--disable-render-loop"]
elif mode in ("portraits", "vkshots"):
    cmd += [script, "--", "--out="+str(output)]
else:
    report = output / "city.json"
    # Only observation changes: retain existing timestamp samples, actor census,
    # and fetch an image *after* each sampled interval. The stock benchmark is untouched.
    stock = (game / "scripts/tools/benchmark_city_simulation.gd").read_text()
    token = "\tvar result := Frames.summarize(samples)"
    assert stock.count(token) == 1
    code = stock.replace(token, token + """
	result["ticks_ms"] = Array(samples)
	result["street_citizens"] = get_nodes_in_group(&"street_citizens").size()
	var image := root.get_texture().get_image()
	if image and not image.is_empty():
		image.save_png(_option("--output", "").get_base_dir().path_join(str(site[0]) + ".png"))
""")
    (game / "scripts/tools/_hr5_bench.gd").write_text(code)
    script = "res://scripts/tools/_hr5_bench.gd"
    cmd += [script, "--", "--seed=1660", "--preset=4", "--scenario=nevsky,crowd", "--npc-profile=1",
            "--warmup="+str(warm), "--frames="+str(frames), "--repeats="+str(repeats), "--output="+str(report)]
    print("BENCHMARK_SOURCE",hashlib.sha256(stock.encode()).hexdigest(), flush=True)
print("PROBE", mode, revision, size, flush=True)


def image_ok(path):
    buf = path.read_bytes()
    return (buf.startswith(b"\x89PNG\r\n\x1a\n") and buf[-8:-4] == b"IEND"
            and struct.unpack(">II",buf[16:24]) == tuple(map(int,size.split("x"))))


def complete():
    try:
        if mode in ("melee","equipment","citizen_combat"):
            return mode.replace("_"," ").upper()+": 0 failures" in (output / "engine.log").read_text(errors="replace")
        data = json.loads(report.read_text())
        if mode in ("portraits", "vkshots"):
            assert data["method"] == method and data["rendered"] and data["adapter"] != "HEADLESS"
            assert data["valid"] and len({r["shot"] for r in data["captures"]}) == 32
            assert all(image_ok(output / (r["shot"]+".png")) for r in data["captures"])
        else:
            assert data["renderer"] == method and not data["headless"] and data["preset"] == 4
            assert len(data["scenarios"]) == 2 * repeats
            assert {s["name"] for s in data["scenarios"]} == {"nevsky", "crowd"}
            for s in data["scenarios"]:
                assert len(s["ticks_ms"]) == frames and min(s["ticks_ms"]) > 0
                assert s["street_citizens"] > 0 and s["mean_draw_calls"] > 0
                assert image_ok(output / (s["name"]+".png"))
        return True
    except (OSError, ValueError, TypeError, AssertionError, KeyError):
        return False


def stop():
    if proc.poll() is None:
        os.killpg(proc.pid, signal.SIGTERM)
        try: proc.wait(timeout=6)
        except subprocess.TimeoutExpired:
            os.killpg(proc.pid, signal.SIGKILL)
            proc.wait(timeout=6)


start = time.monotonic()
ready, cleanup, expired = None, False, False
with (output / "engine.log").open("w") as log:
    proc = subprocess.Popen(cmd, stdout=log, stderr=subprocess.STDOUT, start_new_session=True)
    try:
        while proc.poll() is None:
            now = time.monotonic()
            if ready is None and complete(): ready = now
            if ready is not None and now - ready > 14:
                cleanup = True
                stop()
                break
            if now-start > 745:
                expired = True
                stop()
                break
            time.sleep(0.9)
    finally: stop()
lines = (output / "engine.log").read_text(errors="replace")
for line in lines.splitlines():
    if line.startswith(("Godot Engine","Vulkan","OpenGL","HR5_CAPTURE","MELEE:","CITIZEN COMBAT:","EQUIPMENT:","SCRIPT ERROR:","ERROR:","BENCHMARK JSON")):
        print(line[:800])
success = not expired and complete() and (proc.returncode == 0 or cleanup) and "SCRIPT ERROR:" not in lines
record = dict(ready=complete(), teardown_timeout_after_report=cleanup, exit_code=proc.returncode,
              valid=success, maxrss_kib=resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss,
              total_wall_s=round(time.monotonic()-start, 3))
(output / "result.json").write_text(json.dumps(record, indent=2)+"\n")
print("EXIT", mode, revision, record)
if success and mode in ("compat","forward"):
    d = json.loads(report.read_text())
    for s in d["scenarios"]:
        print("PROFILE", mode, revision, s["name"], s["repeat"], [round(s[k],3) for k in ("mean_ms","p95_ms","p99_ms","mean_fps","low_1_fps","mean_draw_calls","npc_pose_ms_per_frame","npc_move_ms_per_frame","street_citizens")])
sys.exit(0 if success else 1)

