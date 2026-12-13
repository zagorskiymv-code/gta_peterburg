extends SceneTree

var camera: Camera3D
var rendered := false
var out := ""
var traces: Array = []
var count := 0
var grip_error := 0.0
var checks := 0
var rider
var render_errors := 0

func _tack(body):
	var tack := body.get_node_or_null("RiderTack") as MultiMeshInstance3D
	if not tack or not tack.multimesh or tack.multimesh.instance_count != 20:
		render_errors += 1
		push_error("Missing mounted tack")
		return
	var mm := tack.multimesh
	for i in 2:
		var beam := mm.get_instance_transform(i * 10 + 3)
		var stirrup := mm.get_instance_transform(i * 10 + 5)
		var side := -1.0 if i == 0 else 1.0
		var bit := mm.get_instance_transform(i * 10 + 1)
		var grip: Vector3 = rider.rein_grip(i).global_position
		var endpoint: Vector3 = tack.to_global(beam * Vector3(0, 0, -0.5))
		var step: Vector3 = rider.ankles[i].to_global(Vector3(0, -0.113, -0.087))
		var target: Vector3 = body.horse.head.to_global(Vector3(side * 0.133, -0.281, -0.335))
		grip_error = maxf(grip_error, grip.distance_to(endpoint))
		grip_error = maxf(grip_error, step.distance_to(tack.to_global(stirrup.origin)))
		grip_error = maxf(grip_error, target.distance_to(tack.to_global(bit.origin)))
		checks += 3
	if not is_finite(grip_error) or grip_error > 0.005:
		push_error("Rider hand, stirrup or bit offset exceeded 5 mm")
		render_errors += 1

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
	if "horse" in body:
		info["speed"] = body._speed
		info["phase"] = body.horse._phase
	traces.append(info)
	print("HORSE VIEW ", JSON.stringify(info))
	if rendered:
		for j in 3:
			await RenderingServer.frame_post_draw
		if "horse" in body:
			_tack(body)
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
	rider = player.character_visual
	var stable = world.get_node("PalaceStables")
	var riding = world.get_node("DistrictRiding")
	var coach = world.get_node("DistrictTraffic/CarriageFleet/Carriage01/HorseCarriage")
	var chestnut = coach.get_node("HarnessHorse")
	camera = Camera3D.new()
	world.add_child(camera)
	player.global_position = coach.to_global(Vector3(3.5, 0.1, 1))
	await _frames(16)
	await _shot("01_coach", chestnut, Vector3(4.3,2.0,-3.35), Vector3(0,1.07,1.0), 36)
	await _shot("02_bits", chestnut, Vector3(1.28,1.94,-2.11), Vector3(0,1.79,-0.85), 48)
	await _shot("03_harness_side", chestnut, Vector3(3.45,1.29,0.3), Vector3(0,1.11,-0.16), 42)
	await _shot("04_harness_feet", chestnut, Vector3(2.6,0.53,1.0), Vector3(0,0.57,0.03), 36)
	var stall = stable.get_node("Horse04")
	player.global_position = stable.to_global(Vector3(stall.position.x,0.075,-0.41))
	await _frames(15)
	var pen = stable.get_node("Horse05")
	await _shot("05_stall",pen,Vector3(-1.49,1.45,-2.69),Vector3(0,1.23,-0.15),52)
	await _shot("06_stall_eye",pen,Vector3(-1.10,1.95,-1.85),Vector3(0,1.77,-0.9),46)
	await _shot("07_stall_rear",pen,Vector3(0.74,0.62,1.76),Vector3(0,0.51,0.22),48)
	_key(KEY_E,true)
	await _frames(2)
	_key(KEY_E,false)
	await _frames(14)
	var mount = riding.mounted_transport()
	if not is_instance_valid(mount) or mount.bicycle:
		push_error("Could not enter riding mode using stable E")
		quit(3)
		return
	# Put the already-mounted horse on a broad open section of Main Street; motion below is from the stock controller.
	mount.global_transform = Transform3D(Basis.IDENTITY, Vector3(0.3,0.10,28))
	mount.reset_physics_interpolation()
	await _frames(14)
	await _shot("08_mounted",mount,Vector3(-3.4,1.5,-2.75),Vector3(0,1.37,-0.14),40)
	await _shot("09_profile",mount,Vector3(3.62,1.35,-0.16),Vector3(0,1.32,-0.16),44)
	await _shot("10_face",mount,Vector3(1.16,1.94,-2.12),Vector3(0,1.88,-0.88),41)
	_key(KEY_W,true)
	await _frames(44)
	for frame in 5:
		await _shot("11_walk_%d"%frame,mount,Vector3(-3.73,1.14,0.08),Vector3(0,1.3,-0.19),44)
		await _frames(3)
	await _shot("12_rear",mount,Vector3(1.18,0.64,2.12),Vector3(0,0.61,0.21),40)
	_key(KEY_SHIFT,true)
	await _frames(99)
	for frame in 5:
		await _shot("13_gallop_%d"%frame,mount,Vector3(3.95,1.32,0.02),Vector3(0,1.28,-0.19),46)
		await _frames(3)
	await _shot("14_gallop_front",mount,Vector3(1.87,1.16,-3.95),Vector3(0,1.3,-0.20),44)
	_key(KEY_W,false)
	_key(KEY_SHIFT,false)
	paused = false
	var log_file := FileAccess.open(out.path_join("views.json"), FileAccess.WRITE)
	log_file.store_string(JSON.stringify(traces, "\t"))
	log_file.close()
	print("HORSE VIEWS count=",count," render=",rendered," output=",out)
	print("RIDER TACK checks=",checks," max_mm=",grip_error*1000.0," errors=",render_errors)
	quit(int(count != 22 or render_errors != 0 or (rendered and checks != 90)))
