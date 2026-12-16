extends SceneTree

const Traffic = preload("res://scripts/systems/district_traffic.gd")
const Agent = preload("res://scripts/systems/traffic_agent.gd")
const TrafficCar = preload("res://scripts/vehicles/traffic_victoria.gd")
const Player = preload("res://scripts/player/player_controller.gd")
const Citizen = preload("res://scripts/npc/citizen_npc.gd")
const Geometry = preload("res://scripts/world/district_geometry.gd")
const TEST_ROAD_Y := 128.0
const CITIZEN_SCENE = preload("res://scenes/npc/citizen_npc.tscn")

var _failures := 0
var _player: Player
var _traffic: Traffic


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	change_scene_to_file("res://scenes/world/petersburg_district.tscn")
	await scene_changed
	_player = current_scene.get_node("PlayerSpawn/Player")
	_traffic = current_scene.get_node("DistrictTraffic")
	var mission = current_scene.get_node("MissionManager")
	mission.save_path = OS.get_temp_dir().path_join("petersburg-traffic-%d.cfg" % OS.get_process_id())
	_player.equipment.restore_from(ConfigFile.new())
	await _frames(10)
	var active_routes := {}
	for member: Agent in _traffic._fleet.get_children():
		active_routes[member.lane] = true
	_expect(_traffic._roaming.size() >= 7 and active_routes.size() >= 5, "Traffic uses different routes across city zones")
	_traffic._fleet.queue_free()
	_traffic._carriages.queue_free()
	await _frames(3)
	# Keep the synthetic lanes independent of newly authored buildings and
	# roads, in the same live scene with the real input and traffic systems.
	var pavement := Geometry.collider(_traffic, "NevskyRoadFixture",
			Vector3(0, TEST_ROAD_Y - 0.05, -74), Vector3(40, 0.10, 70))
	await _test_cached_clearance()
	await _test_avoidance()
	await _test_takeover()
	pavement.queue_free()
	await _test_gunfire()
	await _frames(55)
	DirAccess.remove_absolute(mission.save_path)
	print("TRAFFIC INTERACTIONS: %d failures" % _failures)
	quit(int(_failures > 0))


func _test_cached_clearance() -> void:
	var road := _traffic._build_path("ForecastFixture", PackedVector3Array([
		Vector3(600, TEST_ROAD_Y, 0), Vector3(600, TEST_ROAD_Y, -30)]))
	var follower := _agent(road, 8.0)
	follower.enable_roaming([road], 1.0)
	follower.set_physics_process(false)
	await physics_frame
	var start := follower._pose_at(follower.progress)
	_expect(is_equal_approx(follower._braking_distance(2.5, 22.0, start), 2.5)
			and follower._forecast_distance > 2.5, "Clear distant lane stores an extended forecast")
	var leader := _agent(road, 11.6)
	leader.set_physics_process(false)
	await physics_frame
	while posmod(Engine.get_physics_frames() + follower.get_instance_id(), 3) == 0:
		await physics_frame
	follower._forecast_frame = Engine.get_physics_frames() - 1
	_expect(follower._braking_distance(2.5, 22.0, start) < 0.9,
			"A newly occupied lane overrides the cached forecast immediately")
	follower.queue_free()
	leader.queue_free()
	road.queue_free()
	await physics_frame


func _test_avoidance() -> void:
	var road := _traffic._build_path("PassingFixture", PackedVector3Array([
		Vector3(-2.2, TEST_ROAD_Y, -56), Vector3(-2.2, TEST_ROAD_Y, -92)]))
	var leader := _agent(road, 21.0)
	leader.set_physics_process(false)
	var follower := _agent(road, 8.0)
	follower.enable_roaming([road], 1.06)
	var entered_pass := false
	for i in 550:
		await physics_frame
		entered_pass = entered_pass or follower.passing
		if follower.progress > leader.progress + 4.0:
			break
	_expect(entered_pass and follower.progress > leader.progress + 4.0, "Follower passes a stalled car in a clear lane")
	leader.queue_free()
	follower.queue_free()
	await _frames(3)

	var slow := _agent(road, 16.0)
	slow.enable_roaming([road], 0.31)
	var fast := _agent(road, 5.0)
	fast.enable_roaming([road], 1.10)
	var passed_while_moving := false
	for i in 550:
		await physics_frame
		if fast.progress > slow.progress + 1.0 and slow.speed > 0.6:
			passed_while_moving = true
			break
	_expect(passed_while_moving, "A faster car overtakes a moving slower car")
	slow.queue_free()
	fast.queue_free()
	await _frames(3)

	var route := _traffic._build_path("OncomingFixture", PackedVector3Array([
		Vector3(-2.2, TEST_ROAD_Y, -89), Vector3(-2.2, TEST_ROAD_Y, -57)]))
	var one := _agent(road, 7.0)
	var two := _agent(route, 7.0)
	one.enable_roaming([road], 0.90)
	two.enable_roaming([route], 0.91)
	await _frames(690)
	_expect(one.progress > 22.0 and two.progress > 20.0, "Oncoming vehicles give each other room at a bottleneck")
	one.queue_free()
	two.queue_free()
	await _frames(4)

	var alternate := _traffic._build_path("AlternateFixture", PackedVector3Array([
		Vector3(-2.2, TEST_ROAD_Y, -56), Vector3(-2.2, TEST_ROAD_Y, -91)]))
	var chooser := _agent(road, 8.0)
	chooser.enable_roaming([road, alternate], 1.0)
	chooser._route_again = 0.0
	await _frames(95)
	_expect(chooser.lane == alternate and chooser.distance_driven > 1.0, "Driver changes to a compatible route without stopping")
	chooser.queue_free()
	await _frames(3)


func _test_takeover() -> void:
	var road := _traffic._build_path("TakeoverFixture", PackedVector3Array([Vector3(-2.2, TEST_ROAD_Y, -60), Vector3(-2.2, TEST_ROAD_Y, -80)]))
	var traffic_car := _occupied_agent(road, 7.0)
	var model := traffic_car.get_node("TrafficVictoria") as TrafficCar
	var lamps := model.get_node("VictoriaModel").find_children("RedLens", "MeshInstance3D", true, false)
	traffic_car.request_service_stop(true)
	await _frames(3)
	_expect(lamps.size() == 2 and lamps.all(func(lamp: MeshInstance3D) -> bool:
		return lamp.material_override.emission_energy_multiplier > 0.0), "NPC brake lamps light during a stop")
	traffic_car.request_service_stop(false)
	await _frames(3)
	_expect(lamps.all(func(lamp: MeshInstance3D) -> bool:
		return is_zero_approx(lamp.material_override.emission_energy_multiplier)), "NPC brake lamps clear after the stop")
	var driver := model.driver()
	driver.health.apply_damage(2, &"test")
	_player.respawn_at(traffic_car.to_global(Vector3(1.62, 0.032, 0)))
	await _frames(12)
	_key(KEY_E)
	await _frames(75)
	var driving = current_scene.get_node("DistrictDriving")
	var taken = driving.current_vehicle()
	_expect(not is_instance_valid(traffic_car) and taken != null and taken.has_driver and taken.paint == 2,
			"E ejects the driver and puts the player in the same model and paint")
	_expect(driver.vehicle_body() == null and driver.health.get_current_health() == 8 and driver.is_fleeing(),
			"The living driver keeps their health and flees on foot")
	if taken:
		Input.action_press("move_forward")
		await _frames(70)
		Input.action_release("move_forward")
		_expect(taken.drive_speed > 1.0, "The taken car uses the existing driving controller")
		_key(KEY_E)
		await _frames(100)
		_expect(driving.current_vehicle() == null and _player.is_physics_processing(), "Player exits the taken vehicle normally")
	driver.queue_free()
	await _frames(5)


func _test_gunfire() -> void:
	var road := _traffic._build_path("OccupantHitFixture", PackedVector3Array([Vector3(-2.2, 0, -63), Vector3(-2.2, 0, -86)]))
	var traffic_car := _occupied_agent(road, 10.0)
	traffic_car.request_service_stop(true)
	var driver := (traffic_car.get_node("TrafficVictoria") as TrafficCar).driver()
	var witness := CITIZEN_SCENE.instantiate() as Citizen
	witness.position = Vector3(3.9, 0.08, -76.7)
	current_scene.add_child(witness)
	var distant := CITIZEN_SCENE.instantiate() as Citizen
	distant.position = Vector3(2.5, 0.08, -35)
	current_scene.add_child(distant)
	var initial: Vector3 = witness.global_position
	_player.respawn_at(Vector3(2.0, 0.08, -73.3))
	_player.inventory.grant(&"period_pistol")
	_player.equipment.select_slot(1)
	await _frames(10)
	_player.set_physics_process(false)
	var gun := _player.firearm
	var camera := Camera3D.new()
	current_scene.add_child(camera)
	var site := _player.global_position + Vector3.UP * 1.25
	_fire_at(camera, site, driver.global_position + Vector3.UP * 0.35)
	_expect(driver.health.get_current_health() == 7, "A body shot wounds the seated driver without detaching them")
	_expect(witness.is_fleeing() and not distant.is_fleeing(), "A real street shot scares nearby pedestrians within hearing distance")
	await _frames(34)
	_expect(witness.global_position.distance_to(initial) > 0.70, "Scared pedestrians actually run along safe ground")
	gun.tick(_player, 0.45, false, true)
	_fire_at(camera, site, driver.visual.head_hit_center())
	_expect(driver.health.is_dead() and traffic_car._driver_lost, "A fatal shot kills the driver and stops their vehicle")
	camera.queue_free()
	traffic_car.queue_free()
	witness.queue_free()
	distant.queue_free()
	_player.set_physics_process(true)
	await _frames(4)


func _fire_at(camera: Camera3D, origin: Vector3, target: Vector3) -> void:
	camera.global_position = origin
	camera.look_at(target)
	var direction := origin.direction_to(target)
	_player.firearm.request_shot()
	_player.firearm.orient_and_fire(_player, camera, direction, origin)


func _agent(path: Path3D, offset: float) -> Agent:
	var agent := Agent.new()
	_traffic.add_child(agent)
	agent.setup(path, Agent.Profile.AUTOMOBILE, offset)
	return agent


func _occupied_agent(path: Path3D, offset: float) -> Agent:
	var agent := _agent(path, offset)
	agent.add_to_group(&"traffic_hijackable")
	var model := TrafficCar.new()
	model.name = "TrafficVictoria"
	model.paint_index = 2
	agent.add_child(model)
	return agent


func _key(key: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	event.pressed = true
	root.push_input(event, true)


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)
