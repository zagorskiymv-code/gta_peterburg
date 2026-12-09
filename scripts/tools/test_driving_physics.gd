extends SceneTree

## godot --headless --path . --fixed-fps 60 --script res://scripts/tools/test_driving_physics.gd -- 60
## The user argument sets physics ticks independently of the rendering clock.

const Racer = preload("res://scenes/vehicles/racer_1899.tscn")
const Car = preload("res://scripts/vehicles/benz_victoria.gd")
const Ground = preload("res://scenes/vehicles/driving_ground.tscn")
const G = preload("res://scripts/world/district_geometry.gd")
const Surface = preload("res://scripts/vehicles/vehicle_surface.gd")
const Powertrain = preload("res://scripts/vehicles/vehicle_powertrain.gd")
const Dynamics = preload("res://scripts/vehicles/vehicle_dynamics.gd")

var failures := 0
var car: Car
var _track := Node3D.new()


func _initialize() -> void:
	var arguments := OS.get_cmdline_user_args()
	if not arguments.is_empty():
		Engine.physics_ticks_per_second = clampi(int(arguments[0]), 30, 120)
	call_deferred("_run")


func _run() -> void:
	root.add_child(_track)
	_surface(_track, "Cobble", Vector3(0, -0.25, 0), Vector3(52, 0.5, 800), Surface.Kind.COBBLE)
	_surface(_track, "Mud", Vector3(-16, 0.01, 0), Vector3(9, 0.04, 130), Surface.Kind.MUD, 0.9)
	_surface(_track, "Ice", Vector3(10, 0.01, 0), Vector3(4, 0.04, 130), Surface.Kind.ICE)
	var hill := G.group(_track, "Hill", Vector3(41, 1.22, -9))
	hill.rotation.x = deg_to_rad(5.5)
	_surface(hill, "Incline", Vector3.DOWN * 0.13, Vector3(9, 0.26, 30), Surface.Kind.COBBLE)
	var ice_hill := G.group(_track, "IceHill", Vector3(57, 2.45, -9))
	ice_hill.rotation.x = deg_to_rad(15.0)
	_surface(ice_hill, "IcyIncline", Vector3.DOWN * 0.13, Vector3(9, 0.26, 30), Surface.Kind.ICE)
	G.collider(_track, "Curb", Vector3(-8, 0.07, -9), Vector3(4, 0.14, 3.2))
	G.collider(_track, "Barrier", Vector3(20, 0.6, -7.5), Vector3(3.2, 1.2, 0.5))
	car = Racer.instantiate() as Car
	_track.add_child(car)

	await _place(Vector3(0, 0.055, 0))
	var fuel_before := car.engine.fuel
	car.set_drive_input(1, 0, false)
	await _seconds(4)
	var flat_speed := car.drive_speed
	var acceleration_distance := -car.global_position.z
	_expect(flat_speed > 4.0 and flat_speed < 8.0 and acceleration_distance > 8.0, "Level acceleration stays within measured bounds")
	_expect(car.engine.fuel < fuel_before - 0.002, "Fuel is consumed under load")
	_expect(car.engine.rpm > car.profile.idle_rpm and car.engine.gear >= 2, "Engine revs and shifts with road speed")
	print("Driving sample at %d Hz: %.3f m/s and %.3f m after 4 s" %
			[Engine.physics_ticks_per_second, flat_speed, acceleration_distance])

	await _place(Vector3(41, 0.55, 1.6))
	car.set_drive_input(1, 0, false)
	await _seconds(4)
	_expect(car.global_position.y > 0.60 and car.drive_speed > 0.5 and car.drive_speed < flat_speed - 0.30,
			"The car climbs and accelerates more slowly on grade: %.2f m/s, y %.2f" % [car.drive_speed, car.global_position.y])

	await _place(Vector3(41, 1.43, -9), true)
	var parked_at := car.global_position
	await _seconds(1)
	_expect(car.global_position.distance_to(parked_at) < 0.035, "The parking brake holds on dry cobbles")
	car.parking_brake = false
	await _seconds(1)
	_expect(car.global_position.z > parked_at.z + 0.21, "Releasing the brake allows rollback")

	await _place(Vector3(57, 2.91, -9), true)
	await _seconds(1)
	_expect(car.is_on_floor() and car.suspension.kinds[0] == Surface.Kind.ICE
			and car.global_position.z > -8.75 and car.drive_speed < -0.3,
			"The parking brake cannot hold on a steep icy slope (z %.2f m, speed %.2f m/s)" %
			[car.global_position.z, car.drive_speed])

	await _place(Vector3(-8, 0.06, 0))
	car.set_drive_input(1, 0, false)
	var peak_height := 0.0
	for frame in roundi(Engine.physics_ticks_per_second * 7.5):
		await physics_frame
		peak_height = maxf(peak_height, car.global_position.y)
	_expect(car.global_position.z < -12.0 and car.is_on_floor() and peak_height >= 0.13 and peak_height < 0.28,
			"The car clears the curb without launching: position %s, peak %.3f m" % [car.global_position, peak_height])

	await _place(Vector3(-16, 0.08, 0))
	car.set_drive_input(0.32, 0, false)
	await _seconds(3)
	_expect(car.suspension.kinds[2] == Surface.Kind.MUD and absf(car.drive_speed) < 0.4,
			"Low engine torque can leave the car bogged in wet mud")
	await _place(Vector3(8.15, 0.08, 0))
	_expect(car.suspension.kinds[1] == Surface.Kind.ICE
			and car.suspension.kinds[0] == Surface.Kind.COBBLE, "The contact probes distinguish a split surface")
	car.set_drive_input(0, 0, false, true)
	car.dynamics.planar_velocity = Vector3(0, 0, -7.0)
	await _seconds(0.60)
	_expect(absf(car.dynamics.yaw_rate) > 0.05, "Unequal contact grip creates a braking yaw moment")

	await _place(Vector3(20, 0.06, 0))
	var health := car.damage.engine
	car.dynamics.planar_velocity = Vector3(0, 0, -10.6)
	await _seconds(1.05)
	_expect(absf(car.drive_speed) < 1.1 and car.global_position.z > -5.85, "A barrier removes closing speed without penetration")
	_expect(car.damage.engine < health - 0.16 and minf(car.damage.wheels[0], car.damage.wheels[1]) < 0.9,
			"Impact speed damages the engine and near wheel")
	car.damage.impact(18.0, Vector2(1.0, -0.45), car.profile.durability)
	await _seconds(0.15)
	_expect(not car.engine.running, "Critical engine damage shuts it off")
	car.service_vehicle(true, true)
	car.engine.toggle(car.damage.engine)
	_expect(car.engine.running and is_equal_approx(car.engine.fuel, car.profile.tank_litres)
			and is_equal_approx(car.damage.engine, 1.0), "Service restores fuel and mechanical condition")

	await _place(Vector3(0, 0.055, 0))
	car.set_drive_input(-1, 0, false)
	await _seconds(1.8)
	_expect(car.engine.gear == -1 and car.drive_speed < -0.9, "Reverse is geared and speed limited")
	car.engine.toggle(car.damage.engine)
	await _place(Vector3(0, 0.055, 0))
	for index in roundi(Engine.physics_ticks_per_second * 1.6):
		car.push(Vector3.FORWARD)
		await physics_frame
	_expect(car.global_position.z < -0.24 and not car.engine.running, "A stopped engine does not prevent pushing")

	var transmission := Powertrain.new()
	transmission.configure(car.profile)
	transmission.automatic = false
	transmission.shift(1)
	transmission.shift(1)
	for index in Engine.physics_ticks_per_second * 2:
		transmission.force(0.0, 1.0, 1.0, false, 1.0 / Engine.physics_ticks_per_second)
	_expect(not transmission.running, "A loaded manual transmission stalls in too high a gear")
	transmission.toggle(1.0)
	transmission.fuel = 0.002
	for index in Engine.physics_ticks_per_second * 5:
		transmission.force(8.0, 1.0, 1.0, false, 1.0 / Engine.physics_ticks_per_second)
	_expect(not transmission.running and is_zero_approx(transmission.fuel), "An empty tank cuts the engine")
	transmission.configure(car.profile)
	transmission.running = true
	var arcade_fuel := transmission.fuel
	transmission.force(4.0, 1.0, 1.0, true, 0.2)
	_expect(transmission.automatic and transmission.fuel == arcade_fuel, "Arcade simplifies transmission and fuel")

	_track.free()
	var ground := Ground.instantiate()
	root.add_child(ground)
	await _seconds(0.4)
	_expect(ground.car.is_on_floor() and is_instance_valid(ground._rival), "The driving ground opens with a grounded car and race opponent")
	ground._active = true
	await _seconds(105)
	_expect(ground._rival_gate == ground.RACE_GATES.size(), "The race opponent can complete all gates (%d, %s)" % [ground._rival_gate, ground._rival.global_position])
	print("DRIVING PHYSICS: %d failures" % failures)
	quit(int(failures > 0))


func _surface(parent: Node3D, label: String, at: Vector3, size: Vector3, kind: Surface.Kind, wet := 0.0) -> void:
	var body := G.collider(parent, label, at, size)
	body.set_meta(&"road_surface", kind)
	if wet > 0.0:
		body.set_meta(&"surface_wetness", wet)


func _place(where: Vector3, parked := false) -> void:
	car.reset_drive(Transform3D(Basis.IDENTITY, where))
	car.parking_brake = parked
	await _seconds(0.35)


func _seconds(seconds: float) -> void:
	for frame in roundi(Engine.physics_ticks_per_second * seconds):
		await physics_frame


func _expect(condition: bool, message: String) -> void:
	if not condition:
		printerr(message)
		failures += 1
