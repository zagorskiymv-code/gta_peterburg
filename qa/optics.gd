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
	if OS.get_environment("SET") == "portals":
		await _scene("Portal", Vector3(50.4,3.8,-587.1), Vector3(76,4.7,-581.37), 720, false)
		await _scene("PortalOpposite", Vector3(85.1,2.1,-579.4), Vector3(64,3.2,-584.2), 720, false)
		await _scene("StationOblique", Vector3(153,4,-382), Vector3(163,7,-365), 720, false)
		await _scene("IsaacFront", Vector3(-269,5,-361), Vector3(-270,18,-405), 720, false)
		await _scene("PalaceFront", Vector3(-112,4,-523), Vector3(-125,10,-584), 720, false)
		await _scene("StaffFront", Vector3(-126,4,-563), Vector3(-102,8,-503), 720, false)
	elif OS.get_environment("SET") == "optics":
		await _scene("Duma", Vector3(16,3.8,-435), Vector3(1,7,-422), 720, false)
		await _scene("DumaProfile", Vector3(-9,6,-437), Vector3(3,8,-420), 720, false)
		await _scene("Gostiny", Vector3(37,3.2,-430), Vector3(30,4,-411), 720, false)
		await _scene("Arcade", Vector3(20,2,-414), Vector3(41,2,-410), 720, false)
		await _scene("Sadovaya", Vector3(65,24,-450), Vector3(52,3,-397), 720, false)
		await _scene("Fontanka", Vector3(91,11,-431), Vector3(77,5,-391), 720, false)
		await _scene("Station", Vector3(166,4,-387), Vector3(166,5,-364), 720, false)
		await _scene("StationEast", Vector3(186,4,-380), Vector3(166,5,-364), 720, false)
		await _scene("StationRain", Vector3(166,5,-382), Vector3(166,5,-364), 1380, true)
		await _scene("DumaRoof", Vector3(20,11,-448), Vector3(1.81,10.5,-422.67), 720, false)
		await _scene("StationWest", Vector3(146,7,-390), Vector3(166,7,-364), 720, false)
		await _scene("Sennaya", Vector3(-41,10,-342), Vector3(-58,2,-345), 720, false)
		await _scene("Mikhailovskaya", Vector3(27,14,-473), Vector3(7,4,-411), 720, false)
		await _atlas()
	else:
		await _scene("Rostral", Vector3(-253,6,-596), Vector3(-286,7,-601), 720, false)
		await _scene("Collegia", Vector3(-341,12,-528), Vector3(-354,6,-554), 720, false)
		await _scene("CollegiaFront", Vector3(-337,7,-554), Vector3(-355,5,-551), 720, false)
		await _scene("Cades", Vector3(-381,17,-522), Vector3(-359,3,-552), 720, false)
		await _scene("Strelka", Vector3(-258,12,-599), Vector3(-292,5,-603), 720, false)
		await _scene("WinterControl", Vector3(-45.4,3.8,-639), Vector3(-45.4,4,-616), 720, false)
		await _scene("IsaacControl", Vector3(-268,22,-371), Vector3(-235,4,-352), 720, false)
		await _scene("Panteley", Vector3(47,3,-588), Vector3(75,2,-582), 720, false)
		await _scene("PanteleyProfile", Vector3(75,9,-605), Vector3(66,4,-583.22), 720, false)
		await _scene("Engineer", Vector3(40,11,-560), Vector3(51,4,-579), 720, false)
		await _scene("CadetBend", Vector3(-430,23,-648), Vector3(-433,3,-676), 720, false)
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
	current_scene = null
	city.queue_free()
	paused = false
	for frame in 3:
		await process_frame
		if rendered:
			await RenderingServer.frame_post_draw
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

func _atlas() -> void:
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
	for pair in [["MapStation","Николаевский вокзал"],["MapGostiny","Гостиный двор"],["MapIsland","Двенадцать коллегий"]]:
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