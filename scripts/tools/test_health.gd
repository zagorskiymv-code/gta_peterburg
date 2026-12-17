extends SceneTree

## godot --headless --path . --fixed-fps 60 --script res://scripts/tools/test_health.gd

const Health = preload("res://scripts/combat/health_component.gd")
const Citizen = preload("res://scripts/npc/citizen_npc.gd")
const Mission = preload("res://scripts/systems/mission_manager.gd")
const R1_WALKS := 4 + 8 + 6 # Matisov, 8th–11th Lines, Rozhdestvenskaya
const R2_WALKS := 4 + 10 + 9 # New Admiralty, 12th–15th Lines, Peski
const R3_WALKS := 5 + 11 + 13 # Salny Buyan, 16th–21st Lines, Nativity parish

var _failures := 0
var _deaths: Array[StringName] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_component()
	change_scene_to_file("res://scenes/world/new_game.tscn")
	await scene_changed
	var world := current_scene
	var player = world.get_node("PlayerSpawn/Player")
	var mission: Mission = world.get_node("MissionManager")
	var save_path := OS.get_temp_dir().path_join("petersburg-health-test-%d.cfg" % OS.get_process_id())
	mission.save_path = save_path
	await _frames(3)
	_press_key(KEY_SPACE)
	player.died.connect(func(reason: StringName) -> void: _deaths.append(reason))
	await _frames(12)
	_expect(player.health.get_current_health() == 10, "New player starts at 10 HP")

	await _test_door_and_hud(world, player)
	await _test_citizen(world)
	await _test_transport_death(world, player, mission)
	await _test_mounted_death(world, player)
	await _test_story_and_save(world, player, mission, save_path)
	DirAccess.remove_absolute(save_path)
	print("HEALTH: %d failures" % _failures)
	quit(int(_failures > 0))


func _test_component() -> void:
	var first := Health.new()
	var second := Health.new()
	var changes: Array[int] = []
	var reasons: Array[StringName] = []
	var sources: Array[Node] = []
	first.health_changed.connect(func(current: int, _maximum: int) -> void: changes.append(current))
	first.died.connect(func(reason: StringName, source: Node, _direction: Vector3) -> void:
		reasons.append(reason)
		sources.append(source))
	_expect(first.get_current_health() == 10 and first.get_max_health() == 10, "Default health")
	for i in 10:
		_expect(first.apply_damage(1, &"test", second) and first.get_current_health() == 9 - i,
				"Accepted point of damage %d" % (i + 1))
	_expect(second.get_current_health() == 10, "Components have independent HP")
	_expect(not first.apply_damage(1) and first.heal(1) == 0, "Depleted component rejects damage and healing")
	_expect(reasons == [&"test"] and sources == [second] and changes.size() == 10,
			"One death notification with the lethal source and one update per hit")
	first.restore_full()
	_expect(first.get_current_health() == 10 and changes.size() == 11, "Full restoration reports 10 HP")
	_expect(not first.apply_damage(0) and not first.apply_damage(-3), "Only positive damage is accepted")
	first.apply_damage(3)
	_expect(first.heal(50) == 3 and first.get_current_health() == 10, "Healing is capped at maximum HP")
	_expect(first.apply_damage(50) and first.get_current_health() == 0 and reasons.size() == 2,
			"Overkill clamps to zero and a new life can end once")
	first.free()
	second.free()


func _test_door_and_hud(world: Node, player: CharacterBody3D) -> void:
	var hud := world.get_node("DistrictHUD/Layout/Health")
	var bar := hud.find_child("HealthBar", true, false) as ProgressBar
	var caption := hud.find_child("HealthValue", true, false) as Label
	_expect(player.health.apply_damage(3), "Player accepts ordinary damage")
	var interiors = world.get_node("DistrictInteriors")
	player.respawn_at(interiors._portals[0].marker.global_position)
	await _frames(8)
	_press_key(KEY_F)
	await _frames(24)
	_expect(interiors._inside and player.health.get_current_health() == 7, "Door and teleport preserve 7 HP")
	_expect(caption.text == "7/10" and is_equal_approx(bar.value, 7.0) and bar.max_value == 10.0,
			"Existing HUD displays the real HP")
	player.respawn_at(interiors._portals[1].marker.global_position)
	await _frames(8)
	_press_key(KEY_F)
	await _frames(8)
	_expect(not interiors._inside and player.health.get_current_health() == 7, "Returning through door preserves HP")


func _test_citizen(world: Node) -> void:
	var citizens := get_nodes_in_group(&"street_citizens")
	var clerk := world.get_node("PalaceEastQuarter/PalaceEastResidents/BindersClerk")
	var workers := get_nodes_in_group(&"ap4_courtyard_workers")
	# The original 16-person fixture predates the surveyed streets. Check
	# against the authored routes, not against the live group's own size.
	var capital := world.get_node("Capital1899")
	var plan: Dictionary = capital.survey
	var extra: Array = plan.get("expanded_walks", [])
	var expected_extra := R1_WALKS + R2_WALKS + R3_WALKS
	_expect(extra.size() == expected_extra, "Authored expansion resident routes")
	var expected := 15 + 169 + 11 + expected_extra # fixed streets, survey, original approaches, extensions
	var central := get_nodes_in_group(&"capital_residents")
	var regional := get_nodes_in_group(&"region_residents")
	var east := world.get_node("EastBirmingham")
	var birmenburg := citizens.filter(func(actor: Node): return actor.get_parent() == east)
	_expect(citizens.size() == 96 + 13 + 12 + expected and birmenburg.size() == 13 and regional.size() == 12,
			"96 Petersburg, 13 Birmenburg, 12 regional, %d capital residents" % expected)
	_expect(workers.size() == 2 and citizens.has(clerk), "Both court workers and the binder's clerk are present")
	for worker_name in ["NevaYardCarrier", "ArtisansErrand"]:
		var worker := world.get_node_or_null("DistrictCitizenPopulation/CourtyardLanes/" + worker_name)
		_expect(worker != null and workers.has(worker) and citizens.has(worker), "Named worker %s is alive" % worker_name)
	_expect(plan.pedestrians.size() == 169 and central.size() == expected, "Original and new capital routes")
	for i in expected:
		var actor := capital.get_node_or_null("CapitalWalker%03d" % i) as Citizen
		_expect(actor != null and actor.variation_seed == 4100+i and central.has(actor)
				and citizens.has(actor), "Distinct living capital walker %d" % i)
	print("POPULATION: ",citizens.size()," street citizens including ",central.size()," capital walkers")
	var citizen: Citizen = world.get_node("CitizenTrial/Resident")
	var partner: Citizen = world.get_node("CitizenTrial/Noble")
	citizen._partner = partner
	partner._partner = citizen
	citizen.state = Citizen.State.TALK
	partner.state = Citizen.State.TALK
	_expect(citizen.health.apply_damage(1) and citizen.health.get_current_health() == 9
			and partner.health.get_current_health() == 10, "NPC instances have independent health")
	_expect(citizen.health.apply_damage(9) and not citizen.health.apply_damage(1), "NPC accepts lethal damage once")
	await _frames(3)
	_expect(is_instance_valid(citizen) and citizen.struck_down and not citizen.is_physics_processing()
			and citizen.velocity.is_zero_approx(), "Dead NPC stops AI and remains for the fall")
	_expect(citizen._partner == null and partner._partner == null, "Death releases both conversation partners")
	_expect(citizen.collision_layer == 0 and not citizen.is_in_group(&"street_citizens"),
			"Dead NPC exits pedestrian collision and the living population")


func _test_transport_death(world: Node, player: CharacterBody3D, mission: Mission) -> void:
	var car = world.get_node("VehicleTrial/BenzVictoria")
	var driving = world.get_node("DistrictDriving")
	player.respawn_at(car.global_position + Vector3.RIGHT * 1.72)
	await _frames(12)
	_press_key(KEY_E)
	await _frames(44)
	_expect(car.has_driver and driving.current_vehicle() == car, "Player boards the existing car")
	var parked: Vector3 = car.global_position
	car.global_position = Vector3(55, -3.0, -56)
	await _frames(12)
	var screen: CanvasLayer = world.get_node("DistrictRespawn/DeathScreen")
	_expect(player.is_dead and player.health.get_current_health() == 0 and _deaths == [&"water"],
			"Vehicle water death reaches the same health and death signal")
	_expect(screen.visible and driving.current_vehicle() == null and car.global_position.distance_to(parked) < 0.3,
			"Existing overlay and vehicle reset run")
	_expect(root.get_camera_3d().name == "DeathCamera", "Driver ejection leaves the death camera active")
	_expect(mission.status == Mission.Status.FAILED, "Player death fails the active mission")
	await _frames(210)
	_expect(not screen.visible and not player.is_dead and player.health.get_current_health() == 10,
			"Actual respawn clears the overlay and restores full health")
	_expect(root.get_camera_3d() == player.get_game_camera(), "Driver respawn returns to the walking camera")


func _test_story_and_save(world: Node, player: CharacterBody3D, mission: Mission, save_path: String) -> void:
	var legacy := ConfigFile.new()
	legacy.set_value("campaign", "current_mission", "the_constable_never_sleeps")
	legacy.set_value("the_constable_never_sleeps", "status", Mission.Status.FAILED)
	legacy.set_value("the_constable_never_sleeps", "stage", 0)
	legacy.set_value("wallet", "rubles", 37)
	_expect(legacy.save(save_path) == OK, "Write isolated legacy-format campaign save")
	player.health.apply_damage(3)
	_expect(mission.resume_story() == "the_constable_never_sleeps" and mission.status == Mission.Status.FAILED,
			"Legacy campaign loads without a health field")
	_press_key(KEY_F4)
	_expect(mission.status == Mission.Status.ACTIVE and player.health.get_current_health() == 7,
			"Retry restores the story contact and preserves the player's health at the checkpoint")
	var officer := world.get_node("ConstableChase/Constable") as Node3D
	_expect(officer.visible, "Retry activates the existing constable")
	var saved := ConfigFile.new()
	_expect(saved.load(save_path) == OK and saved.get_value("wallet", "rubles", 0) == 37,
			"Mission save retains the original wallet")
	_expect(player.health.apply_damage(7, &"test") and _deaths == [&"water", &"water", &"test"]
			and mission.status == Mission.Status.FAILED, "Direct damage uses the same death and campaign flow")


func _test_mounted_death(world: Node, player: CharacterBody3D) -> void:
	var stable := world.get_node("PalaceStables") as Node3D
	var stall := stable.get_node("Horse01") as Node3D
	var riding = world.get_node("DistrictRiding")
	player.respawn_at(stable.to_global(Vector3(stall.position.x, 0.075, -0.41)))
	await _frames(12)
	_press_key(KEY_E)
	await _frames(12)
	var horse: Node3D = riding.mounted_transport()
	_expect(is_instance_valid(horse), "Player mounts an existing stable horse")
	if not is_instance_valid(horse):
		return
	player.health.apply_damage(3)
	horse.global_position = Vector3(55, -3.0, -56)
	await _frames(12)
	_expect(player.is_dead and player.health.get_current_health() == 0 and _deaths == [&"water", &"water"],
			"Mounted drowning depletes health and emits one death")
	_expect(riding.mounted_transport() == null and player.is_physics_processing(), "Drowning dismounts the rider")
	_expect(root.get_camera_3d().name == "DeathCamera", "Dismount leaves the death camera active")
	await _frames(210)
	_expect(not player.is_dead and player.health.get_current_health() == 10, "Mounted death permits another full respawn")


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _press_key(key: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = true
	root.push_input(event)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		_failures += 1
