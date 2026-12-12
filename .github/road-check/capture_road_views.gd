extends SceneTree

# CI pairs capture the real main scene and both displays of the in-game street atlas.
const VIEWS := [
	["01-south", Vector3(0, 2.05, 31), Vector3(0, .5, 20)],
	["02-nevsky", Vector3(.8, 2.4, -17), Vector3(.2, .18, -26)],
	["03-west", Vector3(-58, 2.45, -27), Vector3(-52, .05, -30)],
	["04-mouth", Vector3(-57, 6.3, -19), Vector3(-57, .05, -28)],
	["05-frontage", Vector3(1.2, 2.15, 62), Vector3(7.2, .15, 52)],
	["06-crosswalk", Vector3(-7, 2.05, 62), Vector3(-14, .05, 69)],
	["07-residential", Vector3(-29, 2, 23), Vector3(-30.2, .15, 13)],
	["08-side", Vector3(-57, 2.05, 37), Vector3(-52, .1, 46)],
	["09-east", Vector3(98, 2.2, -18), Vector3(99, .15, -27)],
	["14-apron", Vector3(-42,6,26), Vector3(-39,0,31)],
	["15-quay", Vector3(-84,5,-5), Vector3(-82.5,0,1.295)],
	["10-north", Vector3(0, 2.3, -41), Vector3(.5, .1, -29)],
]
var output: String
var phase: String
var count := 0
var dry := false

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2 or not args[1].is_absolute_path():
		quit(2)
		return
	phase = args[0]
	output = args[1]
	dry = args.has("dry")
	if DirAccess.make_dir_recursive_absolute(output) != OK:
		quit(2)
		return
	seed(1899)
	if change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")) != OK:
		quit(2)
		return
	await scene_changed
	await physics_frame
	var world := current_scene as Node3D
	var menu := world.get_node("PauseMenu")
	var hud := world.get_node("DistrictHUD")
	var climate := world.get_node("Lighting")
	var chunks := world.get_node("CityRenderChunks")
	world.process_mode = Node.PROCESS_MODE_DISABLED
	for layer: CanvasLayer in world.find_children("*", "CanvasLayer", true, false):
		layer.hide()
	var camera := Camera3D.new()
	world.add_child(camera)
	camera.make_current()
	climate.hour = 13.0
	climate.weather = 0
	climate._cloud_cover = 0.0
	climate._surface_wetness = 0.0
	climate._rain_strength = 0.0
	climate._fog_strength = 0.0
	climate._update_lighting()
	for shot: Array in VIEWS:
		camera.position = shot[1]
		camera.look_at(shot[2])
		climate._update_lamps(camera)
		for tick in 4:
			chunks._process(1.0 / 60.0)
			await process_frame
		await _save(shot[0])
	hud.show()
	await _save("11-hud")
	menu.show()
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	menu._input(esc)
	for b: Button in menu.find_children("*", "Button", true, false):
		if b.text == "Карта":
			b.pressed.emit()
			break
	for tick in 4:
		await process_frame
	if not menu._map or not menu._map.is_visible_in_tree():
		printerr("pause atlas failed to open")
		quit(2)
		return
	await _save("12-map")
	var chart: Control = menu._map
	var plan: Node2D = chart._plan
	plan.scale = Vector2.ONE * (chart._fit_zoom * 4.0)
	plan.position = chart.size * .5 - plan.project(Vector3(-10, 0, -18)) * plan.scale
	plan.queue_redraw()
	chart._place_marker()
	await _save("13-map-detail")
	print("ROAD CAPTURES ", phase, ": ", count, " frames; dry=", dry)
	quit(0 if count == 15 else 1)

func _save(label: String) -> void:
	await process_frame
	if not dry:
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		if not image or image.is_empty() or image.save_png(output.path_join(phase + "-" + label + ".png")) != OK:
			push_error("Failed to save " + label)
			quit(1)
			return
	print("CAPTURE ", label)
	count += 1

