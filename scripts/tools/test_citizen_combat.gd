extends SceneTree

## godot --headless --path . --fixed-fps 60 --script res://scripts/tools/test_citizen_combat.gd
## Run with a window to also verify that a real player strike triggers retaliation.

const PlayerScene := preload("res://scenes/player/player.tscn")
const CitizenScene := preload("res://scenes/npc/citizen_npc.tscn")
const Player = preload("res://scripts/player/player_controller.gd")
const Citizen = preload("res://scripts/npc/citizen_npc.gd")
const Combat = preload("res://scripts/npc/citizen_combat.gd")
const ContactEffects = preload("res://scripts/combat/contact_effects.gd")

var _failures := 0
var _arena: Node3D
var _player: Player
var _hits: Array[Node] = []
var _effects: ContactEffects


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await _setup_arena()
	await _test_provocation_and_retaliation()
	await _setup_arena()
	await _test_missed_counterattack()
	await _setup_arena()
	await _test_blocked_pursuit()
	await _setup_arena()
	await _test_step_pursuit()
	await _setup_arena()
	await _test_ledge()
	await _setup_arena()
	await _test_independent_fights()
	if DisplayServer.get_name() != "headless":
		await _setup_arena()
		await _test_effect_budget()
	await _test_world_contexts()
	print("CITIZEN COMBAT: %d failures" % _failures)
	quit(int(_failures > 0))


func _setup_arena() -> void:
	if is_instance_valid(_arena):
		_arena.queue_free()
		await process_frame
	_arena = Node3D.new()
	root.add_child(_arena)
	_effects = ContactEffects.new()
	_arena.add_child(_effects)
	_box(_arena, Vector3(0, -0.10, 0), Vector3(25, 0.20, 25))
	_player = PlayerScene.instantiate() as Player
	_player.position.y = 0.04
	_player.add_to_group(&"district_explorer")
	_arena.add_child(_player)
	_player.get_node("CameraPivot/SpringArm3D/Camera3D").make_current()
	_hits.clear()
	_player.health.damage_taken.connect(func(amount: int, reason: StringName, source: Node, _direction: Vector3) -> void:
		if reason == &"unarmed":
			_expect(amount == 1, "A counterattack deals 1 HP")
			_hits.append(source))
	await _frames(8)


func _test_provocation_and_retaliation() -> void:
	var anchor := Vector3(0, 0.04, -0.82)
	var route := Path3D.new()
	route.curve = Curve3D.new()
	route.curve.add_point(anchor + Vector3(0, 0, -2.0))
	route.curve.add_point(anchor + Vector3(0, 0, -3.0))
	_arena.add_child(route)
	var citizen := _spawn(_arena, anchor, route)
	var partner := _spawn(_arena, Vector3(1.75, 0.04, -0.82))
	await _frames(18)
	_expect(citizen.combat == null and partner.combat == null and _hits.is_empty(), "Neutral citizens do not attack")
	citizen.health.apply_damage(0, &"unarmed", _player)
	citizen.health.apply_damage(1, &"unarmed", partner)
	_expect(citizen.combat == null, "Rejected damage and damage from a non-player cannot trigger retaliation")
	citizen.health.heal(1)

	var graphical := DisplayServer.get_name() != "headless"
	if graphical:
		_player.camera_yaw = PI
		_player._update_camera_pivot()
		_click()
		await _frames(35)
		_expect(citizen.combat == null and citizen.health.get_current_health() == 10, "A real player miss leaves the citizen neutral")
		_player.camera_yaw = 0.0
		_player._update_camera_pivot()
	citizen._partner = partner
	partner._partner = citizen
	citizen._attention_time = 3.0
	partner._attention_time = 3.0
	if graphical:
		_click()
		await _frames(13)
	else:
		_provoke(citizen)
	_expect(citizen.combat != null and citizen.combat.state == Combat.State.ALERT,
			"Accepted player hit enters ALERT")
	_expect(citizen._partner == null and partner._partner == null and partner.combat == null,
			"The hit ends both sides of the conversation without provoking the partner")
	if citizen.combat == null:
		return
	var brain := citizen.combat
	_player.global_position.z = 2.2
	await _frames(3)
	_expect(citizen.visual.enable_melee_animation and not citizen.visual._melee_reaction.is_zero_approx()
			and brain.melee.stance_weight > 0.0, "Reaction and guard are applied on the existing humanoid rig")
	await _frames(42)
	_expect(citizen.global_position.z > anchor.z + 0.2 and -citizen.global_basis.z.z > 0.80,
			"Citizen turns to pursue a retreating player")
	for i in 200:
		if not _hits.is_empty():
			break
		await physics_frame
	_expect(_hits == [citizen] and _player.health.get_current_health() == 9, "Pursuer closes to a physical hit for 1 HP")
	if graphical:
		_expect(_effects._bursts.size() == 1, "A real counterattack on the player creates one burst")
	await _frames(16)
	_expect(_hits.size() == 1, "A sustained overlap does not repeat the same strike")

	_player.global_position.z = 8.0
	await _frames(8)
	_expect(brain.target == null and brain.state == Combat.State.RETURN, "Exceeding the leash releases the player")
	await _frames(330)
	_expect(brain.state == Combat.State.IDLE and citizen.route == route and citizen.global_position.z < anchor.z - 1.0,
			"Citizen retraces its steps and resumes the original Path3D")


func _test_missed_counterattack() -> void:
	var citizen := _spawn(_arena, Vector3(0, 0.04, -0.80))
	await _frames(5)
	_provoke(citizen)
	await _wait_for_swing(citizen)
	_expect(citizen.combat.melee.is_attacking(), "Provoked citizen prepares a strike")
	var bystander := _spawn(_arena, _player.global_position)
	_player.global_position.x = 2.1
	await _frames(33)
	_expect(_hits.is_empty() and _player.health.get_current_health() == 10, "Evading the fist during the windup prevents damage")
	_expect(bystander.health.get_current_health() == 10, "A bystander crossing the fist's path is never a counterattack target")
	bystander.queue_free()
	await _frames(2)
	var brain := citizen.combat
	_player.global_position = citizen.global_position + Vector3(0, 0, 0.81)
	await _wait_for_swing(citizen)
	_expect(brain.melee.is_attacking(), "Citizen can attack again after recovery")
	citizen.health.apply_damage(9, &"unarmed", _player, Vector3.FORWARD)
	await _frames(45)
	_expect(brain.state == Combat.State.DISABLED and brain.target == null and _hits.is_empty(),
			"Death during the next windup cancels the attack")


func _test_blocked_pursuit() -> void:
	var citizen := _spawn(_arena, Vector3(0, 0.04, -0.80))
	await _frames(5)
	_provoke(citizen)
	_player.global_position.z = 2.8
	_box(_arena, Vector3(0, 0.96, 0.4), Vector3(3.0, 1.92, 0.13))
	await _frames(160)
	_expect(citizen.combat.state == Combat.State.IDLE and citizen.global_position.z < 0.25 and citizen.is_on_floor(),
			"Blocked line of sight ends pursuit; citizen stays on its side of the wall and on the floor")
	_expect(_hits.is_empty(), "A wall prevents counterattack damage")


func _test_step_pursuit() -> void:
	var citizen := _spawn(_arena, Vector3(0, 0.04, -0.82))
	await _frames(5)
	_provoke(citizen)
	_box(_arena, Vector3(0, 0.075, 2.0), Vector3(3.0, 0.15, 4.0))
	_player.global_position = Vector3(0, 0.18, 2.2)
	await _frames(115)
	_expect(citizen.is_on_floor() and citizen.global_position.y > 0.13 and citizen.global_position.z > 0.7,
			"Combat pursuit uses the existing step geometry logic to climb a curb")


func _test_ledge() -> void:
	_box(_arena, Vector3(0, -0.10, 15.0), Vector3(3.0, 0.20, 2.0))
	_player.global_position = Vector3(0, 0.04, 14.5)
	var citizen := _spawn(_arena, Vector3(0, 0.04, 11.4))
	await _frames(8)
	_provoke(citizen)
	var furthest := citizen.global_position.z
	for i in 230:
		await physics_frame
		furthest = maxf(furthest, citizen.global_position.z)
	_expect(furthest < 12.5 and citizen.is_on_floor() and citizen.combat.target == null,
			"Combat pursuit stops at an unsupported edge and then disengages")


func _test_independent_fights() -> void:
	var fighters: Array[Citizen] = []
	for site in [Vector3(-0.81, 0.04, 0), Vector3(0.81, 0.04, 0), Vector3(0, 0.04, -0.81)]:
		fighters.append(_spawn(_arena, site))
	var observer := _spawn(_arena, Vector3(1.70, 0.04, 1.5))
	var protected := _spawn(_arena, Vector3(-2, 0.04, 2))
	protected.add_to_group(&"story_contacts")
	await _frames(5)
	_provoke(protected)
	_expect(protected.combat == null, "Story protection blocks even a directly granted damage event")
	for citizen in fighters:
		_provoke(citizen)
	await _frames(75)
	for citizen in fighters:
		_expect(citizen.combat.target == _player and _hits.has(citizen) and citizen.health.get_current_health() == 9,
				"Each of three fighters can hit the player without hitting fellow NPCs")
	_expect(observer.combat == null and observer.health.get_current_health() == 10, "Bystander does not join the fight")
	paused = true
	for citizen in fighters:
		_expect(citizen.combat.target == null, "Pause clears the opponent before another physics tick")
	paused = false
	for citizen in fighters:
		_provoke(citizen)
	_player.die(&"test")
	for citizen in fighters:
		_expect(citizen.combat.target == null and not citizen.combat.melee.is_attacking(),
				"Player death immediately cancels each independent counterattack")


func _test_world_contexts() -> void:
	_arena.queue_free()
	change_scene_to_file("res://scenes/world/petersburg_district.tscn")
	await scene_changed
	_player = current_scene.get_node("PlayerSpawn/Player")
	var driving = current_scene.get_node("DistrictDriving")
	var car = current_scene.get_node("VehicleTrial/BenzVictoria")
	_player.respawn_at(car.global_position + Vector3.RIGHT * 1.72)
	await _frames(12)
	var citizen := _spawn(current_scene, _player.global_position + Vector3(0, 0, -0.80))
	await _frames(5)
	_provoke(citizen)
	_press_key(KEY_E)
	await _frames(44)
	_expect(driving.current_vehicle() == car and citizen.combat.target == null
			and not citizen.combat.melee.is_attacking(), "Entering the real car clears the citizen's target and attack")
	_press_key(KEY_E)
	await _frames(44)
	var interiors = current_scene.get_node("DistrictInteriors")
	_player.respawn_at(interiors._portals[0].marker.global_position)
	await _frames(8)
	var doorman := _spawn(current_scene, _player.global_position + Vector3(0, 0, -0.82))
	await _frames(4)
	_provoke(doorman)
	_press_key(KEY_F)
	await _frames(12)
	_expect(interiors._inside and doorman.combat.target == null and not doorman.combat.melee.is_attacking(),
			"Entering the real interior cancels street pursuit")

	change_scene_to_file("res://scenes/world/new_game.tscn")
	await scene_changed
	for path in ["StoryContacts/Baranov", "HorseDelivery/Frolov", "HorseDelivery/Stablehand", "ConstableChase/Constable"]:
		var contact := current_scene.get_node_or_null(path)
		_expect(contact != null and contact.is_in_group(&"story_contacts") and not contact.get_node("Health").accepts_damage(),
				"Scripted contact remains outside the street combat system: " + path)


func _test_effect_budget() -> void:
	var at := _player.global_position + Vector3.UP
	for i in 15:
		_effects.show_contact(_player, at, Vector3.FORWARD, 0.45, true)
	_expect(_effects._bursts.size() == 8 and _effects._stains.size() == 10, "Crowded combat caps simultaneous effects")
	await _frames(35)
	_expect(_effects._bursts.is_empty(), "All capped particles expire")
	await _frames(456)
	_expect(_effects._stains.is_empty(), "Ground marks fade and expire")
	_effects.show_contact(_player, at, Vector3.FORWARD, 0.45, true)
	_effects.set_quality(ContactEffects.Quality.LOW)
	_effects.show_contact(_player, at, Vector3.FORWARD, 0.45, true)
	_expect(_effects._stains.is_empty() and _effects._bursts.size() == 1 and _effects._bursts[0].amount == 11,
			"Low quality reduces particle count and removes stains")
	_effects.set_quality(ContactEffects.Quality.OFF)
	_effects.show_contact(_player, at, Vector3.FORWARD, 0.45, true)
	_expect(_effects._bursts.is_empty(), "Effects can be disabled completely")
	await _frames(35)


func _wait_for_swing(citizen: Citizen) -> void:
	for i in 160:
		if citizen.combat.melee.is_attacking():
			return
		await physics_frame


func _provoke(citizen: Citizen) -> void:
	citizen.health.apply_damage(1, &"unarmed", _player, (citizen.global_position - _player.global_position).normalized())


func _spawn(parent: Node3D, at: Vector3, route: Path3D = null) -> Citizen:
	var citizen := CitizenScene.instantiate() as Citizen
	citizen.position = at
	citizen.wait_time = 60.0
	citizen.route = route
	parent.add_child(citizen)
	return citizen


func _box(parent: Node3D, at: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.position = at
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	parent.add_child(body)


func _click() -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		root.push_input(event)


func _press_key(key: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	event.pressed = true
	root.push_input(event)


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _expect(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		_failures += 1
