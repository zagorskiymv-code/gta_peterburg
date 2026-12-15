extends SceneTree
## Full city, both stock vehicles, actual rendered wheel nodes and independent physics rays.
## A 12-degree test pose exercises the existing Palace leaf mesh, without changing its authored 70° barrier.
const Car = preload("res://scripts/vehicles/benz_victoria.gd")
const RACER = preload("res://scenes/vehicles/racer_1899.tscn")
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/world_scene"))
	await scene_changed
	var lift := current_scene.get_node("NevskyProspekt/NevaBridge/Lift")
	lift.set_physics_process(false)
	lift.set_span(1.0)
	for other in get_nodes_in_group(&"traffic_road_agents"):
		other.queue_free()
	await process_frame
	await physics_frame
	var stock := current_scene.get_node("VehicleTrial/BenzVictoria") as Car
	var racer := RACER.instantiate() as Car
	current_scene.add_child(racer)
	var bridge := current_scene.get_node("NevskyProspekt/NevaBridge") as Node3D
	var leaf := bridge.get_node("NearLeaf/RaisedDeck") as Node3D
	var original_angle := leaf.rotation.x
	var middle := bridge.to_global(Vector3(0, 0, -66))
	var query := PhysicsRayQueryParameters3D.create(middle + Vector3.UP*18, middle - Vector3.UP*1.9, 1)
	if absf(rad_to_deg(original_angle) - 70.0) > 0.1 or not bridge.get_world_3d().direct_space_state.intersect_ray(query).is_empty():
		printerr("Authored raised leaf or open gap changed")
		failures += 1
	leaf.rotation.x = deg_to_rad(12)
	await physics_frame
	await physics_frame
	for car: Car in [stock, racer]:
		for reverse in [false, true]:
			var sign_drive := -1.0 if reverse else 1.0
			if reverse:
				# Reverse gear is intentionally weaker; back down the approach,
				# never grant extra engine torque just to make a benchmark climb.
				await _roll(car, Vector3(54, 0, -26), Vector3.LEFT, -1.0, 7.0, "arched canal")
			else:
				await _roll(car, Vector3(46, 0, -26), Vector3.RIGHT, 1.0, 13.5, "arched canal")
			var approach := -leaf.global_basis.z.slide(Vector3.UP).normalized()
			await _roll(car, leaf.to_global(Vector3(-2, 0, -11.0 if reverse else -2.1)), approach * sign_drive, sign_drive, 8.0, "drivable Palace leaf")
		car.reset_drive(Transform3D(Basis.IDENTITY, Vector3(2, 0.25, 30) if car == stock else Vector3(3, 0.25, 35)))
	leaf.rotation.x = original_angle
	await physics_frame
	await physics_frame
	# Both vehicles still meet the authored 70° barrier with their own controller.
	for car: Car in [stock, racer]:
		var origin := bridge.to_global(Vector3(-2, 0, -39))
		query.from = origin + Vector3.UP*4
		query.to = origin - Vector3.UP
		query.exclude = [car.get_rid()]
		var deck := bridge.get_world_3d().direct_space_state.intersect_ray(query)
		if deck.is_empty():
			failures += 1
			continue
		car.reset_drive(Transform3D(Basis.looking_at(-bridge.global_basis.z), deck.position + Vector3.UP*0.08))
		car.set_drive_input(0.8, 0, false)
		for tick in 480: await physics_frame
		var distance := -bridge.to_local(car.global_position).z
		var blocked := car.is_on_floor() and distance >= 41 and distance <= 45.1
		print("PALACE OPEN BARRIER %s: %.2f m of approach; %s" % [car.display_name, distance, "PASS" if blocked else "FAIL"])
		if not blocked: failures += 1
		car.reset_drive(Transform3D(Basis.IDENTITY, Vector3(3, 0.1, 23)))
	print("BRIDGE WHEEL CONTACT: %d failures" % failures)
	quit(int(failures != 0))

func _roll(car: Car, begin: Vector3, along: Vector3, sign_drive: float, distance: float, label: String) -> void:
	var space := car.get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(begin + Vector3.UP*3, begin - Vector3.UP*2, 1, [car.get_rid()])
	var start := space.intersect_ray(ray)
	if start.is_empty():
		printerr("No starting deck at ", begin); failures += 1; return
	car.reset_drive(Transform3D(Basis.looking_at(along * sign_drive), start.position + Vector3.UP*0.2))
	car.parking_brake = true
	for tick in 32: await physics_frame
	car.parking_brake = false
	car.dynamics.planar_velocity = along * 3.8
	var worst := 0.0
	var worst_plane := 0.0
	var probes := 0
	var missing := 0
	var progress := 0.0
	for tick in 420:
		var speed := car.dynamics.planar_velocity.dot(along)
		car.set_drive_input(sign_drive * (1.0 if speed < 3.6 else 0.0), 0.0, false)
		await physics_frame
		progress = (car.global_position - begin).dot(along)
		if tick % 3 == 0 and progress > 0.4:
			var contacts: Array[Vector3] = []
			for i in 4:
				var p := car.model._pivots[i]
				var hub := p.global_position
				ray.from = hub + Vector3.UP * 0.15
				ray.to = hub - Vector3.UP * 1.6
				var hit := space.intersect_ray(ray)
				if hit.is_empty():
					missing += 1; continue
				var n: Vector3 = hit.normal
				var axial := n.dot(p.global_basis.x.normalized())
				var gap := n.dot(hub - (hit.position as Vector3)) - car.model._radii[i] * sqrt(maxf(0,1.0-axial*axial))
				worst = maxf(absf(gap), worst)
				contacts.append(hit.position)
				probes += 1
			if contacts.size() == 4:
				var front := (contacts[0] + contacts[1]) * 0.5
				var rear := (contacts[2] + contacts[3]) * 0.5
				var grade := (front - rear).normalized()
				var axle_frame := car.model.get_node("FixedUnderframe") as Node3D
				worst_plane = maxf(worst_plane, rad_to_deg(grade.angle_to(-axle_frame.global_basis.z)))
		if progress >= distance: break
	var ok := progress >= distance and probes >= 30 and missing == 0 and worst < 0.035 and worst_plane < 4.0
	print("WHEEL BRIDGE %s %s drive=%d; travel %.2f m; %d probes, %d misses; max |tyre gap| %.4f m; max chassis angle error %.2f deg; %s" %
			[car.display_name, label, int(sign_drive), progress, probes, missing, worst, worst_plane, "PASS" if ok else "FAIL"])
	if not ok: failures += 1
