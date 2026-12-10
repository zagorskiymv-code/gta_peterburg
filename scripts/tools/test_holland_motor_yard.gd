extends SceneTree

## godot --headless --path . --fixed-fps 60 --script res://scripts/tools/test_holland_motor_yard.gd

const Site = preload("res://scripts/world/holland_motor_yard.gd")
const Victoria = preload("res://scripts/vehicles/benz_victoria.gd")
const Driver = preload("res://scripts/vehicles/district_driving.gd")
const Player = preload("res://scripts/player/player_controller.gd")

var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	change_scene_to_file("res://scenes/world/petersburg_district.tscn")
	await scene_changed
	var district := current_scene
	var car := district.get_node("VehicleTrial/Racer1899") as Victoria
	var player := district.get_node("PlayerSpawn/Player") as Player
	var driving := district.get_node("DistrictDriving") as Driver
	var yard := district.get_node("Infill/UrbanBlocks/HollandMotorYard") as Node3D
	var repair := yard.get_node("RepairBay") as Marker3D
	var fuel := yard.get_node("FuelBay") as Marker3D
	var mission = district.get_node("MissionManager")
	mission.save_path = OS.get_temp_dir().path_join("petersburg-motor-yard-%d.cfg" % OS.get_process_id())
	await _frames(8)
	_expect(car.global_position.distance_to(yard.to_global(Site.GARAGE_BAY)) < 0.10 and car.is_on_floor(),
			"The city racer spawns on the floor inside the garage")
	_check_road(district, yard, car)
	player.respawn_at(car.to_global(Vector3(1.63, 0.025, 0)))
	await _frames(12)
	_key(KEY_E)
	await _frames(46)
	_expect(driving.current_vehicle() == car and car.has_driver, "E seats the player inside the parked racer")

	Input.action_press("move_forward")
	for tick in 240:
		await physics_frame
		if car.global_position.z < 70.90:
			break
	Input.action_release("move_forward")
	_expect(car.global_position.z < 70.90 and car.is_on_floor(), "The real racer crosses the threshold onto the city street")

	car.reset_drive(Transform3D(Basis(Vector3.UP, PI), Vector3(repair.global_position.x, 0.075, 72.40)))
	await _frames(12)
	Input.action_press("move_forward")
	for tick in 220:
		await physics_frame
		if car.global_position.z >= repair.global_position.z - 0.50:
			break
	Input.action_release("move_forward")
	_expect(car.global_position.distance_to(repair.global_position) < 0.8, "The car drives from the street into the repair bay")
	car.reset_drive(Transform3D(car.global_basis, car.global_position + Vector3.UP * 0.025))
	await _frames(8)

	car.damage.engine = 0.30
	car.damage.wheels.fill(0.52)
	car.engine.fuel = 1.6
	_key(KEY_U)
	await _frames(2)
	_expect(car.damage.engine < 0.40, "Service requires the engine to be off")
	_key(KEY_I)
	_key(KEY_U)
	await _frames(3)
	_expect(car.damage.engine == 1.0 and car.damage.wheels[0] == 1.0 and car.engine.fuel < 2.0,
			"The workshop repairs engine and wheels while preserving fuel")

	car.reset_drive(Transform3D(Basis.IDENTITY, fuel.global_position + Vector3.UP * 0.025))
	await _frames(8)
	car.damage.engine = 0.60
	_key(KEY_U)
	await _frames(3)
	_expect(is_equal_approx(car.engine.fuel, car.profile.tank_litres) and car.damage.engine == 0.60,
			"The outdoor petrol station fills the tank independently")
	DirAccess.remove_absolute(mission.save_path)
	print("HOLLAND MOTOR YARD: %d failures" % _failures)
	quit(int(_failures > 0))


func _check_road(district: Node3D, yard: Node3D, car: Victoria) -> void:
	var space := district.get_world_3d().direct_space_state
	for lane: Vector2 in [Vector2(Site.GARAGE_BAY.x, -11.2),
			Vector2(Site.REPAIR_BAY.x, -5.3), Vector2(10.0, 14.5)]:
		for i in 12:
			var at := yard.to_global(Vector3(lane.x, 0, lerpf(-4.2, lane.y, float(i) / 11.0)))
			var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.65, at - Vector3.UP * 0.14,
					1, [car.get_rid()])
			var hit := space.intersect_ray(query)
			_expect(not hit.is_empty() and absf(hit.position.y - Site.ROAD_LEVEL) < 0.045,
					"Garage, workshop and island access meet the carriageway without gaps")


func _key(key: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	event.pressed = true
	root.push_input(event, true)


func _frames(count: int) -> void:
	for frame in count:
		await physics_frame


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)
