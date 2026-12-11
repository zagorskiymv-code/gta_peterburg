extends SceneTree

# Temporary paired evidence helper; run the IDENTICAL file and views.json on both
# revisions. The bridge car uses stock controls and stock visible wheel meshes.
const CAR_SCENE := preload("res://scenes/vehicles/benz_victoria.tscn")

func _arg(prefix:String)->String:
	for s in OS.get_cmdline_user_args():
		if s.begins_with(prefix): return s.trim_prefix(prefix)
	return ""

func _initialize()->void:
	_run.call_deferred()

func _vec(v:Array)->Vector3:
	return Vector3(v[0],v[1],v[2])

func _run()->void:
	var dest:=_arg("--out=")
	var data:=_arg("--views=")
	if DisplayServer.get_name()=="headless" or not dest.is_absolute_path() or not FileAccess.file_exists(data):
		push_error("Requires display, --views=<json> and --out=<absolute_dir>"); quit(2); return
	var views:Variant=JSON.parse_string(FileAccess.get_file_as_string(data))
	if not views is Array or views.is_empty() or DirAccess.make_dir_recursive_absolute(dest)!=OK:
		quit(2); return
	seed(1899)
	root.disable_3d=true
	if change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))!=OK:
		quit(2); return
	await scene_changed
	var world:=current_scene
	world.get_node("DistrictTraffic").process_mode=Node.PROCESS_MODE_DISABLED
	for agent in get_nodes_in_group(&"traffic_road_agents"):
		agent.queue_free()
	await process_frame
	await physics_frame
	var car = CAR_SCENE.instantiate()
	world.add_child(car)
	# Isolate wheel/deck contact from random pedestrians crossing the test line.
	for walker in world.find_children("*","CharacterBody3D",true,false):
		if walker != car:
			car.add_collision_exception_with(walker)
	car.reset_drive(Transform3D(Basis.looking_at(Vector3.RIGHT),Vector3(43.0,.13,-27.0)))
	for n in 14: await physics_frame
	car.set_drive_input(1,0,false)
	for n in 540:
		await physics_frame
		if car.global_position.x >= 51.55: break
	if car.global_position.x<51.55 or not car.is_on_floor():
		push_error("Car failed to reach grounded production arch checkpoint: "+str(car.global_position)); quit(1);return
	print("CAPTURE_DRIVE x=",car.global_position.x," y=",car.global_position.y," z=",car.global_position.z," moving_mps=",car.drive_speed)
	world.process_mode=Node.PROCESS_MODE_DISABLED
	for layer in world.find_children("*","CanvasLayer",true,false): layer.hide()
	var camera:=Camera3D.new()
	world.add_child(camera)
	camera.make_current()
	var climate:=world.get_node("Lighting")
	climate.hour=13.0;climate.weather=0;climate._cloud_cover=0;climate._rain_strength=0;climate._surface_wetness=0;climate._fog_strength=0
	climate._update_lighting()
	climate.get_node("Rain").emitting=false
	var daylight: Environment=climate.get_node("WorldEnvironment").environment.duplicate()
	daylight.fog_enabled=false
	camera.environment=daylight
	root.disable_3d=false
	root.scaling_3d_scale=1.0;root.scaling_3d_mode=Viewport.SCALING_3D_MODE_BILINEAR
	var chunks:=world.get_node_or_null("CityRenderChunks")
	for view:Dictionary in views:
		var label:=str(view.name)
		if view.has("ortho"):
			camera.projection=Camera3D.PROJECTION_ORTHOGONAL
			camera.size=float(view.ortho)
		else: camera.projection=Camera3D.PROJECTION_PERSPECTIVE
		camera.position=_vec(view.eye)
		var aim:=_vec(view.look)
		var up:=Vector3.FORWARD if absf(camera.position.direction_to(aim).dot(Vector3.UP))>0.98 else Vector3.UP
		camera.look_at(aim,up)
		camera.fov=float(view.get("fov",55))
		climate._update_lamps(camera)
		for f in 5:
			if chunks: chunks._process(0.0167)
			await process_frame
			await RenderingServer.frame_post_draw
		var img:=root.get_texture().get_image()
		if not img or img.is_empty() or img.save_png(dest.path_join(label+".png"))!=OK:
			push_error("Could not save "+label);quit(1);return
		var rid:=root.get_viewport_rid()
		var draws:=RenderingServer.viewport_get_render_info(rid,RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
		var shadow_draws:=RenderingServer.viewport_get_render_info(rid,RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW,RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
		var primitives:=RenderingServer.viewport_get_render_info(rid,RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
		print("COURTYARD_CAPTURE ",label," eye=",camera.position," look=",aim," draws=",draws," shadow_draws=",shadow_draws," primitives=",primitives)
	quit()
