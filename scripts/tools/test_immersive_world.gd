extends SceneTree

const City = preload("res://scripts/city/city_simulation.gd")
const Wallet = preload("res://scripts/systems/wallet.gd")
const Driving = preload("res://scripts/vehicles/district_driving.gd")
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	change_scene_to_file("res://scenes/tools/city_simulation_lab.tscn")
	await scene_changed
	var city := current_scene.get_node("CitySimulation") as City
	city.panel.close()
	city.record.path = OS.get_temp_dir().path_join("immersive_world_%d.cfg" % OS.get_process_id())
	city.record.data.clear()
	city.record.commit(func(file: ConfigFile) -> bool:
		file.set_value("campaign_fixture", "stage", "preserved")
		return Wallet.apply_kopecks(file, 100))
	var player := city.player
	var interiors := city.interiors
	var key := InputEventKey.new()
	key.physical_keycode = KEY_F
	key.pressed = true
	await physics_frame
	var space := player.get_world_3d().direct_space_state
	var sidewalk := Vector3(-8.6, 0, -36)
	for kind in [City.CivicRoom.Kind.TAVERN, City.CivicRoom.Kind.SHOP, City.CivicRoom.Kind.STATION]:
		var entry := interiors.venue_door(kind).marker.global_position
		var route := city.pathways.route(sidewalk, entry, space)
		_expect(not route.is_empty() and route[-1].distance_squared_to(entry) < 0.1,
				"Pedestrian graph reaches civic entrance %d" % kind)
	var opened := 0
	for door in interiors._portals:
		if door.inside:
			continue
		var room: Node3D = interiors._venue_room(door)
		var kind: int = room.get_meta(&"civic_kind", -1)
		if kind < 0:
			continue
		opened += 1
		_expect(not room.has_meta(&"furnished"), "Rooms build on first entry")
		player.respawn_at(door.marker.global_position)
		await physics_frame
		await physics_frame
		interiors._unhandled_key_input(key)
		_expect(interiors.civic_kind() == kind and room.visible, "Street door opens room %d" % kind)
		_expect(room.has_meta(&"furnished"), "Visited room contains furnishings")
		await physics_frame
		await physics_frame
		_expect(player.is_on_floor(), "Interior has a physical floor")
		interiors._unhandled_key_input(key)
		_expect(interiors.civic_kind() == -1 and not room.visible, "Room exits and sleeps")

	_expect(opened == 6, "All six public doors can be used")

	var door := interiors.venue_door(City.CivicRoom.Kind.TAVERN)
	var guest := city.citizens[0]
	var guest_original := guest.global_position
	interiors.begin_visit(door, guest)
	_expect(not guest.visible and not guest.can_process(), "Indoor guest sleeps while room is closed")
	player.respawn_at(door.marker.global_position)
	await physics_frame
	await physics_frame
	interiors._unhandled_key_input(key)
	guest.visible = interiors.is_venue_open(door)
	guest.process_mode = Node.PROCESS_MODE_INHERIT
	_expect(guest.global_position.distance_to(player.global_position) < 10, "Same citizen appears inside the tavern")
	_expect(interiors.end_visit(door, guest), "Visitor can leave through an unblocked door")
	await physics_frame
	await physics_frame
	interiors._unhandled_key_input(key)
	guest.clear_city_pursuit()
	guest.global_position = guest_original

	var constable := city.patrols[0]
	var guard_original := constable.global_transform
	constable.global_position = Vector3(3.9, 0.1, -60)
	constable.rotation.y = 0.0
	player.respawn_at(Vector3(3.9, 0.1, -62))
	city.law.officer = constable
	city.record.data.law = {"state": City.Law.State.PURSUIT, "serious": true, "point": player.global_position}
	city.law.surrender(player)
	_expect(city.law.escorting(), "A visible patrol takes the player into custody")
	city.law.guide_to_station(player, interiors.station_entrance(), city.patrols)
	_expect(constable._city_pursuit.is_finite(), "Escort receives a movement target")
	_expect(_saved_escort(city), "Escort persists in the shared save")
	player.respawn_at(interiors.station_entrance())
	await physics_frame
	await physics_frame
	interiors._unhandled_key_input(key)
	_expect(interiors.at_station(), "Station door is accessible")
	city._open_custody()
	city.panel.buttons[0].pressed.emit()
	_expect(city.record.data.law.has("search"), "Personal search is recorded")
	city.panel.buttons[0].pressed.emit()
	_expect(city.law.state() == City.Law.State.PEACE and city.record.funds() == 60, "Release pays one fine")
	await physics_frame
	await physics_frame
	interiors._unhandled_key_input(key)
	constable.global_transform = guard_original

	var coach := city.cab.traffic.carriages[0]
	coach.set_physics_process(false)
	var lane := city.cab.traffic.lanes[&"NevskyToBridge"]
	coach.lane = lane
	coach.progress = 27.0
	coach.speed = 0.0
	coach._apply_pose()
	player.respawn_at(coach.to_global(Vector3(1.37, 0.04, 1.16)))
	city.cab.hail(coach)
	_expect(city.cab.coach == coach, "Nearest cab accepts a hail")
	await physics_frame
	await physics_frame
	_expect(city.cab.aboard and city.record.funds() == 52 and player.passenger_view, "Boarding charges the fare once")
	var boarded_at := player.global_position
	coach.progress += 4.0
	coach._apply_pose()
	await physics_frame
	await physics_frame
	_expect(player.global_position.distance_to(boarded_at) > 3.0, "Passenger follows the coach")
	city.cab.request_exit()
	for i in 12:
		await physics_frame
	_expect(not city.cab.aboard and player.is_physics_processing(), "Alighting restores the player")
	var fleet := city.cab.traffic.get_node("CarriageFleet")
	fleet.queue_free()
	await process_frame
	await process_frame
	_expect(city.cab.candidate() == null and city.cab.traffic.carriages.is_empty(),
			"Removed traffic cannot be hailed")

	var driving := city.driving as Driving
	var car := driving._car
	driving.set_physics_process(false)
	driving._driving = true
	var job: Dictionary = City.Economy.JOBS[1]
	_expect(city.economy.accept(job, city.now), "Cargo commission accepted")
	player.respawn_at(city._at_post(job.start))
	car.velocity = Vector3.ZERO
	city._act_on_cargo(job)
	city._update_job()
	_expect(is_instance_valid(city._cargo) and city._cargo.get_parent() == car, "Loading binds visible crates to the car")
	city.economy.active_job().travelled = 13.0
	player.respawn_at(city._at_post(job.finish))
	city._act_on_cargo(job)
	_expect(city.economy.active_job().is_empty() and city.record.funds() == 80, "Delivery settles the contract once")
	city._act_on_cargo(job)
	_expect(city.record.funds() == 80, "Duplicate delivery cannot be paid")
	car.global_position = city.race.point(0) + Vector3(3.4, 0.05, 0)
	_expect(city.race.start(car), "Physical rival starts on Nevsky")
	if city.race.opponent:
		for i in range(1, city.race.SECTORS + 1):
			car.global_position = city.race.point(i * city.race.SECTOR)
			city.race._physics_process(1.0 / 60.0)
		_expect(not city.race.opponent and city.record.funds() == 115, "Ordered checkpoints award one race prize")
	driving._driving = false
	driving.set_physics_process(true)
	var saved := ConfigFile.new()
	saved.load(city.record.path)
	_expect(saved.get_value("campaign_fixture", "stage", "") == "preserved", "Transactions preserve other save sections")
	DirAccess.remove_absolute(city.record.path)
	print("IMMERSIVE WORLD: %d failures" % failures)
	quit(0 if failures == 0 else 1)


func _saved_escort(city: City) -> bool:
	var copy := City.Record.new()
	copy.path = city.record.path
	copy.load_state()
	return copy.data.get("law", {}).get("escort", false)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)
