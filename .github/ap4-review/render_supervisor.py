"""Watch only our own CI Godot process. An incomplete renderer NEVER passes."""
import json, os, resource, signal, subprocess, sys, time
from pathlib import Path
out,mode,limit=Path(sys.argv[1]),sys.argv[2],float(sys.argv[3])
cmd=sys.argv[4:]; t0=time.monotonic(); ready=None; cleanup=False; active=True
expected=list(range(5))
def complete():
    try:
        d=json.loads((out/'metrics.json').read_text())
        assert d['method']==mode and d['rendered'] and d['adapter']!='HEADLESS'
        assert [s['index'] for s in d['preset_smoke']]==expected
        assert all(s['draws']>0 for s in d['preset_smoke'])
        assert len(d['views'])==(13 if mode=='gl_compatibility' else 2)
        for v in d['views']:
            assert all(len(r['ticks_ms'])==r['observed_frames']>0 for r in v['runs'])
        for name in [v['name'] for v in d['views']]+[f'preset-{i}' for i in expected]:
            b=(out/(name+'.png')).read_bytes()
            assert b.startswith(b'\x89PNG\r\n\x1a\n') and b[-8:-4]==b'IEND'
        return True
    except (OSError,ValueError,KeyError,AssertionError):return False
def stop():
    if p.poll() is None:
        os.killpg(p.pid,signal.SIGTERM)
        try:p.wait(timeout=6)
        except subprocess.TimeoutExpired:
            os.killpg(p.pid,signal.SIGKILL);p.wait(timeout=6)
with (out/'engine.log').open('w') as log:
    p=subprocess.Popen(cmd,stdout=log,stderr=subprocess.STDOUT,start_new_session=True)
    try:
        while p.poll() is None:
            now=time.monotonic()
            if ready is None and (out/'metrics.json').is_file() and complete(): ready=now
            if ready is not None and now-ready>14:
                cleanup=True;stop();break
            if now-t0>limit:active=False;stop();break
            time.sleep(0.8)
    finally:stop()
success=active and complete() and (p.returncode==0 or cleanup)
text=(out/'engine.log').read_text(errors='replace')
for l in text.splitlines():
    if l.startswith(('AP4_','Godot Engine','Vulkan','ERROR:','SCRIPT ERROR:')):print(l)
if 'SCRIPT ERROR:' in text or not 'AP4_ENV ' in text:success=False
rss=resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss
(out/'maxrss-kib.txt').write_text(str(rss)+'\n')
row=dict(report_and_all_frames_complete=complete(),process_close_timed_out_after_complete=cleanup,exit_code=p.returncode,wall_s=round(time.monotonic()-t0,2),validation_success=success)
(out/'process-exit.json').write_text(json.dumps(row,indent=2)+'\n')
print('AP4_RENDER_EXIT',mode,json.dumps(row));sys.exit(0 if success else 1)
