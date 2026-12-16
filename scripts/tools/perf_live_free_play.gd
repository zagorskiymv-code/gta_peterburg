extends SceneTree
## Actual Free Play benchmark. Run with the same script and route on both revisions.
## No cameras, fog, actors, physics or terrain are replaced. Only the initial state is
## chosen for the fixture; its clock may be stepped to compare equal game time per frame.
const Prefs = preload("res://scripts/ui/game_preferences.gd")
const CITY := "res://scenes/world/petersburg_district.tscn"
const FIXED_STEP_US := 16667
const SEED := 1899

var world: Node3D
var player: CharacterBody3D
var weather: Node
var rendered := false
var advance_clock := false
var fast_setup := false
var results: Array[Dictionary] = []

func _initialize() -> void:
	_run.call_deferred()

func _arg(k: String, fallback: String = "") -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(k+"="):
			return a.substr(k.length()+1)
	return fallback

func _fail(reason: String) -> void:
	push_error(reason)
	quit(2)

func _click(label: String) -> bool:
	for button: Button in current_scene.find_children("*","Button",true,false):
		if button.text == label and button.is_visible_in_tree() and not button.disabled:
			button.pressed.emit()
			return true
	return false

func _v3(v: Vector3) -> Array:
	return [v.x,v.y,v.z]

func _pcts(a: PackedFloat64Array) -> Dictionary:
	var s:=a.duplicate()
	s.sort()
	var total:=0.0
	for v in a:
		total+=v
	return {"n":a.size(),"mean":total/a.size(),"p50":s[ceili(s.size()*.5)-1],
		"p95":s[ceili(s.size()*.95)-1],"p99":s[ceili(s.size()*.99)-1],"max":s[-1]}

func _advance_fixture_clock() -> void:
	if advance_clock and is_instance_valid(weather):
		# Keep all normal lighting updates and weather running. Make sun,
		# calendar and lighting input depend on the replay's fixed step, not
		# on how many seconds llvmpipe needed to draw the preceding frame.
		weather._last_time_usec = Time.get_ticks_usec()-FIXED_STEP_US

func _graphics(p: Prefs) -> Dictionary:
	return {
		"taa":root.use_taa,"scaling":root.scaling_3d_mode,"scale":root.scaling_3d_scale,"shadow":p.shadow_quality,
		"shadow_atlas":Prefs.SHADOW_ATLASES[p.shadow_quality],"shadow_distance":p.shadow_distance,
		"dynamic":p.dynamic_resolution,"dynamic_min":p.resolution_min,"dynamic_target":p.resolution_target,
		"texture":p.texture_quality,"mipmap_bias":root.texture_mipmap_bias,"reflections":p.reflections,
		"view":p.view_distance,"vegetation":p.vegetation_distance,"npc":p.npc_simulation_distance,
		"water":p.water_detail,"fog":p.fog_density,"city":p.city_detail,"weather":p.weather_quality,"light":p.lighting_quality
	}

func _state() -> Dictionary:
	var eye := player.get_game_camera() as Camera3D
	return {"at":_v3(player.global_position),"eye":_v3(eye.global_position),"camera":_v3(eye.global_rotation),
		"fov":eye.fov,"grounded":player.is_on_floor(),"hour":weather.hour,"scale":root.scaling_3d_scale,
		"rain":weather._rain_strength,"wetness":weather._surface_wetness,"fog":weather._environment.fog_density,
		"hero_visible":player.is_visible_in_tree(),"fog_enabled":weather._environment.fog_enabled,
		"citizens":get_nodes_in_group(&"street_citizens").size(),
		"active_citizens":get_nodes_in_group(&"street_citizens").filter(func(w): return w.visible).size(),
		"cars":world.get_node("DistrictTraffic/TrafficFleet").get_child_count(),
		"carriages":world.get_node("DistrictTraffic/CarriageFleet").get_child_count()}

func _run() -> void:
	print("LIVE_SETUP validating profile")
	var profile:=OS.get_environment("TRI_QA_PROFILE")
	if profile.is_empty() or not OS.get_user_data_dir().begins_with(profile+"/"):
		_fail("Set an isolated user profile inside TRI_QA_PROFILE.")
		return
	var out:=_arg("--out")
	var routes_path:=_arg("--routes")
	var scenario:=_arg("--case","nevsky")
	var frames:=clampi(int(_arg("--frames","16")),4,600)
	var warm:=clampi(int(_arg("--warm","8")),4,120)
	var tier:=clampi(int(_arg("--preset","3")),0,4)
	rendered=DisplayServer.get_name()!="headless"
	fast_setup=rendered and _arg("--fast-setup","0")=="1"
	if fast_setup:
		root.disable_3d = true # Diagnostic only while the normal loading cover is pending.
	advance_clock=_arg("--clock","stepped")=="stepped"
	if not out.is_absolute_path() or DirAccess.make_dir_recursive_absolute(out)!=OK \
			or (not rendered and _arg("--probe")!="1") or not FileAccess.file_exists(routes_path):
		_fail("Expected fixture, output path and real display (or a labelled CPU-only probe)")
		return
	var routes: Variant = JSON.parse_string(FileAccess.get_file_as_string(routes_path))
	if not routes is Dictionary or (not routes.has(scenario) and scenario!="all"):
		_fail("Unknown route "+scenario)
		return
	seed(SEED)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	print("LIVE_SETUP main menu")
	for tick in 3600:
		await process_frame
		if not current_scene._intro or not current_scene._intro.is_running():
			break
	if not _click("Настройки") or not _click("Графика"):
		_fail("Could not open stock graphics menu")
		return
	var selected:=false
	for field: OptionButton in current_scene.find_children("*","OptionButton",true,false):
		if field.is_visible_in_tree() and field.get_item_count()==6 and field.get_item_text(1)=="Low":
			field.select(tier+1)
			field.item_selected.emit(tier+1)
			selected=true
			break
	if not selected:
		_fail("Stock preset selector not found")
		return
	await process_frame
	var start := Time.get_ticks_usec()
	if not _click("Свободная игра"):
		_fail("Stock Free Play button is unavailable")
		return
	print("LIVE_SETUP Free Play pressed")
	var deadline:=Time.get_ticks_msec()+155000
	var heartbeat:=Time.get_ticks_msec()+20000
	while Time.get_ticks_msec()<deadline:
		if Time.get_ticks_msec()>=heartbeat:
			print("LIVE_SETUP resource ",ResourceLoader.load_threaded_get_status(CITY)," scene=",current_scene.scene_file_path if current_scene else "none")
			heartbeat+=20000
		if not rendered:
			OS.delay_msec(3)
		await process_frame
		if is_instance_valid(current_scene) and current_scene.scene_file_path==CITY:
			break
	if not is_instance_valid(current_scene) or current_scene.scene_file_path!=CITY:
		_fail("Free Play did not enter the real open world")
		return
	var ready:=Time.get_ticks_usec()
	print("LIVE_SETUP world ready ", (ready-start)/1000.0)
	world=current_scene
	player=world.get_node("PlayerSpawn/Player") as CharacterBody3D
	weather=world.get_node("Lighting")
	var p: Prefs=world.get_node("PauseMenu")._settings
	var mission=world.get_node("MissionManager")
	if mission._mission!=null or root.get_camera_3d()!=player.get_game_camera() or paused:
		_fail("Wrong mode, paused, or artificial camera")
		return
	if tier==3 and (not root.use_taa or p.dynamic_resolution or not p.reflections or not is_equal_approx(root.scaling_3d_scale,1.0)):
		_fail("Stock Ultra is not live")
		return
	var measure_render:=rendered and (_arg("--render-timing","1")=="1" or p.dynamic_resolution)
	if measure_render:
		RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),true)
	if advance_clock:
		process_frame.connect(_advance_fixture_clock)
	Engine.max_fps=0
	if rendered:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	for name in routes:
		if scenario!="all" and name!=scenario:
			continue
		if not await _drive(name,routes[name],frames,warm,out,measure_render):
			quit(1)
			return
	var info:={
		"engine":Engine.get_version_info().string,"rendered":rendered,"display":DisplayServer.get_name(),
		"adapter":RenderingServer.get_video_adapter_name() if rendered else "HEADLESS",
		"method":RenderingServer.get_current_rendering_method(),"driver":OS.get_video_adapter_driver_info() if rendered else [],
		"preset":tier,"viewport":[root.size.x,root.size.y],"seed":SEED,"playing":true,"stepped_clock":advance_clock,
		"physics_rate":Engine.physics_ticks_per_second,"load_ms":(ready-start)/1000.0,"graphics":_graphics(p),
		"results":results
	}
	var f:=FileAccess.open(out.path_join("metrics.json"),FileAccess.WRITE)
	if not f:
		_fail("Cannot save metrics")
		return
	f.store_string(JSON.stringify(info,"  ")+"\n")
	f.close()
	print("LIVE_ENV ",JSON.stringify([info.engine,info.rendered,info.display,info.adapter,info.method,info.preset,info.viewport,info.load_ms,info.graphics]))
	quit(0)

func _cover_pending() -> bool:
	for layer in root.get_children():
		if layer is CanvasLayer and layer.layer == 125:
			return true
	return false

func _frame() -> void:
	await process_frame
	if rendered:
		await RenderingServer.frame_post_draw

func _drive(label: String, route: Dictionary, frames: int, warm: int, out: String, measure_render: bool) -> bool:
	print("LIVE_SETUP route ",label)
	# Set up initial time and established weather; do not change fog,
	# camera nodes, simulation rate, character movement or controller.
	weather.restore_city_time(int(route.minute))
	var wet:=bool(route.get("wet",false))
	weather.weather=2 if wet else 0 # Existing RAIN/CLEAR
	weather._weather_elapsed=0.0
	weather._cloud_cover=1.0 if wet else 0.0
	weather._rain_strength=1.0 if wet else 0.0
	weather._surface_wetness=1.0 if wet else 0.0
	weather._update_lighting()
	await physics_frame
	if route.has("xz"):
		var xz: Array=route.xz
		var point:=Vector3(float(xz[0]),0.0,float(xz[1]))
		var ray:=PhysicsRayQueryParameters3D.create(point+Vector3.UP*.85,point-Vector3.UP*.55,1,[player.get_rid()])
		var hit:=world.get_world_3d().direct_space_state.intersect_ray(ray)
		if hit.is_empty():
			push_error("Fixture has no pavement: "+label+" "+str(point))
			return false
		player.respawn_at(hit.position+Vector3.UP*.037)
	if route.has("yaw"):
		player.camera_yaw=float(route.yaw)
		player._update_camera_pivot()
	for i in 48:
		if not _cover_pending():
			break
		await _frame()
	if _cover_pending():
		push_error("Menu transition did not finish")
		return false
	if fast_setup:
		root.disable_3d = false
	if rendered and root.disable_3d:
		push_error("A rendered measurement must not disable 3D.")
		return false
	var lead_in:=clampi(int(route.get("lead_in",5)),5,60)
	for i in maxi(warm,lead_in):
		if i==maxi(0,warm-lead_in):
			Input.action_press("move_forward")
		await _frame()
	var initial:=_state()
	if rendered:
		var frame:=root.get_texture().get_image()
		if not frame or frame.is_empty() or frame.save_png(out.path_join(label+"-start.png"))!=OK:
			push_error("Cannot capture route start "+label)
			return false
	Input.action_press("move_forward")
	var stamps:=PackedFloat64Array()
	var setup:=PackedFloat64Array()
	var gpu:=PackedFloat64Array()
	var scales:=PackedFloat32Array()
	var visible:=0.0
	var shadows:=0.0
	var prims:=0.0
	var shadow_prims:=0.0
	var grounded:=0
	var r:=root.get_viewport_rid()
	var ticks:=Engine.get_physics_frames()
	var last:=Time.get_ticks_usec()
	for i in frames:
		await _frame()
		var now:=Time.get_ticks_usec()
		stamps.append((now-last)/1000.0)
		last=now
		grounded+=int(player.is_on_floor())
		if rendered:
			scales.append(root.scaling_3d_scale)
			visible+=RenderingServer.viewport_get_render_info(r,RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
			shadows+=RenderingServer.viewport_get_render_info(r,RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW,RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
			prims+=RenderingServer.viewport_get_render_info(r,RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
			shadow_prims+=RenderingServer.viewport_get_render_info(r,RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW,RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
			if measure_render:
				setup.append(RenderingServer.viewport_get_measured_render_time_cpu(r))
				gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(r))
	Input.action_release("move_forward")
	var final:=_state()
	var distance:=Vector3(initial.at[0],initial.at[1],initial.at[2]).distance_to(player.global_position)
	var checked_ticks:=Engine.get_physics_frames()-ticks
	var row:={
		"name":label,"ticks":checked_ticks,"grounded":grounded,"moved_m":distance,
		"start":initial,"finish":final,"wall_ms":_pcts(stamps),"samples_ms":Array(stamps),
		"heap_peak":OS.get_static_memory_peak_usage(),"heap_end":OS.get_static_memory_usage(),
		"nodes":get_node_count()
	}
	if rendered:
		scales.sort()
		row.merge({"visible_draws":visible/frames,"shadow_draws":shadows/frames,"visible_primitives":prims/frames,
			"shadow_primitives":shadow_prims/frames,"vram":Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED),
			"scale_range":[scales[0],scales[-1]]})
		if measure_render:
			row["render_cpu_ms"]=_pcts(setup)
			row["render_device_ms"]=_pcts(gpu)
		var frame:=root.get_texture().get_image()
		if not frame or frame.is_empty() or frame.save_png(out.path_join(label+"-finish.png"))!=OK:
			push_error("Cannot capture end "+label)
			return false
	if distance<minf(0.1,frames*.004) or grounded<int(frames*.8) or not final.hero_visible or not final.fog_enabled:
		push_error("Free Play input, footing, player or fog did not match fixture: "+JSON.stringify(row))
		return false
	results.append(row)
	var small:=row.duplicate()
	small.erase("samples_ms")
	print("LIVE_CASE ",JSON.stringify(small))
	return true
