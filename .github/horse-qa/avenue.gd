extends SceneTree

var camera: Camera3D
var rendered := false
var out := ""
var traces: Array = []
var count := 0

func _initialize():
	_run.call_deferred()

func _key(code: Key, down: bool):
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func _frames(n: int):
	for i in n:
		await physics_frame

func _shot(label: String, body: Node3D, eye: Vector3, target: Vector3, fov: float):
	paused = true
	camera.make_current()
	camera.global_position = body.to_global(eye)
	camera.look_at(body.to_global(target))
	camera.reset_physics_interpolation()
	camera.fov = fov
	var hit := body.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(camera.global_position, body.to_global(target), 1))
	var near := str(hit.collider.get_path()) if not hit.is_empty() else ""
	var info := {"shot":label, "world":str(body.global_position), "basis":str(body.global_basis), "eye":str(camera.global_position), "ray":near}
	if body is CharacterBody3D:
		info["speed"] = body.velocity.length()
		info["phase"] = body.get_node("CharacterVisual").phase
	elif "speed" in body:
		info["speed"] = body.speed
		info["phase"] = body.get_node("HorseCarriage/HarnessHorse")._phase
		info["odometer"] = body.distance_driven
	traces.append(info)
	print("HORSE VIEW ", JSON.stringify(info))
	if rendered:
		for j in 3:
			await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		if img == null or img.save_png(out.path_join(label+".png")) != OK:
			quit(2)
			return
	count += 1
	paused = false
	await physics_frame

func _run():
	seed(1899)
	rendered = DisplayServer.get_name() != "headless" and RenderingServer.get_current_rendering_driver_name() != "dummy"
	out = OS.get_environment("HORSE_VIEWS")
	if out.is_empty():
		out = ProjectSettings.globalize_path("user://horses")
	DirAccess.make_dir_recursive_absolute(out)
	var world = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	world.set_meta("performance_benchmark", true)
	root.add_child(world)
	current_scene = world
	var clock = world.get_node("Lighting")
	clock.restore_city_time(13*60)
	clock.weather = 0
	clock._cloud_cover = 0
	clock._update_lighting()
	clock.set_process(false)
	for ui in world.get_children():
		if ui is CanvasLayer:
			ui.hide()
	var player = world.get_node("PlayerSpawn/Player")
	camera = Camera3D.new()
	world.add_child(camera)
	player.global_position = Vector3(-6.8,0.09,-49.7)
	var street = world.get_node("DistrictCitizenPopulation/Nevsky")
	# All three routes begin with a 2–4 second dwell.
	await _frames(276)
	for step in 3:
		for person in ["NevskyShopper","AvenueWalker13","AvenueWalker12"]:
			var individual = street.get_node(person)
			var eye = [Vector3(2.5,1.1,-1.43),Vector3(2.98,1.23,0.15),Vector3(2.25,1.3,1.96)][step]
			if person=="AvenueWalker12" and step==0:
				eye = Vector3(2.50,1.15,1.47)
			await _shot("%s_%s" % [person,step],individual,individual.global_basis.inverse()*eye, Vector3(0,0.98,0),41)
		await _frames(9)
	var shopper = street.get_node("NevskyShopper")
	await _shot("west",shopper,shopper.global_basis.inverse()*Vector3(4,1.51,-7.2),Vector3(0,1,0),42)
	var carriage = world.get_node("DistrictTraffic/CarriageFleet/Carriage01")
	player.global_position = carriage.to_global(Vector3(4.78, 0.1,-6.25))
	await _frames(36)
	await _shot("coachman",carriage,Vector3(1.75,1.9,-1.05),Vector3(-0.1,1.73,0.55),38)
	for i in 3:
		await _shot("draw_%d" % i,carriage,Vector3(5.95,1.5,-0.65),Vector3(0,1.2,-0.08),42)
		await _frames(6)
	await _shot("approach",carriage, Vector3(2.2,1.58,-13.1),Vector3(0,1.31,-0.61),31)
	clock.restore_city_time(21*60+15)
	clock.weather = 2
	clock._surface_wetness = 0.85
	clock._rain_strength = 0.75
	clock._cloud_cover = 1.0
	clock._update_lighting()
	await _frames(8)
	await _shot("evening",carriage,Vector3(3.64,1.59,-3.45),Vector3(0,1.20,-0.12),46)
	await _shot("evening_side",carriage,Vector3(-3.63,1.09,-1.62),Vector3(0,1.2,-1.25),42)
	player.global_position = Vector3(-8.5,0.09,-50.1)
	await _frames(12)
	await _shot("night",shopper,shopper.global_basis.inverse()*Vector3(2.44,1.3,1.31),Vector3(0,1.02,0),41)
	var log_file := FileAccess.open(out.path_join("poses.json"), FileAccess.WRITE)
	log_file.store_string(JSON.stringify(traces, "\t"))
	log_file.close()
	print("AVENUE VIEWS count=",count," render=",rendered," output=",out)
	quit(int(count != 18))
