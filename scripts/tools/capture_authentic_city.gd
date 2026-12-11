extends SceneTree
## Run under a graphical display, using the same renderer and resolution for both revisions.
## godot --rendering-method gl_compatibility --resolution 960x540 --fixed-fps 8 --script res://scripts/tools/capture_authentic_city.gd -- after /absolute/output

const VIEWS := [
	["01-nevsky-day", Vector3(-1.3,1.8,14), Vector3(-8,4,-6), 13.0, 0],
	["02-nevsky-night", Vector3(-1.3,1.8,14), Vector3(-8,4,-6), 23.0, 0],
	["03-nevsky-rain", Vector3(-1.3,1.8,14), Vector3(-8,4,-6), 15.0, 2],
	["04-residential-court", Vector3(-42.9,1.8,22), Vector3(-47,5,4), 13.0, 0],
	["05-palace-square", Vector3(38,1.8,-199), Vector3(16,6,-268), 14.0, 0],
	["06-isaac-square", Vector3(-20,1.8,-106), Vector3(-47,17,-145), 14.0, 0],
	["07-new-holland", Vector3(26.5,2,100), Vector3(30.5,5,123.5), 14.0, 0],
	["08-embankment", Vector3(-88.8,2,-64), Vector3(-112,0,-133), 8.0, 3],
	["09-market", Vector3(-50,1.8,-215), Vector3(-50,2,-229), 13.0, 0],
	["10-workers-court", Vector3(174,1.8,11.8), Vector3(186,2.8,12.0), 15.0, 0],
	["11-shop", Vector3(18.75,1801.65,-89.2), Vector3(18.75,1801.7,-98.9), 14.0, 0],
	["12-panorama", Vector3(-108,45,-84), Vector3(8,3,-162), 14.0, 0],
]

func _initialize() -> void:
	capture.call_deferred()

func capture() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2 or args[0] not in ["before", "after"] or not args[1].is_absolute_path():
		push_error("Expected before/after and an absolute output directory")
		quit(2)
		return
	var phase := args[0]
	var output := args[1]
	if DirAccess.make_dir_recursive_absolute(output) != OK:
		push_error("Could not create " + output)
		quit(2)
		return
	change_scene_to_file("res://scenes/world/petersburg_district.tscn")
	await scene_changed
	var world := current_scene
	world.process_mode = Node.PROCESS_MODE_DISABLED
	for layer in world.find_children("*", "CanvasLayer", true, false):
		layer.hide()
	var camera := Camera3D.new()
	world.add_child(camera)
	camera.current = true
	var climate := world.get_node("Lighting")
	var rain := climate.get_node("Rain")
	var interior := world.get_node("DistrictInteriors")
	for shot in VIEWS:
		camera.position = shot[1]
		camera.look_at(shot[2])
		climate.hour = shot[3]
		climate.weather = shot[4]
		climate._cloud_cover = 1.0 if shot[4] == 2 else (0.83 if shot[4] == 3 else 0.0)
		climate._rain_strength = float(shot[4] == 2)
		climate._surface_wetness = climate._rain_strength
		climate._fog_strength = float(shot[4] == 3)
		camera.environment = null
		camera.remove_from_group(&"interior_camera")
		var inside: bool = shot[0] == "11-shop"
		interior._set_room_active(interior._singer_room, inside)
		if inside:
			camera.environment = interior._environments[interior._singer_room]
			camera.add_to_group(&"interior_camera")
		climate._update_lighting()
		climate._update_lamps(camera)
		rain.update_field(camera, climate._rain_strength, 0.12)
		if shot[4] == 2:
			for j in 128:
				await physics_frame
				rain._physics_process(1.0 / 60.0)
				if rain.stats().pending_tiles == 0:
					break
		for i in (3 if shot[4] == 2 else 1):
			await process_frame
			await RenderingServer.frame_post_draw
		var file := output.path_join("%s-%s.png" % [phase, shot[0]])
		if root.get_texture().get_image().save_png(file) != OK:
			quit(1)
			return
		print("CAPTURE ", file)
	quit()
