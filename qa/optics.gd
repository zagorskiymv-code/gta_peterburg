extends SceneTree
const Atmosphere = preload("res://scripts/world/district_atmosphere.gd")
const Preferences = preload("res://scripts/ui/game_preferences.gd")
const NIGHT := 23 * 60
var city: Node3D
var camera: Camera3D
var hero: CharacterBody3D
var lighting: Atmosphere
var views: Array[Dictionary] = []
var folder := ""
var check := false
var rendered := false
var failures := 0
var pixel_scale := Vector2.ONE

func _initialize() -> void:
	_run.call_deferred()

func _require(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	for arg in args:
		if arg.begins_with("--out="):
			folder = arg.trim_prefix("--out=")
	check = args.has("--check")
	rendered = DisplayServer.get_name() != "headless"
	if not rendered and (check or not args.has("--probe")):
		push_error("A real rendering display is required; --probe only verifies setup.")
		quit(2)
		return
	if not rendered and args.has("--probe"):
		folder = OS.get_environment("XDG_DATA_HOME")
	if not folder.is_absolute_path() or DirAccess.make_dir_recursive_absolute(folder) != OK:
		push_error("Pass --out=/absolute/path")
		quit(2)
		return
	seed(1899)
	var prefs := Preferences.new()
	prefs.vsync = false
	city = (load(ProjectSettings.get_setting("application/run/world_scene")) as PackedScene).instantiate()
	city.set_meta(&"performance_benchmark", true)
	city.set_meta(&"performance_preferences", prefs)
	root.add_child(city)
	current_scene = city
	prefs.apply_graphics(root)
	lighting = city.get_node("Lighting") as Atmosphere
	hero = city.get_node("PlayerSpawn/Player") as CharacterBody3D
	camera = Camera3D.new()
	city.add_child(camera)
	camera.make_current()
	camera.fov = 64
	for layer in city.find_children("*", "CanvasLayer", true, false):
		layer.hide()
	hero.hide()
	hero.set_physics_process(false)
	lighting.set_process(false)
	# Settle the real city's physics before freezing moving actors. Do not
	# disable the district: doing so also removes its bodies from Jolt.
	for tick in 4:
		await physics_frame
	paused = true
	if rendered:
		_require(RenderingServer.get_current_rendering_method() == "forward_plus", "Forward+ required")
	var file := OS.get_environment("PETERSBURG_VIEWS")
	var groups = JSON.parse_string(FileAccess.get_file_as_string(file))
	if not groups is Dictionary or not groups.has(OS.get_environment("SET")):
		push_error("No fixed capture list for this worker")
		quit(2)
		return
	var group: Dictionary = groups[OS.get_environment("SET")]
	for row: Array in group.scenes:
		var p: Array = row[1]
		var t: Array = row[2]
		await _scene(row[0],Vector3(p[0],p[1],p[2]),Vector3(t[0],t[1],t[2]),int(row[3]),bool(row[4]))
	if group.has("atlas"):
		var pins: Array = group.atlas.game if folder.ends_with("/game") else group.atlas.base
		await _atlas(pins)
	var report := {"engine":Engine.get_version_info().string, "method":RenderingServer.get_current_rendering_method(),
		"adapter":RenderingServer.get_video_adapter_name() if rendered else "headless", "rendered":rendered,
		"size":[root.size.x, root.size.y], "sites":get_nodes_in_group(&"district_lamp").size(),
		"views":views, "failures":failures}
	var f := FileAccess.open(folder.path_join("survey.json"), FileAccess.WRITE)
	if not f:
		quit(3)
		return
	f.store_string(JSON.stringify(report, "  ") + "\n")
	f.close()
	print("MAIN CITY CAPTURE: %s %d sites, %d views, %d failures" % [report.adapter, report.sites, views.size(), failures])
	# Quit normally with the actual city still in the viewport. Waiting for render
	# callbacks after freeing the only camera can sleep forever on an idle server.
	quit(int(failures > 0))

func _coords(v: Vector3) -> Array:
	return [v.x, v.y, v.z]

func _shot() -> Image:
	for tick in (8 if root.use_taa else 2):
		await process_frame
		await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

func _scene(label: String, eye: Vector3, destination: Vector3, minute: int, wet: bool) -> void:
	camera.global_position = eye
	camera.look_at(destination)
	hero.global_position = Vector3(eye.x, 0.1, eye.z)
	var chunks := city.get_node("CityRenderChunks")
	if rendered:
		for frame in 44:
			chunks._process(1.0 / 60)
	lighting.weather = Atmosphere.Weather.RAIN if wet else Atmosphere.Weather.CLEAR
	lighting._cloud_cover = float(wet)
	lighting._surface_wetness = float(wet)
	lighting._rain_strength = float(wet)
	lighting.restore_city_time(minute)
	lighting._update_lamps(camera)
	lighting._rain.update_field(camera, lighting._rain_strength, 0.12)
	if wet:
		for tick in 150:
			lighting._rain._physics_process(1.0 / 60.0)
			if lighting._rain.stats().pending_tiles == 0:
				break
		_require(lighting._rain.stats().pending_tiles == 0 and lighting._rain.visible, label + " rain field")
	var row := {"name":label, "eye":_coords(eye), "look":_coords(destination), "fov":camera.fov,
		"minute":minute, "wet":wet, "draw_profile":lighting._render_profile, "scale":root.scaling_3d_scale}
	_require(root.get_camera_3d() == camera, label+" camera")
	if rendered:
		var frame := await _shot()
		_require(frame.save_png(folder.path_join(label+".png")) == OK, label+" png")
		row["draws"] = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	views.append(row)
	print("View ", row)

func _atlas(pins: Array) -> void:
	var menu := city.get_node("PauseMenu")
	menu.show()
	menu._pause()
	menu._page("Карта")
	for frame in 24:
		await process_frame
		# UI-only reveal, no simulation while paused.
	var edit: LineEdit
	for line: LineEdit in menu.find_children("*","LineEdit",true,false):
		if line.is_visible_in_tree() and line.placeholder_text.contains("Улица"):
			edit = line
			break
	if not edit:
		_require(false,"No atlas query field")
		return
	for pair in pins:
		edit.text = pair[1]
		edit.text_submitted.emit(edit.text)
		for frame in 4:
			await process_frame
		_require(menu._map._pin.visible,pair[0]+" search")
		var entry := {"name":pair[0],"query":pair[1]}
		if rendered:
			var image := await _shot()
			_require(image.save_png(folder.path_join(pair[0]+".png")) == OK, pair[0]+" png")
		views.append(entry)
		print("Map ",entry)
	menu._resume()
	paused = true