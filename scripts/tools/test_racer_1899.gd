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
	G.collider(track, "Track", Vector3.DOWN * 0.25, Vector3(220, 0.5, 400))
	atmosphere = Lighting.instantiate() as Atmosphere
	track.add_child(atmosphere)
	atmosphere.set_process(false)
	car = Racer.instantiate() as Victoria
	track.add_child(car)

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
	var dry_slip := await _measure_slip()
	await _reach_speed(1.0)
	var wet_slip := await _measure_slip()
	_expect(dry_slip > 0.1 and wet_slip > dry_slip + 0.1, "The handbrake increases sideslip on wet roads")
	print("Racer slip angles (dry / wet): %.1f / %.1f degrees" % [rad_to_deg(dry_slip), rad_to_deg(wet_slip)])
	print("RACER 1899: %d failures" % failures)
	quit(int(failures > 0))


func _reach_speed(wetness: float) -> void:
	atmosphere._surface_wetness = wetness
	car.reset_drive(Transform3D(Basis.IDENTITY, Vector3.UP * 0.035))
	await _frames(12)
	car.set_drive_input(1.0, 0.0, false)
	await _frames(380)
	_expect(absf(car.road_speed_kmh - 40.0) < 0.1 and car.is_on_floor(), "The racer reaches 40 km/h")


func _stop(handbrake: bool) -> float:
	var brake_at := car.global_position
	var rear_wheel := car.model.get_node("RearWheel/WheelSpin") as Node3D
	var front_wheel := car.model.get_node("SteeringPivot/WheelSpin") as Node3D
	var rear_basis := rear_wheel.basis
	var front_basis := front_wheel.basis
	car.set_drive_input(0.0, 0.0, handbrake, not handbrake)
	await _frames(8)
	_expect(car.wheels_locked == handbrake and rear_wheel.basis.is_equal_approx(rear_basis) == handbrake,
			"The handbrake locks the rear wheels")
	_expect(not front_wheel.basis.is_equal_approx(front_basis), "Front wheels keep rolling")
	await _frames(590)
	_expect(absf(car.drive_speed) < 0.05 and not car.wheels_locked, "The lock clears at rest")
	return car.global_position.distance_to(brake_at)


func _measure_slip() -> float:
	car.set_drive_input(0.0, 1.0, true)
	await _frames(20)
	var previous := car.global_position
	await _frames(1)
	var motion := (car.global_position - previous).slide(Vector3.UP)
	var slip := motion.angle_to(-car.global_basis.z)
	car.set_drive_input(1.0, 0.0, false)
	await _frames(25)
	_expect(not car.wheels_locked, "Releasing the handbrake unlocks the wheels")
	return slip


func _frames(count: int) -> void:
	for frame in count:
		await physics_frame


func _expect(condition: bool, message: String) -> void:
	if not condition:
		printerr(message)
		failures += 1
