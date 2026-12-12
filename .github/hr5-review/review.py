"""Bounded, isolated GitHub runner; no credentials, no in-project data writes."""
from pathlib import Path
import subprocess, sys, os, signal, time, json, resource, hashlib, struct

base = Path(os.environ["RUNNER_TEMP"])
mode, revision = sys.argv[1:3]
output = base / "results" / mode / revision
output.mkdir(parents=True, exist_ok=True)
game = base / revision
method = "forward_plus" if mode in ("forward", "vkshots", "lab") else "gl_compatibility"
driver = "vulkan" if method == "forward_plus" else "opengl3"
size = "640x360" if mode in ("compat", "forward") else "960x540"
cmd = ["godot", "--path", str(game), "--display-driver", "x11", "--rendering-method", method, "--rendering-driver", driver,
       "--resolution", size, "--audio-driver", "Dummy", "--disable-vsync", "--fixed-fps", "60", "--script"]
frames, warm, repeats = 120, 60, 1
report = output / "captures.json"
script = "res://scripts/tools/capture_lab.gd" if mode=="lab" else "res://scripts/tools/capture_human_realism.gd"
if mode in ("melee","equipment","citizen_combat"):
    script = "res://scripts/tools/test_"+mode+".gd"
    cmd += [script, "--disable-render-loop"]
elif mode in ("portraits", "vkshots", "lab"):
    cmd += [script, "--", "--out="+str(output)]
else:
    report = output / "city.json"
    stock = (game / "scripts/tools/benchmark_city_simulation.gd").read_text()
    script = "res://scripts/tools/benchmark_city_simulation.gd"
    cmd += [script, "--", "--human-review=1", "--seed=1660", "--preset=4", "--scenario=nevsky,crowd", "--npc-profile=1",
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
        if mode in ("portraits", "vkshots", "lab"):
            assert data["method"] == method and data["rendered"] and data["adapter"] != "HEADLESS"
            assert data["valid"] and len({r["shot"] for r in data["captures"]}) == (27 if mode=="lab" else 36)
            assert all(image_ok(output / (r["shot"]+".png")) for r in data["captures"])
        else:
            assert data["renderer"] == method and not data["headless"] and data["preset"] == 4
            assert len(data["scenarios"]) == 2 * repeats
            assert {s["name"] for s in data["scenarios"]} == {"nevsky", "crowd"}
            for s in data["scenarios"]:
                assert len(s["ticks_ms"]) == frames and min(s["ticks_ms"]) > 0
                assert s["street_citizens"] > 0 and s["mean_draw_calls"] > 0 and len(s["in_frustum"]) >= 2
                assert image_ok(output / s["image"])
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
success = not expired and complete() and (proc.returncode == 0 or cleanup) and not any(bad in lines for bad in ("SCRIPT ERROR:", "SHADER ERROR:", "!v.is_finite()", "must be normalized in order to be casted", "cannot be normalized, the elements must be finite"))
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

