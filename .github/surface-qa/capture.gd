extends SceneTree

# Temporary paired evidence helper; uses exactly the same camera file on both revisions.
func _arg(prefix: String) -> String:
	for s in OS.get_cmdline_user_args():
		if s.begins_with(prefix):
			return s.trim_prefix(prefix)
	return ""

func _initialize() -> void:
	_run.call_deferred()

func _vec(v: Array) -> Vector3:
	return Vector3(v[0], v[1], v[2])

func _run() -> void:
	var dest := _arg("--out=")
	var spec := _arg("--views=")
	if DisplayServer.get_name() == "headless" or not dest.is_absolute_path() or not FileAccess.file_exists(spec):
		push_error("Needs actual display, --out=<absolute_dir>, --views=<json_file>")
		quit(2)
		return
	var cameras: Variant = JSON.parse_string(FileAccess.get_file_as_string(spec))
	if not cameras is Array or cameras.is_empty() or DirAccess.make_dir_recursive_absolute(dest) != OK:
		quit(2)
		return
	seed(1899)
	if change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")) != OK:
		quit(2)
		return
	await scene_changed
	var world := current_scene
	world.process_mode = Node.PROCESS_MODE_DISABLED
	for item in world.find_children("*", "CanvasLayer", true, false):
		item.hide()
	var camera := Camera3D.new()
	world.add_child(camera)
	camera.make_current()
	var climate := world.get_node("Lighting")
	climate.hour = 13.0
	climate.weather = 0
	climate._cloud_cover = 0
	climate._rain_strength = 0
	climate._surface_wetness = 0
	climate._fog_strength = 0
	climate._update_lighting()
	climate.get_node("Rain").emitting = false
	root.scaling_3d_scale = 1.0
	root.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	for view: Dictionary in cameras:
		var label: String = view["name"]
		camera.position = _vec(view["eye"])
		camera.look_at(_vec(view["look"]))
		camera.fov = float(view.get("fov", 60.0))
		climate._update_lamps(camera)
		# Physics is frozen; let the production visibility tree settle at each new camera.
		var chunks := world.get_node_or_null("CityRenderChunks")
		for k in 5:
			if chunks: chunks._process(0.0167)
			await process_frame
			await RenderingServer.frame_post_draw
		var output := dest.path_join(label + ".png")
		var image := root.get_texture().get_image()
		if not image or image.is_empty() or image.save_png(output) != OK:
			push_error("Image readback failed at " + label)
			quit(1)
			return
		print("SURFACE_CAPTURE ", label, " eye=", camera.global_position, " look=", view["look"], " size=", image.get_size())
	quit()
