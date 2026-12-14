extends "res://scripts/tools/test_citizen_combat.gd"

## Requires a window for mouse capture. Run with --fixed-fps 60 --disable-render-loop.
const Definition = preload("res://scripts/items/weapon_definition.gd")

var player_blocks := 0
var npc_blocks := 0
var replies := 0


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Run test_duels.gd with a graphical display")
		quit(1)
		return
	for slot in [Definition.Slot.RAPIER, Definition.Slot.SWORD, Definition.Slot.EPEE, Definition.Slot.FISTS]:
		await _exchange(slot)
	await _wall()
	await _guard_direction()
	await _guard_fatigue()
	current_scene = null
	_arena.queue_free()
	await _frames(3)
	# Dummy audio runs on wall time even when the physics clock is fixed.
	var until := Time.get_ticks_msec() + 180
	while Time.get_ticks_msec() < until:
		await process_frame
	print("DUELS: %d failures" % _failures)
	quit(int(_failures > 0))


func _exchange(slot: int) -> void:
	await _setup_arena()
	current_scene = _arena
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var gap := 1.38 if slot else 0.80
	var opponent := _spawn(_arena, Vector3.FORWARD * gap)
	opponent.rotation.y = PI
	_press_key(KEY_0 + slot)
	_expect(_player.equipment.active_slot == slot, "Select combat style %d" % slot)
	if slot:
		var save := ConfigFile.new()
		_player.equipment.write_to(save)
		_player.equipment.select_slot(0)
		_player.equipment.restore_from(save)
		_expect(_player.equipment.active_slot == slot and _player.equipment.held_model().has_node("BladeTip"),
				"Restoring a blade restores both the slot and the equipped model")
	player_blocks = 0
	npc_blocks = 0
	replies = 0
	_player.melee.defended.connect(func(_point, steel):
		_expect(steel == (slot != 0), "Matching guard type")
		if not steel:
			var block := ImmersiveAudio.instance.library.get_event(&"boxing/block")
			_expect(ImmersiveAudio.instance._voices.any(func(voice): return voice.event == block),
					"Unarmed guard plays a slap")
		player_blocks += 1)
	await _frames(28)
	_click()
	await _frames(26)
	_expect(opponent.health.get_current_health() < 10 and opponent.combat != null, "A real attack provokes a rival")
	if not opponent.combat:
		return
	_expect(opponent.global_position.distance_to(_player.global_position) > gap, "The impact displaces the rival")
	var brain := opponent.combat
	_expect(brain.melee.fencing == (slot != 0), "Citizen chooses the matching style")
	brain.melee.defended.connect(func(_point, _steel): npc_blocks += 1)
	brain.melee.attack_started.connect(func(_clip): replies += 1)
	Input.action_press("aim_weapon")
	await _frames(140)
	Input.action_release("aim_weapon")
	_expect(player_blocks > 0, "Player can defend against slot %d" % slot)
	for i in 260:
		if i % 42 == 0:
			_click()
		await physics_frame
		if npc_blocks > 0 and replies > 0:
			break
	_expect(npc_blocks > 0 and replies > 0, "NPC can attack and defend in style %d" % slot)
	_player.leave_combat_context()
	await _frames(2)
	_expect(not brain.melee.fencing and not brain.melee.guarding and not brain.melee.is_attacking(),
			"No stale blade, guard or windup when leaving combat")


func _wall() -> void:
	await _setup_arena()
	current_scene = _arena
	var rival := _spawn(_arena, Vector3.FORWARD * 1.25)
	_box(_arena, Vector3(0, 1.1, -0.69), Vector3(1.6, 2.2, 0.05))
	for slot in range(4, 7):
		_press_key(KEY_0 + slot)
		await _frames(20)
		_click()
		await _frames(55)
		_expect(rival.health.get_current_health() == 10 and not rival.combat, "Wall intercepts style %d" % slot)


func _guard_direction() -> void:
	await _setup_arena()
	current_scene = _arena
	var rival := _spawn(_arena, Vector3.BACK * 0.81)
	_provoke(rival)
	Input.action_press("aim_weapon")
	await _frames(94)
	Input.action_release("aim_weapon")
	_expect(_player.health.get_current_health() < 10, "Facing away cannot block a strike")


func _guard_fatigue() -> void:
	await _setup_arena()
	current_scene = _arena
	var guard := _player.melee
	var rival := _spawn(_arena, Vector3.FORWARD * 0.85)
	var attack := preload("res://scripts/combat/melee_controller.gd").new()
	rival.add_child(attack)
	attack.facing = Vector3.BACK
	Input.action_press("aim_weapon")
	await _frames(30)
	for i in 3:
		guard.blocks(attack, Vector3.UP, Vector3.UP, Vector3.UP, 0.7)
	_expect(guard.exhausted and not guard.guarding, "Repeated pressure breaks a held guard")
	await _frames(100)
	_expect(guard.guarding and guard.guard_energy > 0.2, "Guard recovers after a break")
	Input.action_release("aim_weapon")
