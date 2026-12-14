extends SceneTree

## godot --headless --fixed-fps 60 --script res://scripts/tools/test_car_wheel_roll.gd
## Repeat at --fixed-fps 30 to cover two physics ticks per displayed frame.
const Model = preload("res://scripts/vehicles/victoria_model.gd")
const Victoria = preload("res://scripts/vehicles/benz_victoria.gd")
const Agent = preload("res://scripts/systems/traffic_agent.gd")
const Traffic = preload("res://scripts/vehicles/traffic_victoria.gd")
const G = preload("res://scripts/world/district_geometry.gd")
const CARS := [preload("res://scenes/vehicles/benz_victoria.tscn"), preload("res://scenes/vehicles/racer_1899.tscn")]

var failures := 0
var samples := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var track := Node3D.new()
	root.add_child(track)
	G.collider(track, "Road", Vector3.DOWN * 0.25, Vector3(900, 0.5, 900))
	for scene in CARS:
		var car := scene.instantiate() as Victoria
		track.add_child(car)
		for direction in [1, -1]:
			car.reset_drive(Transform3D(Basis(Vector3.UP, direction * 1.86), Vector3.UP * 0.035))
			for tick in 12:
				await physics_frame
			car.set_drive_input(direction, 0.0, false)
			var target := car.top_speed_kmh * 0.99 if direction > 0 else 4.0
			for tick in Engine.physics_ticks_per_second * 24:
				if car.road_speed_kmh >= target:
					break
				await physics_frame
			await process_frame
			_check(car.drive_speed * direction > 0.5 and car.road_speed_kmh >= target - 0.1,
					"Car did not reach the intended test speed")
			await _sample(car.model, str(car.name) + " straight " + str(direction), direction)
			car.set_drive_input(direction, 0.42 * direction, false)
			for tick in 12:
				await physics_frame
			await process_frame
			_check(absf(car.steering) > 0.02, "Steering not exercised")
			await _sample(car.model, str(car.name) + " turning " + str(direction), direction)
			if direction > 0:
				await _check_lock(car)
		car.free()
	await _traffic(track)
	track.free()
	# Let Dummy audio release the traffic loops even during accelerated fixed-FPS runs.
	for frame in 45:
		await process_frame
	OS.delay_msec(100)
	await process_frame
	print("CAR WHEEL ROLL: %d samples, %d failures" % [samples, failures])
	quit(int(failures > 0))


func _check_lock(car: Victoria) -> void:
	car.set_drive_input(0.0, 0.0, true)
	for tick in 18:
		await physics_frame
	_check(car.wheels_locked, "Did not reach rear lock")
	for i in [2, 3]:
		var wheel := car.model._axles[i]
		var spokes := wheel.find_child("*AshSpokes", false, false) as MultiMeshInstance3D
		var rim := wheel.basis
		var trim := spokes.basis
		for tick in 3:
			await physics_frame
		_check(rim.is_equal_approx(wheel.basis) and trim.is_equal_approx(spokes.basis), "Locked wheel moved")


func _traffic(track: Node3D) -> void:
	var lane := Path3D.new()
	lane.curve = Curve3D.new()
	lane.curve.add_point(Vector3.ZERO)
	lane.curve.add_point(Vector3.FORWARD * 200.0)
	lane.rotation.y = -0.73
	track.add_child(lane)
	var agent := Agent.new()
	track.add_child(agent)
	agent.setup(lane, Agent.Profile.AUTOMOBILE, 8.0)
	var traffic := Traffic.new()
	agent.add_child(traffic)
	agent.speed = 5.3
	var camera := Camera3D.new()
	track.add_child(camera)
	camera.make_current()
	for distance in [8, 50, 90, -215, 8]:
		camera.global_position = agent.global_position + Vector3.BACK * distance
		if distance < 0:
			for tick in 6:
				await physics_frame
			await process_frame
			_check(traffic._visual_travel > 0.3, "Distant hidden rig did not accumulate travel")
		else:
			# Include the first frame after a distance tier change or re-entry.
			await _sample(traffic._model, "Traffic %dm" % distance, 1, traffic._visual_travel)


func _sample(model: Model, scenario: String, direction: int, pending := 0.0) -> void:
	var points: Array[Vector3] = []
	var hubs: Array[Vector3] = []
	var tyres: Array[Vector3] = []
	var trim: Array[Vector3] = []
	var spokes: Array[MultiMeshInstance3D] = []
	for wheel in model._axles:
		# Follow an actual outer tyre vertex in the steering pivot's local YZ plane.
		var mesh := wheel.get_child(0) as MeshInstance3D
		var point := Vector3.ZERO
		for vertex: Vector3 in mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			var candidate := mesh.transform * vertex
			candidate.x = 0.0
			if candidate.length_squared() > point.length_squared():
				point = candidate
		points.append(point)
		hubs.append(wheel.global_position + model.global_basis.z * pending)
		tyres.append(wheel.basis * point)
		var batch := wheel.find_child("*AshSpokes", false, false) as MultiMeshInstance3D
		spokes.append(batch)
		trim.append(wheel.basis * batch.basis.y)

	var counts: Array[int] = [0, 0, 0, 0]
	var wrong_tyre := 0
	var wrong_pattern := 0
	for frame in 16:
		await process_frame
		for i in 4:
			var wheel := model._axles[i]
			var rim := wheel.basis * points[i]
			if rim.is_equal_approx(tyres[i]):
				continue # Traffic LOD or no physics tick in this displayed frame.
			var travel := (wheel.global_position - hubs[i]).dot(-model._pivots[i].global_basis.z)
			var arc := tyres[i].signed_angle_to(rim, Vector3.RIGHT)
			var axis := wheel.basis * spokes[i].basis.y
			var pitch := TAU / spokes[i].multimesh.instance_count
			# A viewer cannot distinguish one spoke from its identical neighbours.
			var step := wrapf(trim[i].signed_angle_to(axis, Vector3.RIGHT), -pitch * 0.5, pitch * 0.5)
			if travel * direction <= 0.0 or arc * travel >= 0.0 or absf(arc * points[i].length() + travel) > 0.008:
				wrong_tyre += 1
			if step * travel >= 0.0 or (absf(arc) < pitch * 0.3 and absf(step - arc) > 0.0001):
				wrong_pattern += 1
			counts[i] += 1
			hubs[i] = wheel.global_position
			tyres[i] = rim
			trim[i] = axis
	var count := counts[0] + counts[1] + counts[2] + counts[3]
	samples += count
	print("%s: %d samples, tyre errors=%d, apparent errors=%d" % [scenario, count, wrong_tyre, wrong_pattern])
	_check(counts.min() >= 2 and wrong_tyre == 0 and wrong_pattern == 0, scenario)


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr(label)
