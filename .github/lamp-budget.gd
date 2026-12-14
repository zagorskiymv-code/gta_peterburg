extends SceneTree
## Same-script Forward+ A/B from the F5 city. The moving observer and camera
## are scripted; all ground, actors, traffic, rain and streaming remain live.
## godot --fixed-fps 60 --audio-driver Dummy --resolution 960x540 --rendering-method forward_plus \
##   --script res://scripts/tools/benchmark_street_lamp_budget.gd -- --out=/absolute/directory
## --headless runs a world/CPU probe only. No render counters or FPS there.
const Preferences := preload("res://scripts/ui/game_preferences.gd")
const Lighting := preload("res://scripts/world/district_atmosphere.gd")
const SEED := 1899
const WARM := 12
const FRAMES := 40
const AVENUE := Vector3(0.7, 2.1, -42)
const FORWARD := Vector3(0, 1, -111)
const VIEWS := [
	# label, eye, look at, translation, time (minutes), rain
	["nevsky_day", AVENUE, FORWARD, Vector3.ZERO, 720, false],
	["nevsky_night", AVENUE, FORWARD, Vector3.ZERO, 1380, false],
	["nevsky_rain", AVENUE, FORWARD, Vector3.ZERO, 1380, true],
	["palace_dusk", Vector3(21, 4, -219), Vector3(-31, 1.3, -233), Vector3.ZERO, 1050, false],
	["neva_bridge", Vector3(-96, 3.1, -217), Vector3(-138, 2, -232), Vector3.ZERO, 1380, false],
	["nevsky_travel", Vector3(1.2, 2.3, -69), FORWARD, Vector3(0, 0, -12), 1380, false],
]

var lamps: Lighting
var camera: Camera3D
var observer: CharacterBody3D
var rendered := false
var failed := false

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var out := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
	if not out.is_absolute_path() or DirAccess.make_dir_recursive_absolute(out) != OK:
		push_error("Pass -- --out=/absolute/directory")
		quit(2)
		return
	rendered = DisplayServer.get_name() != "headless"
	seed(SEED)
	var prefs := Preferences.new()
	prefs.use_preset(1)
	prefs.vsync = false
	prefs.dynamic_resolution = false
	prefs.scaling_method = 0
	prefs.render_scale = 1.0
	var start := Time.get_ticks_usec()
	var world := (load(ProjectSettings.get_setting("application/run/main_scene")) as PackedScene).instantiate()
	world.set_meta(&"performance_preferences", prefs)
	root.add_child(world)
	current_scene = world
	var startup := (Time.get_ticks_usec() - start) / 1000.0
	prefs.apply_graphics(root)
	Engine.max_fps = 0
	if rendered:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	observer = world.get_node("PlayerSpawn/Player")
	observer.set_physics_process(false)
	observer.hide()
	lamps = world.get_node("Lighting")
	lamps.day_duration = 1.0e12
	var sim := world.get_node("CitySimulation")
	sim.events.rng.seed = SEED
	for layer: CanvasLayer in world.find_children("*", "CanvasLayer", true, false):
		layer.hide()
	camera = Camera3D.new()
	camera.fov = 60
	world.add_child(camera)
	camera.make_current()
	var sites := get_nodes_in_group(&"district_lamp").size()
	var report := {"engine":Engine.get_version_info().string, "rendered":rendered,
		"renderer":RenderingServer.get_current_rendering_method() if rendered else null,
		"adapter":RenderingServer.get_video_adapter_name() if rendered else null, "seed":SEED,
		"preset":1, "render_scale":root.scaling_3d_scale, "viewport":str(root.size),
		"sites":sites, "startup_ms":startup, "views":[]}
	for view in VIEWS:
		var row := await _measure(view)
		report.views.append(row)
		print("LAMP_VIEW ", row.name, " active=", row.active, " draws=", row.get("visible_draws"), " wall ms=", row.get("mean_ms"))
	if sites == 0 or sites != lamps._distant_mantles.multimesh.instance_count:
		push_error("Missing street fixtures")
		failed = true
	if not rendered:
		report.cpu = _pool_cost()
	report.peak_static_bytes = OS.get_static_memory_peak_usage()
	var file := FileAccess.open(out.path_join("metrics.json"), FileAccess.WRITE)
	if not file:
		quit(2)
		return
	file.store_string(JSON.stringify(report, "  ") + "\n")
	file.close()
	print("LAMP_ENV ", JSON.stringify([report.engine, report.adapter, report.renderer, report.viewport, report.sites, report.peak_static_bytes]))
	quit(int(failed))

func _measure(view: Array) -> Dictionary:
	# Settle simulation and streaming before the first visible warm-up frame.
	root.disable_3d = true
	var eye: Vector3 = view[1]
	var motion: Vector3 = view[3]
	var anchor := Vector3(eye.x, 0.09 if view[0] != "neva_bridge" else 0.31, eye.z)
	camera.global_position = eye
	camera.look_at(view[2])
	observer.global_position = anchor
	observer.velocity = Vector3.ZERO
	lamps.weather = Lighting.Weather.RAIN if view[5] else Lighting.Weather.CLEAR
	lamps._weather_elapsed = 0.0
	lamps._cloud_cover = float(view[5])
	lamps._rain_strength = lamps._cloud_cover
	lamps._surface_wetness = lamps._cloud_cover
	lamps._fog_strength = 0.0
	lamps.restore_city_time(view[4])
	lamps._update_lamps(camera)
	for i in 72:
		await process_frame
	root.disable_3d = false
	for i in WARM:
		await process_frame
		if rendered:
			await RenderingServer.frame_post_draw
	var rid := root.get_viewport_rid()
	var draws := 0
	var shadows := 0
	var primitives := 0
	var cpu := 0.0
	var gpu := 0.0
	var times := PackedFloat64Array()
	var total := 0.0
	var last := Time.get_ticks_usec()
	for i in FRAMES:
		if not motion.is_zero_approx():
			var shift := motion * (float(i) / (FRAMES - 1))
			camera.global_position = eye + shift
			observer.global_position = anchor + shift
		await process_frame
		if rendered:
			await RenderingServer.frame_post_draw
			var now := Time.get_ticks_usec()
			times.append((now - last) / 1000.0)
			total += times[-1]
			last = now
			draws += RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
			shadows += RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
			primitives += RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
			cpu += RenderingServer.viewport_get_measured_render_time_cpu(rid)
			gpu += RenderingServer.viewport_get_measured_render_time_gpu(rid)
	var active := lamps.active_lamp_count()
	var row := {"name":view[0], "minute":view[4], "wet":view[5], "active":active,
		"level":lamps._lamp_level(), "static_bytes":OS.get_static_memory_usage(),
		"citizens":get_nodes_in_group(&"street_citizens").size()}
	if active > Lighting.LAMP_BUDGETS[1] or (view[4] == 720 and active != 0) or camera != root.get_camera_3d():
		push_error("Camera or light pool mismatch at " + str(view[0]))
		failed = true
	if rendered:
		var sorted := times.duplicate()
		sorted.sort()
		row.merge({"mean_ms":total / FRAMES, "p95_ms":sorted[ceili(FRAMES * 0.95) - 1],
			"times_ms":times, "visible_draws":float(draws) / FRAMES, "shadow_draws":float(shadows) / FRAMES,
			"visible_primitives":float(primitives) / FRAMES, "viewport_cpu_ms":cpu / FRAMES,
			"viewport_gpu_ms":gpu / FRAMES, "video_bytes":Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)})
		if draws == 0 or primitives == 0:
			push_error("No city rendered")
			failed = true
	return row

func _pool_cost() -> Dictionary:
	# Fixed world snapshot. Rotation through lamps is real; no fake frame rates.
	var series := []
	var route := PackedVector3Array()
	for i in 1000:
		route.append(Vector3(0.7, 2.1, -35.0 - absf(110.0 - fposmod(2.0 * i, 220.0))))
	for rep in 8:
		camera.global_position = AVENUE
		lamps._update_lamps(camera)
		var start := Time.get_ticks_usec()
		for i in route.size():
			lamps._update_lamps(camera)
		var idle := Time.get_ticks_usec() - start
		start = Time.get_ticks_usec()
		for position in route:
			camera.global_position = position
			lamps._update_lamps(camera)
		var moving := Time.get_ticks_usec() - start
		if rep > 0:
			series.append({"idle_us":idle, "move_and_update_us":moving})
	return {"calls":route.size(), "samples":series}

