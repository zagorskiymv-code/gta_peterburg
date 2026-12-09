extends SceneTree

## godot --headless --path . --fixed-fps 60 --script res://scripts/tools/test_death_sequence.gd

const Player = preload("res://scripts/player/player_controller.gd")
const StoryHealth = preload("res://scripts/npc/story_health.gd")
const Manager = preload("res://scripts/systems/mission_manager.gd")
const Mission = preload("res://scripts/systems/mission_definition.gd")
const HitDetector = preload("res://scripts/combat/melee_hit_detector.gd")

var _failures := 0
var _player: Player
var _death_count := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	change_scene_to_file("res://scenes/world/petersburg_district.tscn")
	await scene_changed
	_player = current_scene.get_node("PlayerSpawn/Player")
	_player.died.connect(func(_reason: StringName) -> void: _death_count += 1)
	await _frames(12)
	await _test_hit_directions()
	await _test_death_camera()
	await _test_ceiling()
	await _test_story_policy()
	print("DEATH SEQUENCE: %d failures" % _failures)
	quit(int(_failures > 0))


func _test_hit_directions() -> void:
	var visual = _player.character_visual
	var origin := _player.global_position
	for impulse in [Vector3.BACK, Vector3.FORWARD, Vector3.RIGHT]:
		_player.health.apply_damage(1, &"unarmed", null, impulse)
		await _frames(5)
		if impulse.x > 0.0:
			_expect(visual.upper_body.rotation.z < -0.15, "Side impact produces a lateral lean")
		else:
			_expect(visual.upper_body.rotation.x * impulse.z > 0.19, "Front and rear impacts lean in opposite directions")
		_expect(absf(visual.elbows[0].rotation.x) > 0.22, "Hit reaction reaches the arms on the existing skeleton")
		await _frames(24)
	for i in 4:
		_player.health.apply_damage(1, &"unarmed", null, Vector3.RIGHT)
		await _frames(3)
		_expect(absf(visual.upper_body.rotation.z) < 0.43, "Repeated impacts replace the recoil rather than accumulating rotation")
	await _frames(27)
	_expect(absf(visual.upper_body.rotation.z) < 0.03 and _player.global_position.distance_to(origin) < 0.03,
			"Reaction settles with no displacement of the player capsule")
	_player.health.heal(10)


func _test_death_camera() -> void:
	var respawn = current_scene.get_node("DistrictRespawn")
	var screen: CanvasLayer = respawn.screen
	var caption := screen.get_node("Words") as Control
	var visual = _player.character_visual
	var normal_camera := root.get_camera_3d()
	var start := normal_camera.global_transform
	var orient := _player.global_basis
	var spot := _player.global_position
	_player.health.apply_damage(10, &"unarmed", null, Vector3.BACK)
	var view := root.get_camera_3d()
	_expect(_player.is_dead and _death_count == 1 and view != normal_camera
			and view.global_transform.is_equal_approx(start), "Death camera starts at the active gameplay camera")
	_expect(is_zero_approx(caption.modulate.a), "Title is initially invisible")
	_player.die(&"fall")
	Input.action_press("move_forward")
	Input.action_press("jump")
	await _frames(48)
	Input.action_release("jump")
	Input.action_release("move_forward")
	_expect(_death_count == 1 and not _player.health.apply_damage(1) and not _player.melee.is_attacking(),
			"Death is one-shot and blocks repeated damage, movement and attack")
	_expect(_player.global_position.distance_to(spot) < 0.02 and _player.global_basis.is_equal_approx(orient),
			"Collapse affects the rig and preserves the gameplay collision body")
	_expect(visual.body.basis.y.y < 0.32 and visual.body.position.y < 0.46 and is_zero_approx(caption.modulate.a),
			"Character falls visibly before the title appears")
	await _frames(26)
	_expect(caption.modulate.a > 0.0 and caption.modulate.a < 1.0, "Title fades in partway through the shot")
	await _frames(25)
	_expect(view.global_position.y > start.origin.y + 1.4 and view.global_basis.z.y > 0.62,
			"Death camera rises to a clear elevated angle")
	_expect(visual.body.basis.y.y < 0.12 and visual.head.global_position.y >= spot.y + 0.07,
			"Final pose is lying on the ground with head clearance")
	await _frames(115)
	_expect(not _player.is_dead and _player.health.get_current_health() == 10 and not screen.visible,
			"Actual respawn clears the screen and restores HP")
	_expect(root.get_camera_3d() == normal_camera and not is_instance_valid(view)
			and visual.body.basis.y.y > 0.98 and is_zero_approx(visual.body.position.z),
			"Gameplay camera and standing rig are restored without a visual offset")


func _test_ceiling() -> void:
	var ceiling := StaticBody3D.new()
	ceiling.position = _player.global_position + Vector3.UP * 3.55
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(12.0, 0.5, 12.0)
	collider.shape = shape
	ceiling.add_child(collider)
	current_scene.add_child(ceiling)
	await _frames(5)
	_player.die(&"test")
	var top := -INF
	for i in 95:
		await physics_frame
		top = maxf(top, root.get_camera_3d().global_position.y)
	_expect(top < ceiling.global_position.y - 0.25, "Death camera cast keeps the entire rise below a blocking ceiling")
	await _frames(87)
	var screen: CanvasLayer = current_scene.get_node("DistrictRespawn").screen
	_expect(not _player.is_dead and screen.visible, "Control returns during the last fade")
	_player.die(&"test")
	_expect(_player.is_dead and root.get_camera_3d().name == "DeathCamera",
			"A new death during the respawn fade replaces the old sequence")
	await _frames(214)
	_expect(not _player.is_dead and not screen.visible, "The replacement sequence revives only once")
	ceiling.queue_free()


func _test_story_policy() -> void:
	change_scene_to_file("res://scenes/world/new_game.tscn")
	await scene_changed
	var world := current_scene
	var manager := world.get_node("MissionManager") as Manager
	var save_path := OS.get_temp_dir().path_join("petersburg-death-story-%d.cfg" % OS.get_process_id())
	manager.save_path = save_path
	_player = world.get_node("PlayerSpawn/Player")
	await _frames(3)
	_press_key(KEY_SPACE)
	await _frames(5)
	manager._next_missions.clear()
	var baranov := world.get_node("StoryContacts/Baranov") as CharacterBody3D
	var baranov_health := baranov.get_node("Health") as StoryHealth
	var stablehand := world.get_node("HorseDelivery/Stablehand/Health") as StoryHealth
	var frolov := world.get_node("HorseDelivery/Frolov/Health") as StoryHealth
	var officer := world.get_node("ConstableChase/Constable") as CharacterBody3D
	var officer_health := officer.get_node("Health") as StoryHealth
	for health in [baranov_health, stablehand, frolov, officer_health]:
		_expect(health.get_current_health() == 10 and not health.apply_damage(1, &"unarmed", _player),
				"Each story actor has independent shared HP and is protected outside its phase")

	_player.respawn_at(baranov.to_global(Vector3(0, 0.03, -0.83)))
	await _frames(8)
	var facing := (baranov.global_position - _player.global_position).slide(Vector3.UP).normalized()
	var fist := _player.global_position + Vector3.UP * 1.15 + facing * 0.57
	var detector := HitDetector.new()
	_expect(detector.find_target(_player, facing, 1.0, fist, fist + facing * 0.05) == null,
			"Combat sweep skips a protected story contact")
	_start_step(manager, preload("res://resources/missions/the_right_man.tres"))
	_expect(detector.find_target(_player, facing, 1.0, fist, fist + facing * 0.05) == baranov_health,
			"Combat sweep can select the same actor during its vulnerable objective")
	_expect(baranov_health.apply_damage(1, &"unarmed", _player, baranov.global_basis.z), "Active story contact can receive damage")
	await _frames(5)
	_expect(baranov.get_node("CharacterVisual/Body/UpperBody").rotation.x > 0.12, "Story contact uses the shared recoil pose")
	_expect(baranov_health.apply_damage(9, &"unarmed", _player) and manager.status == Manager.Status.FAILED,
			"Lethal damage fails the existing mission")
	await _frames(12)
	_expect(baranov_health.is_dead() and world.get_node("StoryContacts/Baranov") == baranov and baranov.collision_layer == 0,
			"The fallen story actor stays at its original scene path")
	_press_key(KEY_F4)
	await _frames(4)
	_expect(manager.status == Manager.Status.ACTIVE and baranov_health.get_current_health() == 10 and baranov.collision_layer == 4,
			"Existing retry restores the same story actor, pose and collision")
	_player.respawn_at(baranov.to_global(Vector3(0, 0.03, -1.05)))
	await _frames(8)
	_press_key(KEY_E)
	await _frames(6)
	var dialogue = manager.get_node_or_null("MissionConversation")
	_expect(is_instance_valid(dialogue) and paused and not baranov_health.apply_damage(1, &"unarmed", _player),
			"Restored actor opens the same mission dialogue and is protected during it")
	if is_instance_valid(dialogue):
		dialogue._finish()
		await _frames(4)
		_expect(manager.status == Manager.Status.COMPLETE, "Conversation still advances and completes the mission")

	_start_step(manager, preload("res://resources/missions/a_horse_not_a_bicycle.tres"))
	_expect(stablehand.accepts_damage() and not frolov.accepts_damage(), "Only the active stablehand is vulnerable")
	_start_step(manager, preload("res://resources/missions/a_profitable_deal.tres"))
	_expect(frolov.accepts_damage() and not stablehand.accepts_damage(), "Vulnerability follows the active contact")
	_start_step(manager, preload("res://resources/missions/the_constable_never_sleeps.tres"))
	_expect(not officer_health.accepts_damage(), "Constable stays protected at the dialogue checkpoint")
	manager.step_index = 1
	manager._publish_objective()
	_expect(officer_health.apply_damage(10, &"unarmed", _player) and manager.status == Manager.Status.FAILED,
			"Constable death during pursuit resolves the active chase as failed")
	_expect(world.get_node("ConstableChase/Constable") == officer, "Constable remains in the scene for retry")
	_press_key(KEY_F4)
	_player.respawn_at(Vector3(0, 0.05, 12))
	await _frames(5)
	_expect(manager.status == Manager.Status.ACTIVE and officer_health.get_current_health() == 10
			and not officer_health.accepts_damage(), "Chase retry restores the protected dialogue officer")
	DirAccess.remove_absolute(save_path)


func _start_step(manager: Manager, mission: Mission) -> void:
	manager._mission = mission
	manager.status = Manager.Status.AVAILABLE
	manager.start()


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
