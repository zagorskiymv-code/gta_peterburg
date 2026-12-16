extends SceneTree

## Paired real-scene capture. Run both revisions with the *same* copy of this script.
## No actors/jobs/visibility systems are disabled except the invisible parked observer/controller.
## --probe=1 permits headless checks. --cpu-steps=1 adds warmup + simulation timings, never render FPS.
## --preset=3 --native=0 keeps the actual native Ultra preset including TAA (no legacy overrides).
const Preferences = preload("res://scripts/ui/game_preferences.gd")
const Citizen = preload("res://scripts/npc/citizen_npc.gd")
const WORLD := "res://scenes/world/petersburg_district.tscn"
const SEED := 1899
var city: Node3D
var cam: Camera3D
var hero: CharacterBody3D
var clock_node: Node
var out: String
var rendered: bool
var cpu_steps: bool
var render_timing: bool
var results: Array[Dictionary] = []

func _initialize() -> void:
	_run.call_deferred()

func _arg(k: String, fallback: String = "") -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(k+"="): return a.substr(k.length()+1)
	return fallback

func _vec(a: Array) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))

func _pct(values: PackedFloat64Array, p: float) -> float:
	var sorted := values.duplicate()
	sorted.sort()
	return sorted[clampi(ceili(p*sorted.size())-1, 0, sorted.size()-1)]

func _mem() -> Dictionary:
	return {"godot_static_bytes":OS.get_static_memory_usage(),"godot_static_peak_bytes":OS.get_static_memory_peak_usage(), "vram_bytes":Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) if rendered else null}

func _run() -> void:
	out=_arg("--out")
	var vfile:=_arg("--views","res://docs/authentic-petersburg-4.0/views.json")
	var count:=clampi(int(_arg("--frames","54")),3,300)
	var reps:=clampi(int(_arg("--repeats","2")),1,5)
	var preset:=clampi(int(_arg("--preset","1")),0,4)
	var filter:=_arg("--filter","")
	var warm:=clampi(int(_arg("--warm","18")),1,120)
	rendered=DisplayServer.get_name()!="headless"
	var probe:=_arg("--probe")=="1"
	cpu_steps=probe and not rendered and _arg("--cpu-steps")=="1"
	if (not rendered and not probe) or not out.is_absolute_path() or not FileAccess.file_exists(vfile) or DirAccess.make_dir_recursive_absolute(out)!=OK:
		push_error("Expected real display, absolute output dir, and valid camera input")
		quit(2);return
	var views: Variant=JSON.parse_string(FileAccess.get_file_as_string(vfile))
	if not views is Array or views.is_empty():quit(2);return
	seed(SEED)
	var prefs:=Preferences.new()
	prefs.use_preset(preset)
	prefs.vsync=false
	if _arg("--native","1")=="1":
		prefs.dynamic_resolution=false
		prefs.scaling_method=0
		prefs.render_scale=1.0
		prefs.antialiasing=0
	var t0:=Time.get_ticks_usec()
	var packed:=load(WORLD) as PackedScene
	var t1:=Time.get_ticks_usec()
	city=packed.instantiate() as Node3D
	city.set_meta(&"performance_preferences",prefs)
	root.add_child(city)
	current_scene=city
	var t2:=Time.get_ticks_usec()
	prefs.apply_graphics(root)
	Engine.max_fps=0
	render_timing=rendered and (_arg("--render-timing")=="1" or prefs.dynamic_resolution)
	if render_timing:
		RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),true)
	root.disable_3d=true
	if rendered: DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	hero=city.get_node("PlayerSpawn/Player") as CharacterBody3D
	hero.set_physics_process(false)
	hero.hide()
	clock_node=city.get_node("Lighting")
	clock_node.set("day_duration",1.0e12)
	clock_node.call("restore_city_time",780)
	var sim=city.get_node_or_null("CitySimulation")
	if sim and sim.get("events")!=null:sim.events.rng.seed=SEED
	for layer in city.find_children("*","CanvasLayer",true,false):layer.hide()
	cam=Camera3D.new()
	city.add_child(cam)
	cam.make_current()
	for i in 4:await physics_frame
	var ref_scale:=_arg("--adaptive-reference-scale")
	if not ref_scale.is_empty():
		var ratio:=float(ref_scale)
		var adaptive:=root.get_node_or_null("DynamicResolution")
		if not rendered or not prefs.dynamic_resolution or adaptive==null or ratio < prefs.resolution_min or ratio > prefs.render_scale:
			push_error("Adaptive reference is a visual control within the selected preset's scale range")
			quit(2);return
		adaptive.set_process(false)
		root.scaling_3d_scale=ratio
	for entry: Dictionary in views:
		if filter!="" and not str(entry.name) in filter.split(","):continue
		if not await _view(entry, count if entry.get("profile",false) else 3, reps if entry.get("profile",false) else 1, warm, probe):
			quit(3);return
	if results.is_empty():quit(2);return
	var report:={"engine":Engine.get_version_info().string,"rendered":rendered,"display":DisplayServer.get_name(),
		"adapter":RenderingServer.get_video_adapter_name() if rendered else "HEADLESS","method":RenderingServer.get_current_rendering_method(),
		"viewport":[root.size.x,root.size.y],"render_scale":root.scaling_3d_scale,"preset":preset,"native":_arg("--native","1"),
		"seed":SEED,"ticks_hz":Engine.physics_ticks_per_second,"render_timing":render_timing,
		"adapter_vendor":RenderingServer.get_video_adapter_vendor() if rendered else "",
		"scaling_mode":root.scaling_3d_mode,"atlas_px":Preferences.SHADOW_ATLASES[prefs.shadow_quality],
		"root_occlusion":root.use_occlusion_culling,"load_resource_ms":(t1-t0)/1000.0,"load_to_ready_ms":(t2-t0)/1000.0,
		"memory_end":_mem(),"views":results}
	report["preset_check"]={
		"taa":root.use_taa,"texture_quality":prefs.texture_quality,"mipmap_bias":root.texture_mipmap_bias,
		"shadow_tier":prefs.shadow_quality,"dynamic":prefs.dynamic_resolution,"reflections":prefs.reflections,
		"view":prefs.view_distance,"vegetation":prefs.vegetation_distance,"npc_distance":prefs.npc_simulation_distance,
		"water":prefs.water_detail,"fog":prefs.fog_density,"city":prefs.city_detail,
		"weather":prefs.weather_quality,"light":prefs.lighting_quality}
	if _arg("--sweep-presets")=="1" and rendered:
		var presets:Array=[]
		for i in 5:
			var smoke:=Preferences.new()
			smoke.use_preset(i)
			smoke.vsync=false
			smoke.apply_graphics(root)
			Engine.max_fps=0
			for tick in 8:
				await process_frame
				await RenderingServer.frame_post_draw
			var im:=root.get_texture().get_image()
			if not im or im.is_empty() or im.save_png(out.path_join("preset-%d.png"%i))!=OK:quit(3);return
			presets.append({"index":i,"scale":root.scaling_3d_scale,"shadow_tier":smoke.shadow_quality,"TAA":root.use_taa,"adaptive":smoke.dynamic_resolution,"draws":RenderingServer.viewport_get_render_info(root.get_viewport_rid(),RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)})
		report["preset_smoke"]=presets
	var file:=FileAccess.open(out.path_join("metrics.json"),FileAccess.WRITE)
	if not file:quit(3);return
	file.store_string(JSON.stringify(report,"  ")+"\n");file.close()
	print("AP4_ENV ",JSON.stringify([report.engine,report.rendered,report.adapter,report.method,report.viewport,report.load_to_ready_ms,results.size()]))
	quit(0)

func _view(v: Dictionary, frames: int, reps:int, warm:int, probe: bool) -> bool:
	root.disable_3d=true
	clock_node.call("restore_city_time",int(v.get("minute",780)))
	var wet:=bool(v.get("wet",false))
	clock_node.set("weather",2 if wet else 0)
	clock_node.set("_weather_elapsed",0.0)
	clock_node.set("_cloud_cover",1.0 if wet else 0.0)
	clock_node.set("_rain_strength",1.0 if wet else 0.0)
	clock_node.set("_surface_wetness",1.0 if wet else 0.0)
	clock_node.set("_fog_strength",0.0)
	clock_node.call("_update_lighting")
	hero.global_position=_vec(v.hero)
	hero.velocity=Vector3.ZERO
	cam.global_position=_vec(v.eye)
	var aim:=_vec(v.look)
	var up:=Vector3.FORWARD if absf(cam.global_position.direction_to(aim).dot(Vector3.UP))>0.98 else Vector3.UP
	cam.look_at(aim,up)
	cam.fov=float(v.get("fov",55))
	cam.projection=Camera3D.PROJECTION_ORTHOGONAL if v.has("ortho") else Camera3D.PROJECTION_PERSPECTIVE
	if v.has("ortho"):cam.size=float(v.ortho)
	cam.make_current()
	for i in (4 if probe and not cpu_steps else 72):await process_frame
	root.disable_3d=false
	for i in (1 if probe and not cpu_steps else warm):
		await process_frame
		if rendered:await RenderingServer.frame_post_draw
	var motion:=_vec(v.get("track",[0,0,0]))
	var initial_eye:=cam.global_position
	var initial_observer:=hero.global_position
	var rid:=root.get_viewport_rid()
	var rows:Array=[]
	var all_times:=PackedFloat64Array()
	for c in get_nodes_in_group(&"street_citizens"):
		if c is Citizen:c.benchmark_profile=true
	for n in reps:
		var times:=PackedFloat64Array()
		var draws:=0.0;var shadows:=0.0;var prim:=0.0;var shadow_prim:=0.0
		var scales:=PackedFloat32Array()
		var render_cpu:=PackedFloat64Array()
		var render_gpu:=PackedFloat64Array()
		Citizen.benchmark_usec=Vector4i.ZERO
		var last:=Time.get_ticks_usec()
		for f in frames:
			if not motion.is_zero_approx():
				var shift:=motion*(float(f)/maxi(1,frames-1))
				cam.global_position=initial_eye+shift
				hero.global_position=initial_observer+shift
			await process_frame
			if rendered:await RenderingServer.frame_post_draw
			var now:=Time.get_ticks_usec()
			times.append((now-last)/1000.0)
			last=now
			if rendered:
				scales.append(root.scaling_3d_scale)
				if render_timing:
					render_cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(rid))
					render_gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
				draws+=RenderingServer.viewport_get_render_info(rid,RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
				shadows+=RenderingServer.viewport_get_render_info(rid,RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW,RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
				prim+=RenderingServer.viewport_get_render_info(rid,RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
				shadow_prim+=RenderingServer.viewport_get_render_info(rid,RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW,RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
		var citizen:=Citizen.benchmark_usec
		var row:={"rep":n+1,"observed_frames":frames,"npc_decision_ms":citizen.x/(1000.0*frames),"npc_move_ms":citizen.y/(1000.0*frames),
			"npc_pose_ms":citizen.z/(1000.0*frames),"npc_move_calls":float(citizen.w)/frames,"memory":_mem()}
		if rendered:
			all_times.append_array(times)
			row.merge({"ticks_ms":Array(times),"visible_draws":draws/frames,"shadow_draws":shadows/frames,
				"visible_primitives":prim/frames,"shadow_primitives":shadow_prim/frames,"scales":Array(scales)})
			if render_timing:
				row["render_cpu_ms"]=Array(render_cpu)
				row["render_gpu_ms"]=Array(render_gpu)
		elif cpu_steps:
			row["simulation_step_us"]=Array(times).map(func(ms):return ms*1000.0)
		rows.append(row)
	var record:={"nodes":get_node_count(),
		"live_hero":[hero.global_position.x,hero.global_position.y,hero.global_position.z],
		"live_cam":[cam.global_position.x,cam.global_position.y,cam.global_position.z],
		"name":v.name,"profile":v.get("profile",false),"eye":v.eye,"look":v.look,"fov":cam.fov,"hero":v.hero,"track":v.get("track",[0,0,0]),
		"minute":int(v.get("minute",780)),"wet":wet,"citizens":get_nodes_in_group(&"street_citizens").size(),"runs":rows}
	if rendered:
		record.merge({"mean_ms":float(Array(all_times).reduce(func(a,b):return a+b,0.0))/all_times.size(),"p95_ms":_pct(all_times,0.95),
			"p99_ms":_pct(all_times,0.99)})
		var img:=root.get_texture().get_image()
		if not img or img.is_empty() or img.save_png(out.path_join(str(v.name)+".png"))!=OK:
			push_error("Cannot save "+str(v.name));return false
	results.append(record)
	print("AP4_SAMPLE ",JSON.stringify([v.name,record.get("mean_ms"),record.get("p95_ms"),record.get("p99_ms"),rows[0].npc_move_calls]))
	return true
