extends SceneTree

## godot --headless --path . --fixed-fps 60 --script res://scripts/tools/test_equipment.gd
## With a graphical display, also exercises real captured primary input.

const Player = preload("res://scripts/player/player_controller.gd")
const Weapon = preload("res://scripts/items/weapon_definition.gd")
const Mission = preload("res://scripts/systems/mission_manager.gd")
const Conversation = preload("res://scripts/world/mission_conversation.gd")

var _failures := 0
var _player: Player
var _world: Node3D
var _save_path: String


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	change_scene_to_file("res://scenes/world/new_game.tscn")
	await scene_changed
	_world = current_scene
	_player = _world.get_node("PlayerSpawn/Player")
	var mission := _world.get_node("MissionManager") as Mission
	_expect(_player.equipment.is_unarmed() and _player.inventory.owned_ids().is_empty(), "A new game starts without owned weapons")
	_save_path = OS.get_temp_dir().path_join("petersburg-equipment-%d.cfg" % OS.get_process_id())
	mission.save_path = _save_path
	var legacy := ConfigFile.new()
	legacy.set_value("wallet", "rubles", 37)
	legacy.set_value("retained", "checkpoint", "legacy")
	_expect(legacy.save(_save_path) == OK, "Write isolated legacy save")
	_player.equipment.restore_from(legacy)
	_expect(_player.equipment.is_unarmed() and _player.inventory.owned_ids().is_empty(), "A legacy save or new game starts with fists")

	await _frames(3)
	_player.inventory.grant(&"period_pistol")
	_press_key(KEY_1)
	_expect(not _player.equipment.select_slot(1) and _player.equipment.is_unarmed(), "The real intro blocks equipment selection")
	_press_key(KEY_SPACE)
	await _frames(12)
	await _test_slots()
	await _test_contexts()
	_test_save(mission)
	DirAccess.remove_absolute(_save_path)
	print("EQUIPMENT: %d failures" % _failures)
	quit(int(_failures > 0))


func _test_slots() -> void:
	_press_key(KEY_2)
	_expect(_player.equipment.is_unarmed(), "Empty rifle slot does nothing")
	_press_key(KEY_1)
	_expect(_player.equipment.active_slot == 1, "Keyboard selects the owned pistol")
	_press_key(KEY_2)
	_expect(_player.equipment.active_slot == 1, "Empty slot leaves the current selection intact")

	var knife := _player.inventory.catalog[2].duplicate() as Weapon
	var mock_scene := PackedScene.new()
	var marker := Marker3D.new()
	marker.name = "GripFixture"
	_expect(mock_scene.pack(marker) == OK, "Prepare a non-visual hand attachment fixture")
	marker.free()
	knife.model = mock_scene
	knife.grip = Transform3D(Basis(Vector3.UP, 0.30), Vector3(0.01, -0.02, -0.04))
	_player.inventory.catalog[2] = knife
	_expect(_player.inventory.grant(knife.id) and not _player.inventory.grant(knife.id), "Inventory grants a known ID once")
	_mouse(MOUSE_BUTTON_WHEEL_DOWN)
	_expect(_player.equipment.active_slot == 3, "Wheel skips the unowned rifle")
	var socket := _player.character_visual.right_hand_equipment_socket() as BoneAttachment3D
	var skeleton := socket.get_parent() as Skeleton3D
	var model := socket.get_node_or_null("GripFixture") as Node3D
	_expect(socket.bone_idx == skeleton.find_bone("RightHand") and model != null and model.transform == knife.grip,
			"Selected model attaches to the skinned right hand with its authored grip")
	var hud := _world.get_node("DistrictHUD/Layout/Equipment")
	_expect(hud.find_child("WeaponName", true, false).text == "Нож"
			and hud.find_child("WeaponSlot", true, false).text == "3"
			and hud.find_child("WeaponIcon", true, false).texture == knife.icon, "Existing HUD immediately displays the active icon, name and slot")

	var baseline := model.global_position
	Input.action_press("move_forward")
	await _frames(22)
	Input.action_release("move_forward")
	_expect(model.global_position.distance_to(baseline) > 0.10, "Grip follows the animated wrist while walking")
	_mouse(MOUSE_BUTTON_WHEEL_DOWN)
	_expect(_player.equipment.is_unarmed() and socket.get_child_count() == 0
			and hud.find_child("WeaponName", true, false).text == "Кулаки", "Fists stay in the wheel cycle and remove the old model")
	_mouse(MOUSE_BUTTON_WHEEL_UP)
	_expect(_player.equipment.active_slot == 3, "Reverse wheel wraps from fists to the last owned slot")
	_player.inventory.grant(&"period_rifle")
	_press_key(KEY_2)
	_expect(_player.equipment.active_slot == 2, "Key 2 equips an owned rifle")

	var requested: Array[Weapon] = []
	_player.equipment.weapon_attack_requested.connect(func(definition: Weapon, _direction: Vector3) -> void: requested.append(definition))
	if DisplayServer.get_name() != "headless":
		_mouse(MOUSE_BUTTON_LEFT)
		await _frames(4)
		_expect(requested.size() == 1 and not _player.melee.is_attacking(), "Weapon primary input never starts the fist combination")
	else:
		_expect(_player.equipment.request_weapon_attack(Vector3.FORWARD) and requested.size() == 1,
				"Weapon primary input is available only through the equipment interface")
	_press_key(KEY_0)
	if DisplayServer.get_name() != "headless":
		_mouse(MOUSE_BUTTON_LEFT)
		_expect(_player.melee.is_attacking(), "Fists still use the existing melee controller")
		_press_key(KEY_3)
		_expect(not _player.melee.is_attacking() and _player.equipment.active_slot == 3, "A switch cancels in-progress fists")
		_press_key(KEY_0)
		_mouse(MOUSE_BUTTON_LEFT)
		_expect(not _player.melee.is_attacking(), "Cycling equipment cannot bypass melee recovery")
		_press_key(KEY_3)
	else:
		_expect(not _player.equipment.request_weapon_attack(Vector3.FORWARD), "Fists leave primary input to the melee controller")
		_press_key(KEY_3)


func _test_contexts() -> void:
	var pause_menu = _world.get_node("PauseMenu")
	_press_key(KEY_ESCAPE)
	pause_menu._page("Карта")
	await _frames(4)
	var map = pause_menu._map
	var zoom: float = map._plan.scale.x
	if DisplayServer.get_name() == "headless":
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_WHEEL_UP
		event.position = map.size * 0.5
		event.pressed = true
		map._gui_input(event)
	else:
		var point: Vector2 = map.get_global_rect().get_center()
		var motion := InputEventMouseMotion.new()
		motion.position = point
		root.push_input(motion, true)
		_mouse(MOUSE_BUTTON_WHEEL_UP, point)
	_press_key(KEY_1)
	_expect(paused and map._plan.scale.x > zoom and _player.equipment.active_slot == 3,
			"The map still zooms and paused input does not switch equipment")
	_press_key(KEY_ESCAPE)
	await _frames(4)

	var socket := _player.character_visual.right_hand_equipment_socket() as BoneAttachment3D
	var dialogue := Conversation.new()
	_world.add_child(dialogue)
	dialogue.start(_player, _world.get_node("StoryContacts/Baranov"), _world.get_node("DistrictHUD"),
			pause_menu, "Баранов", PackedStringArray(["Добрый день."]))
	_press_key(KEY_1)
	_expect(not socket.get_child(0).visible and _player.equipment.active_slot == 3, "Dialogue hides the model and blocks switching")
	dialogue._finish()
	await _frames(4)

	var driving = _world.get_node("DistrictDriving")
	var car = _world.get_node("VehicleTrial/BenzVictoria")
	_player.respawn_at(car.global_position + Vector3.RIGHT * 1.72)
	await _frames(12)
	_press_key(KEY_E)
	await _frames(44)
	_mouse(MOUSE_BUTTON_WHEEL_DOWN)
	_expect(driving.current_vehicle() == car and not socket.get_child(0).visible and _player.equipment.active_slot == 3,
			"Transport hides the grip model and ignores selection")
	_press_key(KEY_E)
	await _frames(44)
	_expect(driving.current_vehicle() == null and socket.get_child(0).visible, "Dismount restores the active model")
	_player.die(&"test")
	_press_key(KEY_1)
	_expect(not socket.get_child(0).visible and _player.equipment.active_slot == 3, "Death preserves ownership and blocks equipment input")
	await _frames(210)
	_expect(not _player.is_dead and _player.equipment.active_slot == 3 and socket.get_child(0).visible, "Respawn resumes the saved selection")


func _test_save(mission: Mission) -> void:
	var data := ConfigFile.new()
	_expect(data.load(_save_path) == OK, "Read inventory written through MissionManager")
	_expect(data.get_value("inventory", "version", 0) == 2 and data.get_value("inventory", "active_slot", 0) == 3
			and data.get_value("inventory", "owned", PackedStringArray()).size() == 3, "Save contains owned IDs and the active slot")
	_expect(data.get_value("wallet", "rubles", 0) == 37 and data.get_value("retained", "checkpoint", "") == "legacy"
			and data.has_section("campaign"), "Inventory save preserves rubles, campaign and unrelated data")
	var future := ConfigFile.new()
	future.set_value("inventory", "version", 99)
	_player.equipment.restore_from(future)
	_expect(_player.equipment.is_unarmed() and not _player.equipment.write_to(future),
			"An unrecognized newer schema stays untouched and falls back to fists")
	mission.resume_story()
	_expect(_player.equipment.active_slot == 3 and _player.inventory.owned_ids().size() == 3, "Campaign continuation restores ownership and selection")


func _press_key(key: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	event.pressed = true
	root.push_input(event, true)


func _mouse(button: MouseButton, at: Vector2 = Vector2(30, 30)) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.position = at
	event.pressed = true
	root.push_input(event, true)
	if button == MOUSE_BUTTON_LEFT:
		var release := event.duplicate() as InputEventMouseButton
		release.pressed = false
		root.push_input(release, true)


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _expect(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		_failures += 1
