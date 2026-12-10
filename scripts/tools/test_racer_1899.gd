extends SceneTree

## godot --headless --path . --fixed-fps 60 --script res://scripts/tools/test_racer_1899.gd

const Racer = preload("res://scenes/vehicles/racer_1899.tscn")
const Victoria = preload("res://scripts/vehicles/benz_victoria.gd")
const Lighting = preload("res://scenes/world/district/evening_lighting.tscn")
const Atmosphere = preload("res://scripts/world/district_atmosphere.gd")
const G = preload("res://scripts/world/district_geometry.gd")

var failures := 0
var car: Victoria
var atmosphere: Atmosphere


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var track := Node3D.new()
	root.add_child(track)
	G.collider(track, "Track", Vector3.DOWN * 0.25, Vector3(280, 0.5, 1100))
	atmosphere = Lighting.instantiate() as Atmosphere
	track.add_child(atmosphere)
	atmosphere.set_process(false)
	car = Racer.instantiate() as Victoria
	track.add_child(car)

	await _frames(12)
	_expect(not _hits_car(Vector3(1.12, 0.72, -1.50), Vector3(0.69, 0.72, -1.50)),
			"The empty corner beside the racer nose is passable")
	_expect(_hits_car(Vector3(0, 0.88, -2.0), Vector3(0, 0.88, -1.49)), "The radiator remains solid")
	_expect(_hits_car(Vector3(1.12, 0.42, -1.23), Vector3(0.75, 0.42, -1.23)), "The front wheel remains solid")
	var tyre := car.model.get_node("SteeringPivot/WheelSpin/PneumaticRacingTyre") as MeshInstance3D
	_expect(tyre.mesh.get_aabb().size.x > 0.11, "The front wheel uses a wide pneumatic tyre")
	await _check_performance()

	await _reach_speed(0.0)
	var service_distance := await _stop(false)
	await _reach_speed(0.0)
	var dry_distance := await _stop(true)
	await _reach_speed(1.0)
	var wet_distance := await _stop(true)
	_expect(wet_distance > dry_distance and dry_distance > service_distance,
			"Locked tires stop farther than rolling tires, especially on wet roads")
	print("Racer stopping distances (service / dry lock / wet lock): %.2f / %.2f / %.2f m" % [
			service_distance, dry_distance, wet_distance])

	await _reach_speed(0.0)
	car.set_drive_input(0.6, 0.83, false)
	await _frames(ceili(0.38 * Engine.physics_ticks_per_second))
	car.set_drive_input(0.0, 0.83, true)
	await _frames(ceili(0.45 * Engine.physics_ticks_per_second))
	_expect(absf(car.dynamics.slip_angle) > 0.24, "Braking in a turn induces sideslip through the rear tire forces")

	var dry_slip := await _measure_recovery(0.0, 0.0)
	var wet_slip := await _measure_recovery(1.0, 0.0)
	var dry_countersteer := await _measure_recovery(0.0, -0.75)
	var wet_countersteer := await _measure_recovery(1.0, -0.75)
	_expect(dry_slip > 0.1 and wet_slip > dry_slip + 0.1, "Wet tires recover later from the same slide")
	_expect(dry_countersteer < dry_slip * 0.55 and wet_countersteer < wet_slip * 0.65,
			"Countersteering reduces the drift angle on both surfaces")
	print("Racer slip after one second (dry / wet / dry countersteer / wet countersteer): %.1f / %.1f / %.1f / %.1f degrees" %
			[rad_to_deg(dry_slip), rad_to_deg(wet_slip), rad_to_deg(dry_countersteer), rad_to_deg(wet_countersteer)])
	print("RACER 1899: %d failures" % failures)
	quit(int(failures > 0))


func _hits_car(from: Vector3, to: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(car.to_global(from), car.to_global(to), 8)
	return car.get_world_3d().direct_space_state.intersect_ray(ray).get("collider") == car


func _reach_speed(wetness: float) -> void:
	atmosphere._surface_wetness = wetness
	car.reset_drive(Transform3D(Basis.IDENTITY, Vector3.UP * 0.035))
	await _frames(12)
	car.set_drive_input(1.0, 0.0, false)
	var ticks := 0
	while ticks < Engine.physics_ticks_per_second * 24 and car.road_speed_kmh < 49.9:
		await physics_frame
		ticks += 1
	_expect(absf(car.road_speed_kmh - 50.0) < 0.15 and car.is_on_floor(), "The racer reaches 50 km/h")
	await _frames(30)
	_expect(car.road_speed_kmh < 50.1, "The governor holds the rated speed on level ground")


func _check_performance() -> void:
	var fresh := await _timed_run(1.0)
	var threshold := await _timed_run(0.40)
	var damaged := await _timed_run(0.30)
	# Pre-upgrade time on this dry level fixture was approximately 7.08 s.
	_expect(absf(7.08 / fresh.x - 1.25) < 0.04, "Mean acceleration to 30 km/h rises by about 25 percent")
	_expect(threshold.is_equal_approx(fresh), "Exactly forty percent condition retains acceleration and top speed")
	_expect(damaged.x > fresh.x + 0.5 and damaged.y < fresh.y - 3.0,
			"Condition below forty percent reduces acceleration and governed speed")
	car.service_vehicle(true, true)
	_expect(car.damage.engine == 1.0 and car.damage.wheels[0] == 1.0, "Service restores race performance")
	print("Racer 0–30 km/h and top speed at 100 / 40 / 30 percent: ", fresh, ", ", threshold, ", ", damaged)


func _timed_run(condition: float) -> Vector2:
	car.damage.engine = condition
	car.damage.wheels.fill(condition)
	car.reset_drive(Transform3D(Basis.IDENTITY, Vector3.UP * 0.035))
	await _frames(12)
	car.set_drive_input(1.0, 0.0, false)
	var time_to_thirty := INF
	for tick in Engine.physics_ticks_per_second * 25:
		await physics_frame
		if is_inf(time_to_thirty) and car.road_speed_kmh >= 30.0:
			time_to_thirty = float(tick) / Engine.physics_ticks_per_second
	return Vector2(time_to_thirty, car.road_speed_kmh)


func _stop(handbrake: bool) -> float:
	var brake_at := car.global_position
	var rear_wheel := car.model.get_node("RearWheel/WheelSpin") as Node3D
	var front_wheel := car.model.get_node("SteeringPivot/WheelSpin") as Node3D
	car.set_drive_input(0.0, 0.0, handbrake, not handbrake)
	await _frames(ceili(0.14 * Engine.physics_ticks_per_second))
	var rear_basis := rear_wheel.basis
	var front_basis := front_wheel.basis
	await _frames(ceili(0.14 * Engine.physics_ticks_per_second))
	_expect(car.wheels_locked == handbrake and rear_wheel.basis.is_equal_approx(rear_basis) == handbrake,
			"The handbrake locks the rear wheels")
	_expect(not front_wheel.basis.is_equal_approx(front_basis), "Front wheels keep rolling")
	await _frames(Engine.physics_ticks_per_second * 11)
	_expect(absf(car.drive_speed) < 0.05 and not car.wheels_locked, "The lock clears at rest")
	return car.global_position.distance_to(brake_at)


func _measure_recovery(wetness: float, steering: float) -> float:
	atmosphere._surface_wetness = wetness
	car.reset_drive(Transform3D(Basis.IDENTITY, Vector3.UP * 0.06))
	await _frames(Engine.physics_ticks_per_second)
	# Compare the same physical entry state so changes in corner entry do not skew the recovery test.
	car.dynamics.planar_velocity = Vector3(2.5, 0, -8.0)
	car.dynamics.yaw_rate = 0.68
	car.dynamics.rear_lock = 1.0
	car.set_drive_input(0.0, steering, false)
	await _frames(Engine.physics_ticks_per_second)
	_expect(car.dynamics.rear_lock < 0.01 and not car.wheels_locked, "Rear wheels recover after release")
	return absf(car.dynamics.slip_angle)


func _frames(count: int) -> void:
	for frame in count:
		await physics_frame


func _expect(condition: bool, message: String) -> void:
	if not condition:
		printerr(message)
		failures += 1
