extends SceneTree

## godot --headless --path . --fixed-fps 60 --script res://scripts/tools/test_victoria_city_access.gd

const Victoria = preload("res://scripts/vehicles/benz_victoria.gd")
const TrafficAgent = preload("res://scripts/systems/traffic_agent.gd")

var _traffic_probe := PhysicsRayQueryParameters3D.new()

var car: Victoria
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/world_scene"))
	await scene_changed
	car = current_scene.get_node("VehicleTrial/BenzVictoria")
	_traffic_probe.collision_mask = 8
	_traffic_probe.exclude = [car.get_rid()]

	await _curb(Vector3(0, 0.08, 34), Vector3(5.7, 0, 34))
	_expect(car.global_position.x > 5.45 and car.global_position.y > 0.045, "Drive onto the raised east sidewalk")
	await _curb(Vector3(5.7, 0.13, 34), Vector3(-5.65, 0, 34))
	_expect(car.global_position.x < -5.42 and car.global_position.y > 0.045, "Drive down to the road and up the west curb")
	await _curb(Vector3(0, 0.09, 16), Vector3(5.4, 0, 16))
	_expect(car.global_position.x > 5.15 and car.global_position.y > 0.10, "Traverse the original street's beveled pavement")

	await _curb(Vector3(43, 0.11, -27), Vector3(66, 0, -27), 1.0)
	_expect(car.global_position.x > 65.7 and car.global_position.y > -0.06, "Cross the existing arched canal bridge: %s" % car.global_position)
	await _curb(Vector3(26.5, 0.10, 86), Vector3(26.5, 0, 100), 1.0)
	_expect(car.global_position.z > 99.75 and car.global_position.y > -0.06, "Use the New Holland bridge and its ground seams: %s" % car.global_position)

	await _curb(Vector3(24, 0.08, -203), Vector3(24, 0, -174))
	_expect(car.global_position.z > -174.26 and car.global_position.y > -0.05, "Drive through the General Staff arch")

	var avenue := current_scene.get_node("NevskyProspekt/Avenue") as Node3D
	var bridge := current_scene.get_node("NevskyProspekt/NevaBridge") as Node3D
	var centerline: PackedVector3Array = avenue.get_meta(&"route_points")
	var route := Curve3D.new()
	for index in centerline.size():
		if centerline[index].z > -49.0:
			continue
		var tangent := centerline[mini(index + 1, centerline.size() - 1)] - centerline[maxi(index - 1, 0)]
		var at := centerline[index] - tangent.normalized().cross(Vector3.UP) * 1.15
		route.add_point(avenue.to_global(at))
	for distance in range(2, 45, 2):
		route.add_point(bridge.to_global(Vector3(-1.15, 0, -distance)))

	await _place(route.sample_baked(0.0), route.sample_baked(2.0))
	var arrived := false
	var length := route.get_baked_length()
	# Follow the live convoy through the bends without assuming the road stays clear.
	for frame in 60 * 135:
		var progress := route.get_closest_offset(car.global_position)
		if progress > length - 0.65:
			arrived = true
			break
		_follow(route.sample_baked(minf(length, progress + 3.0), true))
		await physics_frame
		if car.global_position.y < -0.35:
			break
	_expect(arrived and bridge.to_local(car.global_position).z < -42.0,
			"Northbound Nevsky reaches Palace Bridge with traffic active: %s, engine %.2f, speed %.2f" %
			[car.global_position, car.damage.engine, car.drive_speed])

	# The visible raised leaf remains a physical barrier, as it is for the pedestrian.
	var leaf := bridge.to_global(Vector3(-1.15, 0.0, -64.0))
	for frame in 60 * 6:
		_aim(leaf, 0.8)
		await physics_frame
	var local := bridge.to_local(car.global_position)
	_expect(local.z < -46.0 and local.z > -51.5 and car.is_on_floor(),
			"Only the raised deck ends the drive: %s" % local)
	print("VICTORIA CITY ACCESS: %d failures" % failures)
	quit(int(failures > 0))


func _curb(from: Vector3, to: Vector3, throttle := 0.6) -> void:
	await _place(from, to)
	for frame in 60 * 12:
		var remaining := (car.global_position - to).slide(Vector3.UP).length()
		if remaining < 0.18:
			return
		_aim(to, throttle)
		await physics_frame


func _place(from: Vector3, to: Vector3) -> void:
	var heading := (to - from).slide(Vector3.UP).normalized()
	car.reset_drive(Transform3D(Basis.looking_at(heading), from + Vector3.UP * 0.12))
	for frame in 12:
		await physics_frame


func _follow(target: Vector3) -> void:
	var direction := -car.global_basis.z
	var speed := maxf(car.drive_speed, 0.0)
	# A turning five-metre carriage sweeps the car's front corners before it
	# necessarily crosses the central ray. The test driver must brake rather
	# than pin the carriage against its own right-of-way sweep.
	var space := car.get_world_3d().direct_space_state
	var gap := INF
	var agent: TrafficAgent
	for side in [0.0, -0.8, 0.8]:
		_traffic_probe.from = car.global_position + Vector3.UP * 0.57 + car.global_basis.x * float(side)
		_traffic_probe.to = _traffic_probe.from + direction * (5.0 + speed * 0.85)
		var hit := space.intersect_ray(_traffic_probe)
		var candidate := hit.get("collider") as TrafficAgent
		if candidate:
			var candidate_gap := _traffic_probe.from.distance_to(hit.position) - 1.56
			if candidate_gap < gap:
				gap = candidate_gap
				agent = candidate
	if not agent:
		_aim(target, 0.73)
		return

	var leading_speed := agent.speed * maxf(0.0, direction.dot(-agent.global_basis.z))
	var target_speed := maxf(0.0, leading_speed + (gap - 0.55 - speed * 0.36) * 1.4)
	var braking := speed > target_speed + 0.16 or gap < 0.34
	var throttle := clampf((target_speed - speed) * 0.85, 0.0, 0.73)
	_aim(target, throttle, braking)


func _aim(target: Vector3, throttle: float, braking := false) -> void:
	var delta := car.global_position - target
	var error := angle_difference(car.global_rotation.y, atan2(delta.x, delta.z))
	car.set_drive_input(throttle, clampf(error * 2.45, -1.0, 1.0), false, braking)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		printerr(message)
		failures += 1
