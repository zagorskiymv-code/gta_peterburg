"""Paired software Vulkan experiments on fresh XDG profiles; no networked subprocess."""
import sys, os, json, time, resource, signal, subprocess, hashlib, struct
from pathlib import Path
work = Path(os.environ['RUNNER_TEMP'])
mode, rev = sys.argv[1:3]
project = work/rev
out = work/'results'/mode/rev
out.mkdir(parents=True,exist_ok=True)
tools = project/'scripts/tools'
script = 'benchmark_city_simulation'
report = out/'city.json'
args = []
height = 360
n_views = 0
cfg = {
 'streets': ('nevsky,crowd', 180, 90),
 'cars': ('drive,fast_road_camera', 168, 54),
 'world': ('isaac,neva,night,heavy_rain', 84, 48),
 'roundtrip': ('traffic,interior_round_trip,district_sweep', 106, 48),
}
def instrument(script, edits):
    code = (tools/(script+'.gd')).read_text()
    for src,dst in edits:
        assert code.count(src)==1,src
        code=code.replace(src,dst)
    (tools/'_gpo_probe.gd').write_text(code)
    return '_gpo_probe'
if mode in cfg:
    sites, length, warm = cfg[mode]
    args = ['--seed=1660','--preset=4','--render-scale=1','--npc-profile=1','--scenario='+sites,'--output='+str(report),'--warmup='+str(warm),'--frames='+str(length),'--repeats=2','--trace-frames=1']
    if mode=='streets':
        args += ['--human-review=1']
    src='\tvar result := Frames.summarize(samples)'
    patch="""
	result['ticks_ms'] = Array(samples)
	result['street_citizens'] = get_nodes_in_group(&"street_citizens").size()
	result['engine_process_samples_ms'] = Array(process_ms)
	result['physics_samples_ms'] = Array(physics_ms)
	result['stream_end'] = chunks.streaming_stats()
	result['ticks_hz'] = Engine.physics_ticks_per_second
"""
    hook='\t\t\tsummary.scenarios.append(result)'
    save="""
			if not _human_review:
				var view := root.get_texture().get_image()
				var file_name := "%s-%d.png" % [site[0], repetition+1]
				if view.save_png(_option("--output","").get_base_dir().path_join(file_name))!=OK:
					quit(3)
					return
				result['image'] = file_name
				result['camera'] = str(_camera.global_transform)
"""
    script=instrument(script,[(src,src+patch),(hook,save+hook)])
elif mode=='fleet':
    script='benchmark_transport_visibility'
    src='\t\t\tvar result := Frames.summarize(samples)'
    script=instrument(script,[(src,src+'\n\t\t\tresult["ticks_ms"] = Array(samples)')])
    report=out/'transport.json'
    args=['--output='+str(report),'--screenshot='+str(out/'fleet.png'),'--require-render=1','--warmup=40','--frames=96','--repeats=3']
elif mode in ('ap4','motion','life'):
    n_views={'ap4':13,'motion':4,'life':7}[mode]
    report=out/'metrics.json'
    args = ['--out='+str(out),'--repeats=2']
    if mode=='life':
        script='benchmark_city_life'
        src='var row:Dictionary={"rep":rep+1}'
        script=instrument(script,[(src,'var row:Dictionary={"rep":rep+1,"ticks_ms":Array(times)}')])
        args+=['--frames=36']
    elif mode=='ap4':
        script='benchmark_authentic_petersburg'
        args+=['--frames=36','--warm=36','--sweep-presets=1']
    else:
        script='benchmark_authentic_petersburg'
        src='\tvar initial_eye:=cam.global_position'
        begin='\t\t\tif not motion.is_zero_approx():'
        end='\tresults.append(record)'
        extra="""
	if rendered:
		# Untimed full route. Keep readbacks away from the performance measurements.
		for phase in range(0, frames):
			var part:=float(phase)/(frames-1)
			cam.global_position = initial_eye + motion*part
			hero.global_position = initial_observer + motion*part
			cam.global_basis = Basis(Vector3.UP,deg_to_rad(float(v.get("yaw",0)))*part)*initial_basis
			await process_frame
			await RenderingServer.frame_post_draw
			if phase in [1,15,30,45,60,75,89]:
				var raw:=root.get_texture().get_image()
				if raw.save_png(out.path_join("%s-%03d.png"%[v.name,phase]))!=OK:return false
"""
        script=instrument(script,[(src,src+'\n\tvar initial_basis:=cam.global_basis'),(begin,'\t\t\tcam.global_basis = Basis(Vector3.UP,deg_to_rad(float(v.get("yaw",0)))*float(f)/(frames-1))*initial_basis\n'+begin),(end,extra+end)])
        args+=['--frames=90','--warm=48','--views='+str(work/'routes.json')]
elif mode=='protected':
    script='protected_gpu'
    report=out/'protected.json'
    (tools/(script+'.gd')).write_bytes((work/'protected_gpu.gd').read_bytes())
    args=[str(report)]
elif mode=='portraits':
    script='capture_human_realism'
    report=out/'captures.json'
    height=540
    args=['--out='+str(out)]
else:
    raise ValueError(mode)
size = (height*16//9,height)
cmd=['godot','--path',str(project),'--display-driver','x11','--rendering-method','forward_plus','--rendering-driver','vulkan','--resolution','%dx%d'%size,'--audio-driver','Dummy','--disable-vsync','--fixed-fps','60','--script','res://scripts/tools/'+script+'.gd','--']+args
def complete():
    try:
        d=json.loads(report.read_text())
        assert d.get('method',d.get('renderer','forward_plus'))=='forward_plus'
        assert not d.get('headless',False) and d.get('rendered',True)
        if mode in cfg or mode=='fleet':
            count = 9 if mode=='fleet' else 2*len(sites.split(','))
            assert len(d['scenarios'])==count
            assert all(len(s['ticks_ms'])==d['frames'] for s in d['scenarios'])
            if mode!='fleet':
                assert all(s['street_citizens']>0 and s['mean_draw_calls']>0 for s in d['scenarios'])
                assert d['scale_3d']==1
        elif mode=='portraits':
            assert d['valid'] and len(d['captures'])==36
        elif mode=='protected':
            assert d['instances'] and len(d['groups'])==19
        else:
            assert len(d['views'])==n_views
            for view in d['views']:
                assert all(len(r['ticks_ms'])>0 and r['visible_draws']>0 for r in view['runs'])
        images=list(out.glob('*.png'))
        if mode!='protected':
            assert len(images)>0
        for image in images:
            assert struct.unpack('>II',image.read_bytes()[16:24])==size
        return True
    except (AssertionError,OSError,ValueError,KeyError,TypeError,struct.error):
        return False
def stop():
    if proc.poll() is None:
        os.killpg(proc.pid, signal.SIGTERM)
        try: proc.wait(timeout=6)
        except subprocess.TimeoutExpired:
            os.killpg(proc.pid,signal.SIGKILL)
            proc.wait(timeout=8)
print('START',mode,rev,size,flush=True)
start=time.monotonic()
ready,cleanup,expired=None,False,False
with (out/'engine.log').open('w') as log:
    proc=subprocess.Popen(cmd,stdout=log,stderr=subprocess.STDOUT,start_new_session=True)
    try:
        while proc.poll() is None:
            now=time.monotonic()
            if ready is None and complete(): ready=now
            if ready is not None and now-ready>14:
                cleanup=True
                stop()
                break
            if now-start>980:
                expired=True
                stop()
                break
            time.sleep(0.7)
    finally: stop()
text=(out/'engine.log').read_text(errors='replace')
for ln in text.splitlines():
    if ln.startswith(('Vulkan','SCRIPT ERROR','ERROR:','BENCHMARK JSON','AP4_ENV','PROTECTED GPU')):
        print(ln[:400])
ok=complete() and not expired and (proc.returncode==0 or cleanup) and 'SCRIPT ERROR:' not in text and 'Vulkan' in text
usage=resource.getrusage(resource.RUSAGE_CHILDREN)
data={'command':cmd,'camera_sha256':hashlib.sha256((tools/(script+'.gd')).read_bytes()).hexdigest(),
      'wall_s':time.monotonic()-start,'user_s':usage.ru_utime,'system_s':usage.ru_stime,'peak_rss_kib':usage.ru_maxrss,
      'valid':ok,'got_report':complete(),'teardown_timeout':cleanup,'exit_code':proc.returncode}
(out/'process.json').write_text(json.dumps(data,indent=1))
print('EXIT',mode,rev,data)
if not ok:
    print(text[-1500:])
    sys.exit(1)
