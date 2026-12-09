extends SceneTree

## godot --path . --resolution 960x540 --fixed-fps 60 --script res://scripts/tools/test_melee.gd
## Uses a window because the headless display driver cannot capture the mouse.

const Citizen = preload("res://scenes/npc/citizen_npc.tscn")
const Player = preload("res://scripts/player/player_controller.gd")
const Conversation = preload("res://scripts/world/mission_conversation.gd")
const ContactEffects = preload("res://scripts/combat/contact_effects.gd")

var _failures := 0
var _player: Player
var _first: CharacterBody3D
var _second: CharacterBody3D
var _starts: Array[int] = []
var _hits: Array[Node] = []
var _effects: ContactEffects


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Run test_melee.gd with a graphical display to test mouse capture.")
		quit(1)
		return
	change_scene_to_file("res://scenes/world/petersburg_district.tscn")
	await scene_changed
	_player = current_scene.get_node("PlayerSpawn/Player")
	var mission = current_scene.get_node("MissionManager")
	var save_path := OS.get_temp_dir().path_join("petersburg-melee-%d.cfg" % OS.get_process_id())
	mission.save_path = save_path
	_player.equipment.restore_from(ConfigFile.new())
	_effects = current_scene.get_node("ContactEffects")
	_effects.set_quality(ContactEffects.Quality.FULL)
	_player.camera_yaw = 0.0
	_player._update_camera_pivot()
	_player.melee.attack_started.connect(func(index: int) -> void: _starts.append(index))
	_player.melee.hit_landed.connect(func(target: Node, _attack) -> void: _hits.append(target))
	await _frames(12)
	_first = _spawn_target("MeleeTargetOne", Vector3(0, 0, -0.81))
	_second = _spawn_target("MeleeTargetTwo", Vector3(4, 0, -0.81))
	await _frames(3)

	await _test_click_and_hold()
	await _test_combo()
	await _test_extended_reach()
	await _test_misses()
	await _test_contexts()
	await _test_movement()
	DirAccess.remove_absolute(save_path)
	print("MELEE: %d failures" % _failures)
	quit(int(_failures > 0))


func _test_click_and_hold() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_click()
	await _frames(2)
	_expect(Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and _starts.is_empty(), "First click only captures the cursor")
	_mouse(true)
	await _frames(4)
	_expect(_starts == [0] and _first.health.get_current_health() == 10, "Single press starts jab with no damage during windup")
	_expect(_effects._bursts.is_empty(), "Windup produces no contact spray")
	await _frames(15)
	_expect(_effects._bursts.size() == 1, "One successful hit creates one short directional burst")
	await _frames(45)
	_expect(_starts == [0] and _hits == [_first] and _first.health.get_current_health() == 9,
			"Hold produces one strike and each contact window applies exactly 1 HP")
	_expect(_effects._bursts.is_empty(), "Completed burst has been removed")
	_mouse(false)
	_first.position.x = 4.0
	_starts.clear()
	_click()
	_click()
	_click()
	await _frames(40)
	_expect(_starts == [0], "Early repeated presses cannot queue a continuation outside its window")


func _test_combo() -> void:
	_starts.clear()
	_hits.clear()
	_first.position.x = 0.0
	_click()
	await _frames(17)
	_click()
	_click()
	_click()
	await _frames(14)
	_first.position.x = 4.0
	_second.position.x = 0.0
	_expect(_starts == [0, 1], "Only a single follow-up enters the queue")
	await _frames(16)
	_click()
	await _frames(18)
	_second.position.x = 4.0
	_first.position.x = 0.0
	await _frames(19)
	_click()
	await _frames(34)
	_expect(_starts == [0, 1, 2] and not _player.melee.is_attacking(), "Jab, cross and hook recover in order without a fourth strike")
	_expect(_hits == [_first, _second, _first] and _first.health.get_current_health() == 7
			and _second.health.get_current_health() == 9, "Three animated strikes can hit two different people")


func _test_extended_reach() -> void:
	var target := _spawn_target("ExtendedReach", Vector3(0, 0, -0.94))
	_first.position.x = 4.0
	_hits.clear()
	await _frames(3)
	_click()
	await _frames(23)
	_expect(_hits == [target] and target.health.get_current_health() == 9,
			"The slightly extended punch hits at the outer edge")
	_expect(target.visual._blood_marks.size() == 1, "Punches leave a mark on the character")
	target.queue_free()
	await _frames(30)


func _test_misses() -> void:
	_first.position.x = 0.0
	_hits.clear()
	var wall := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.0, 2.0, 0.08)
	collider.shape = shape
	wall.add_child(collider)
	wall.position = _player.global_position + Vector3(0, 1.0, -0.39)
	current_scene.add_child(wall)
	await _frames(2)
	_click()
	await _frames(18)
	_expect(_effects._bursts.is_empty(), "A wall blocks contact effects")
	await _frames(18)
	_expect(_hits.is_empty() and _first.health.get_current_health() == 7, "A thin wall blocks a strike against an otherwise hittable person")
	wall.queue_free()
	_first.position.z = _player.global_position.z - 1.65
	_second.position = _player.global_position + Vector3(0, 0, 0.80)
	await _frames(2)
	_click()
	await _frames(18)
	_expect(_effects._bursts.is_empty(), "A miss creates no contact effects")
	await _frames(18)
	_expect(_hits.is_empty() and _second.health.get_current_health() == 9, "Out-of-reach and rear targets are ignored")
	_first.position = _player.global_position + Vector3(0, 0, -0.8)
	_first.health.apply_damage(6)
	_expect(_effects._bursts.is_empty(), "Damage without physical contact does not create particles")
	_click()
	await _frames(17)
	_expect(_first.health.get_current_health() == 0 and _effects._bursts.size() == 1 and _effects._stains.size() == 1,
			"A lethal physical strike adds a single contact burst and a floor stain")
	await _frames(27)
	_hits.clear()
	_click()
	await _frames(36)
	_expect(_hits.is_empty() and _effects._bursts.is_empty() and _first.health.get_current_health() == 0,
			"A corpse receives no second damage or burst")


func _test_contexts() -> void:
	var pause_menu = current_scene.get_node("PauseMenu")
	_second.position = _player.global_position + Vector3(0, 0, -0.81)
	_click()
	_press_key(KEY_ESCAPE)
	pause_menu._page("Карта")
	_click()
	await _frames(22)
	_expect(paused and not _player.melee.is_attacking(), "Pause menu and map cancel the windup and consume combat input")
	_press_key(KEY_ESCAPE)
	await _frames(4)

	_click()
	var dialogue := Conversation.new()
	current_scene.add_child(dialogue)
	dialogue.start(_player, _second, current_scene.get_node("DistrictHUD"), pause_menu,
			"Собеседник", PackedStringArray(["Добрый день."]))
	_click()
	await _frames(21)
	_expect(paused and not _player.melee.is_attacking(), "Story dialogue cancels and blocks attacks")
	dialogue._finish()
	await _frames(34)
	_expect(_second.health.get_current_health() == 9, "No late hit on the live person after the pause and dialogue")
	_second.position.x += 4.0

	var driving = current_scene.get_node("DistrictDriving")
	var car = current_scene.get_node("VehicleTrial/BenzVictoria")
	_player.respawn_at(car.global_position + Vector3.RIGHT * 1.72)
	await _frames(12)
	_click()
	_press_key(KEY_E)
	await _frames(44)
	_click()
	await _frames(18)
	_expect(driving.current_vehicle() == car and not _player.melee.is_attacking(), "Mounting cancels the strike and blocks attacks at the wheel")
	_press_key(KEY_E)
	await _frames(44)
	_expect(driving.current_vehicle() == null and not _player.melee.is_attacking(), "Dismount restores the previous controls with an empty attack queue")

	var interiors = current_scene.get_node("DistrictInteriors")
	_player.respawn_at(interiors._portals[0].marker.global_position)
	await _frames(8)
	_click()
	_press_key(KEY_F)
	await _frames(12)
	_expect(interiors._inside and not _player.melee.is_attacking(), "Interacting with a real door cancels the current strike")
	_player.respawn_at(interiors._portals[1].marker.global_position)
	await _frames(8)
	_press_key(KEY_F)
	await _frames(8)
	_expect(not interiors._inside and _hits.is_empty(), "No interrupted attack does damage after a context change")


func _test_movement() -> void:
	_player.respawn_at(Vector3(0, 0.05, 12))
	_player.camera_yaw = 0.0
	_player._update_camera_pivot()
	await _frames(12)
	var mouse := InputEventMouseMotion.new()
	mouse.screen_relative = Vector2(32, -15)
	root.push_input(mouse)
	_expect(_player.camera_yaw < -0.05 and _player.camera_pitch > deg_to_rad(-17.0), "Mouse still controls the player camera")
	Input.action_press("move_forward")
	await _frames(36)
	var walk_speed := _player.get_real_velocity().slide(Vector3.UP).length()
	_click()
	await _frames(13)
	_expect(_player.melee.is_attacking() and _player.get_real_velocity().slide(Vector3.UP).length() > 1.0,
			"Walking and foot placement continue underneath the attack")
	Input.action_press("sprint")
	await _frames(44)
	var run_speed := _player.get_real_velocity().slide(Vector3.UP).length()
	Input.action_release("sprint")
	Input.action_release("move_forward")
	_expect(walk_speed > 1.0 and run_speed > 2.8, "Walking and sprinting retain their normal speeds")
	_click()
	Input.action_press("jump")
	await _frames(5)
	Input.action_release("jump")
	_expect(not _player.is_on_floor() and not _player.melee.is_attacking(), "Jump remains available and interrupts a strike")
	await _frames(90)
	_click()
	_expect(_player.melee.is_attacking(), "Player can attack again after landing")
	_player.die(&"test")
	_click()
	await _frames(20)
	_expect(_player.is_dead and not _player.melee.is_attacking() and _hits.is_empty(), "Death interrupts the player and prevents later attacks")


func _spawn_target(label: String, offset: Vector3) -> CharacterBody3D:
	var citizen := Citizen.instantiate() as CharacterBody3D
	citizen.name = label
	citizen.position = _player.global_position + offset
	current_scene.add_child(citizen)
	citizen.set_physics_process(false)
	return citizen


func _click() -> void:
	_mouse(true)
	_mouse(false)


func _mouse(pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.pressed = pressed
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = root.size * 0.5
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
