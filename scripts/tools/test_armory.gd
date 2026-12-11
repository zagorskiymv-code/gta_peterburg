extends SceneTree

## godot --path . --resolution 960x540 --fixed-fps 60 --script res://scripts/tools/test_armory.gd
## The test uses captured mouse input and needs a graphical window.

const Citizen = preload("res://scenes/npc/citizen_npc.tscn")
const Player = preload("res://scripts/player/player_controller.gd")
const ContactEffects = preload("res://scripts/combat/contact_effects.gd")
const G = preload("res://scripts/world/district_geometry.gd")

var _player: Player
var _world: Node3D
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("ARMORY: a graphical window is required to capture the mouse")
		quit(2)
		return
	change_scene_to_file("res://scenes/world/new_game.tscn")
	await scene_changed
	_world = current_scene
	_player = _world.get_node("PlayerSpawn/Player")
	var mission = _world.get_node("MissionManager")
	mission.save_path = OS.get_temp_dir().path_join("petersburg-armory-%d.cfg" % OS.get_process_id())
	var save := ConfigFile.new()
	save.set_value("inventory", "version", 1)
	save.set_value("inventory", "owned", PackedStringArray(["period_pistol"]))
	save.set_value("inventory", "active_slot", 1)
	save.set_value("wallet", "rubles", 37)
	_expect(save.save(mission.save_path) == OK, "Write isolated save fixture")
	_player.equipment.restore_from(save)
	_expect(_player.equipment.active_slot == 1 and _player.inventory.ammo_for(_player.inventory.catalog[0]) == Vector2i(7, 0), "Migrate a version-one loadout")
	var belt := _player.character_visual.get_node("HeroSkeleton/WeaponBelt") as BoneAttachment3D
	_expect(belt.visible and (belt.get_parent() as Skeleton3D).get_bone_name(belt.bone_idx) == &"Hips"
			and not belt.has_node("KnifeSheath"), "A loaded revolver creates a holster on the pelvis")
	_player.equipment.restore_from(ConfigFile.new())
	_expect(not belt.visible, "Without sidearms there is no visible weapon belt")

	await _frames(3)
	_key(KEY_SPACE)
	await _frames(14)
	var interiors = _world.get_node("DistrictInteriors")
	await _portal(interiors._portals[2])
	await _portal(interiors._portals[4])
	var armory = interiors._armory
	_expect(armory._active and _player.interior_location == "Подвал Зимнего дворца", "Open both real palace doors")
	for pickup in armory._pickups:
		_player.respawn_at(pickup.prop.global_position + Vector3(-0.74, -1.00, 0))
		await _frames(3)
		_key(KEY_E)
		_expect(not pickup.prop.visible, "Pick up %s via E" % pickup.title)
	var pistol := _player.inventory.catalog[0]
	var rifle := _player.inventory.catalog[1]
	_expect(_player.inventory.owned_ids().size() == 3, "All three weapons collected")
	_expect(_player.inventory.ammo_for(pistol) == Vector2i(7, 14), "Revolver ammunition collected")
	_expect(_player.inventory.ammo_for(rifle) == Vector2i(5, 10), "Rifle ammunition collected")
	_key(KEY_0)
	await _frames(18)
	var holster := belt.get_node("RevolverHolster") as Node3D
	var sheath := belt.get_node("KnifeSheath") as Node3D
	var stowed_revolver := _player.equipment._stowed[1] as Node3D
	var stowed_knife := _player.equipment._stowed[3] as Node3D
	_expect(belt.visible and holster.visible and sheath.visible and stowed_revolver.is_visible_in_tree()
			and stowed_knife.is_visible_in_tree() and stowed_revolver.get_parent() == holster.get_node("WeaponSocket")
			and stowed_knife.get_parent() == sheath.get_node("WeaponSocket")
			and stowed_knife.transform.is_equal_approx(Transform3D.IDENTITY),
			"Both stowed weapons sit inside their belt cases")
	_key(KEY_1)
	_expect(_player.equipment.active_slot == 1, "Slot key 1")
	_expect(holster.visible and not stowed_revolver.visible and stowed_knife.visible, "Drawing the pistol leaves an empty holster")
	_mouse(MOUSE_BUTTON_WHEEL_DOWN)
	_expect(_player.equipment.active_slot == 2, "Wheel advances to rifle")
	_key(KEY_3)
	_expect(_player.equipment.active_slot == 3, "Slot key 3")
	_expect(sheath.visible and not stowed_knife.visible and stowed_revolver.visible, "Drawing the knife leaves an empty sheath")

	var target = armory._targets[0]
	var origin: Vector3 = target.global_position
	await _test_camera(armory, origin)
	_player.respawn_at(origin + Vector3(0, 0.02, 4))
	_player.camera_pitch = 0.0
	_player.camera_yaw = asin(Player.AIM_SHOULDER_OFFSET / 4.0)
	_player._update_camera_pivot()
	_key(KEY_1)
	var camera := _player.spring_arm
	var length := camera.spring_length
	Input.action_press("aim_weapon")
	await _frames(19)
	_expect(is_equal_approx(_player.firearm.aim, 1.0) and camera.spring_length < length, "Aim moves the spring arm")
	_expect(_world.get_node("DistrictHUD")._reticle.visible, "Aiming exposes the appropriate reticle")

	var health = target.get_node("Health")
	_mouse(MOUSE_BUTTON_LEFT)
	await _frames(3)
	_expect(health.get_current_health() == 7 and target._result.visible, "Aimed revolver shot deals three and displays the hit")
	_expect(_player.inventory.ammo_for(pistol) == Vector2i(6, 14), "One shot spends one round")
	_expect(_world.get_node("WeaponEffects").get_child_count() > 0, "Shot and impact effects spawned")
	var hud := _world.get_node("DistrictHUD/Layout/Equipment")
	var ammo := hud.find_child("Ammunition", true, false) as Label
	_expect(ammo.text == "6 / 14", "HUD shows current rounds and reserve")
	Input.action_release("aim_weapon")
	_player.camera_yaw = 0.0
	_player._update_camera_pivot()
	await _frames(17)
	_expect(is_zero_approx(_player.firearm.aim) and is_equal_approx(camera.spring_length, length), "Aim release restores spring arm")
	await _frames(9)
	_key(KEY_R)
	_expect(_player.firearm.reload_remaining > 0.0 and ammo.text.begins_with("Перезарядка"), "R starts reload and updates HUD")
	_mouse(MOUSE_BUTTON_LEFT)
	await _frames(27)
	_expect(_player.inventory.ammo_for(pistol) == Vector2i(7, 13) and health.get_current_health() == 7, "Reload transfers reserves and blocks shots")
	_key(KEY_2)
	_mouse(MOUSE_BUTTON_LEFT)
	await _frames(3)
	_expect(health.get_current_health() == 2 and _player.inventory.ammo_for(rifle) == Vector2i(4, 10), "Rifle deals five and spends one round")
	var cover := G.group(armory, "CoverFixture")
	cover.global_position = origin + Vector3(0, 1, 1.95)
	G.collider(cover, "Blocker", Vector3.ZERO, Vector3(1.75, 2.0, 0.28))
	await _frames(66)
	_mouse(MOUSE_BUTTON_LEFT)
	await _frames(3)
	_expect(health.get_current_health() == 2 and _player.inventory.ammo_for(rifle).x == 3, "Wall absorbs the shot")
	cover.queue_free()
	await _frames(64)
	for round in 3:
		_player.inventory.spend_round(rifle)
	_mouse(MOUSE_BUTTON_LEFT)
	await _frames(4)
	_expect(health.get_current_health() == 2 and _player.inventory.ammo_for(rifle).x == 0, "Dry fire cannot damage targets")
	await _frames(16)
	_key(KEY_R)
	await _frames(99)
	_expect(_player.inventory.ammo_for(rifle) == Vector2i(5, 5), "Rifle reloads from its own reserve")

	_key(KEY_3)
	_expect(not ammo.visible, "Knife hides the ammunition HUD")
	target.reset()
	_player.respawn_at(origin + Vector3(-0.23, 0.02, 0.60))
	_player.camera_yaw = 0.0
	_player._update_camera_pivot()
	await _frames(18)
	Input.action_press("aim_weapon")
	await _frames(18)
	var knife_reticle: Label = _world.get_node("DistrictHUD")._reticle
	var knife_grip: Transform3D = _player.character_visual.weapon_grip_transform()
	_expect(knife_reticle.visible and knife_reticle.text == "×"
			and _player.equipment.held_model().global_position.distance_to(knife_grip.origin) < 0.027,
			"Knife aim shows its reticle and the handle remains centered in the fist")
	var clips: Array[int] = []
	_player.melee.attack_started.connect(func(index: int) -> void: clips.append(index))
	_mouse(MOUSE_BUTTON_LEFT)
	await _frames(17)
	_expect(health.get_current_health() == 8, "Knife sweep hits once through melee")
	_mouse(MOUSE_BUTTON_LEFT)
	await _frames(44)
	_expect(clips == [3, 4], "Buffered knife input plays the distinct second strike")
	Input.action_release("aim_weapon")
	await _frames(217)
	_expect(health.get_current_health() == 10 and not target._result.visible, "Target clears feedback and restores its health")
	_expect(_world.get_node("WeaponEffects").get_child_count() == 0, "Temporary effects expire")

	await _portal(interiors._portals[5])
	await _portal(interiors._portals[4])
	_expect(armory._active and armory._pickups.all(func(pickup: Variant) -> bool: return pickup.prop.visible),
			"Re-entering the cellar restocks all pickups")
	var saved := ConfigFile.new()
	_expect(saved.load(mission.save_path) == OK and saved.get_value("wallet", "rubles", 0) == 37, "Equipment saves preserve wallet")
	_player.equipment.restore_from(ConfigFile.new())
	_player.equipment.restore_from(saved)
	_expect(_player.inventory.owned_ids().size() == 3 and _player.equipment.active_slot == 3
			and _player.inventory.ammo_for(pistol) == Vector2i(7, 13)
			and _player.inventory.ammo_for(rifle) == Vector2i(5, 5), "Restore ownership, active slot, and both ammunition counts")
	await _test_living_hit(armory, origin)
	await _test_moving_fire(armory)
	await _test_rifle_sights(target)
	DirAccess.remove_absolute(mission.save_path)
	print("ARMORY: %d failures" % _failures)
	quit(int(_failures > 0))


func _test_camera(armory: Node3D, origin: Vector3) -> void:
	_player.respawn_at(origin + Vector3(1.0, 0.02, 4))
	_player.camera_pitch = 0.0
	_player.camera_yaw = 0.0
	_player._update_camera_pivot()
	_key(KEY_1)
	await _frames(20)
	var initial_heading: float = _player.character_visual.global_rotation.y
	var initial_position := _player.global_position
	var initial_fov := _player._camera.fov
	var initial_length := _player.spring_arm.spring_length
	_look(420.0)
	await _frames(12)
	_expect(absf(_player.camera_yaw) > 0.65 and is_equal_approx(_player.character_visual.global_rotation.y, initial_heading)
			and _player.global_position.distance_to(initial_position) < 0.025, "With a weapon selected, orbit input never turns or moves an idle hero")
	var forward := Vector3.FORWARD.rotated(Vector3.UP, _player.camera_yaw)
	Input.action_press("move_forward")
	await _frames(33)
	Input.action_release("move_forward")
	await _frames(12)
	_expect((_player.global_position - initial_position).dot(forward) > 0.25
			and (-_player.character_visual.global_basis.z).dot(forward) > 0.9, "Keyboard movement follows the camera heading")

	_look(-260)
	var aim_event := InputEventMouseButton.new()
	aim_event.button_index = MOUSE_BUTTON_RIGHT
	aim_event.pressed = true
	Input.parse_input_event(aim_event)
	await _frames(3)
	_expect(_player.firearm.aim > 0.0 and _player.firearm.aim < 0.5, "Right mouse starts a smooth aim transition")
	await _frames(20)
	_expect(absf(angle_difference(_player.character_visual.global_rotation.y, _player.camera_yaw)) < 0.05
			and _player._camera.fov < initial_fov and _player.spring_arm.spring_length < initial_length
			and _player.camera_pivot.position.x > 0.45, "Aiming tracks the camera and shifts and zooms over the shoulder")

	var cover := G.group(armory, "ShoulderCoverFixture")
	cover.global_position = _player.global_position + Vector3.RIGHT.rotated(Vector3.UP, _player.camera_yaw) * 0.64
	cover.rotation.y = _player.camera_yaw
	G.collider(cover, "Wall", Vector3.UP, Vector3(0.10, 2.0, 3.0))
	await _frames(4)
	_expect(_player._shoulder_clearance < 0.8, "An adjacent wall limits the shoulder camera travel")
	cover.queue_free()
	var aim_heading: float = _player.character_visual.global_rotation.y
	var release := aim_event.duplicate() as InputEventMouseButton
	release.pressed = false
	Input.parse_input_event(release)
	await _frames(2)
	_look(310.0)
	await _frames(20)
	_expect(is_equal_approx(_player._camera.fov, initial_fov) and is_equal_approx(_player.spring_arm.spring_length, initial_length)
			and is_equal_approx(_player.character_visual.global_rotation.y, aim_heading), "Release returns to free orbit without turning the hero")


func _look(horizontal: float) -> void:
	var event := InputEventMouseMotion.new()
	event.screen_relative = Vector2(horizontal, 0.0)
	root.push_input(event, true)


func _test_living_hit(armory: Node3D, origin: Vector3) -> void:
	var citizen := Citizen.instantiate() as CharacterBody3D
	citizen.position = armory.to_local(origin) + Vector3(1.65, 0, 3.2)
	citizen.retaliates = false
	armory.add_child(citizen)
	var effects = _world.get_node("ContactEffects")
	effects.set_quality(ContactEffects.Quality.FULL)
	_player.respawn_at(citizen.global_position + Vector3(0, 0.02, 2.5))
	_player.camera_pitch = 0.0
	_player.camera_yaw = 0.0
	_player._update_camera_pivot()
	_key(KEY_1)
	await _frames(15)
	var rest_pitch: float = citizen.visual.upper_body.rotation.x
	_mouse(MOUSE_BUTTON_LEFT)
	await _frames(4)
	_expect(citizen.health.get_current_health() == 7 and effects._bursts.size() == 1,
			"A firearm hit on a citizen uses Health and creates one blood burst")
	_expect(citizen.visual.is_damage_reacting() and absf(citizen.visual.upper_body.rotation.x - rest_pitch) > 0.24,
			"A non-retaliating citizen visibly flinches when shot")
	await _frames(30)
	_expect(not citizen.visual.is_damage_reacting() and absf(citizen.visual.upper_body.rotation.x - rest_pitch) < 0.10,
			"The hit reaction settles back to the ordinary pose")
	_expect(effects._bursts.is_empty() and citizen.visual._blood_marks.size() == 1
			and citizen.visual._blood_marks[0].get_parent() == citizen.visual.upper_body,
			"A blood mark remains attached to the coat after particles expire")

	_key(KEY_3)
	_player.respawn_at(citizen.global_position + Vector3(-0.15, 0.02, 0.59))
	_player.camera_pitch = 0.0
	_player._update_camera_pivot()
	await _frames(18)
	_mouse(MOUSE_BUTTON_LEFT)
	await _frames(18)
	_expect(citizen.health.get_current_health() == 5 and citizen.visual._blood_marks.size() == 2
			and effects._bursts.size() == 1 and effects._bursts[0].amount >= 40,
			"A knife cut produces a large spray and its own blood mark")
	await _frames(40)
	_key(KEY_1)
	_player.respawn_at(citizen.global_position + Vector3(0, 0.02, 2.5))
	var head: Vector3 = citizen.visual.head_hit_center()
	_player.camera_pitch = atan2(head.y - _player.camera_pivot.global_position.y, 2.5)
	_player._update_camera_pivot()
	await _frames(3)
	_mouse(MOUSE_BUTTON_LEFT)
	await _frames(4)
	_expect(citizen.health.is_dead() and not citizen.visual._hidden_head_parts.is_empty(),
			"A shot through the head makes it disappear and immediately kills the citizen")
	_expect(effects._bursts.size() == 1 and effects._bursts[0].amount >= 90,
			"A headshot generates the largest blood burst")
	citizen.queue_free()


func _test_moving_fire(armory: Node3D) -> void:
	var pistol := _player.inventory.catalog[0]
	var rifle := _player.inventory.catalog[1]
	_player.respawn_at(armory.to_global(Vector3(17.6, 0.01, -0.3)))
	_player.camera_yaw = PI
	_player.camera_pitch = 0.0
	_player._update_camera_pivot()
	_key(KEY_1)
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await _frames(65)
	var speed := _player.velocity.slide(Vector3.UP).length()
	var rounds := _player.inventory.ammo_for(pistol).x
	_mouse(MOUSE_BUTTON_LEFT)
	await _frames(3)
	_expect(speed > 2.6 and _player.inventory.ammo_for(pistol).x == rounds - 1, "The revolver fires during a sprint")
	await _frames(23)
	_key(KEY_R)
	_expect(_player.firearm.reload_remaining > 0.0 and _player.velocity.slide(Vector3.UP).length() > 2.6,
			"Reload starts during a sprint")
	await _frames(85)
	_expect(_player.inventory.ammo_for(pistol).x == pistol.ammo_capacity, "Reload finishes without releasing sprint")
	_key(KEY_2)
	_expect(_player.equipment.active_slot == 2, "Keyboard switches weapons during a sprint")
	Input.action_release("sprint")
	await _frames(24)
	var rifle_rounds := _player.inventory.ammo_for(rifle).x
	_mouse(MOUSE_BUTTON_LEFT)
	await _frames(3)
	_expect(_player.velocity.slide(Vector3.UP).length() > 0.7 and _player.inventory.ammo_for(rifle).x == rifle_rounds - 1,
			"The rifle fires while walking")
	Input.action_release("move_forward")


func _test_rifle_sights(target: Node3D) -> void:
	await _frames(65)
	_player.respawn_at(target.global_position + Vector3(-0.15, 0.02, 4))
	_player.camera_yaw = 0.0
	_player.camera_pitch = 0.0
	_player._update_camera_pivot()
	_key(KEY_2)
	await _frames(18)
	var camera := _player.get_game_camera()
	var orbit_fov := camera.fov
	var rifle_model := _player.equipment.held_model()
	var eye := rifle_model.get_node("SightEye") as Marker3D
	var notch := rifle_model.get_node("SightNotch") as Marker3D
	var post := rifle_model.get_node("SightPost") as Marker3D
	var low: float = _player.character_visual.weapon_grip_transform().origin.y
	var health: Node = target.get_node("Health")
	Input.action_press("aim_weapon")
	await _frames(5)
	_expect(camera.position.length() > 0.0 and camera.global_position.distance_to(eye.global_position) > 0.5,
			"Rifle sight transition travels through intermediate poses")
	await _frames(18)
	var midpoint := root.get_visible_rect().size * 0.5
	_expect(_player.uses_rifle_sights() and camera.global_position.distance_to(eye.global_position) < 0.045
			and orbit_fov - camera.fov > 0.0 and orbit_fov - camera.fov < 8.0,
			"The walking camera reaches the rifle eye point with a slight zoom")
	_expect(camera.unproject_position(notch.global_position).distance_to(midpoint) < 8.0
			and camera.unproject_position(post.global_position).distance_to(midpoint) < 8.0
			and not _world.get_node("DistrictHUD")._reticle.visible,
			"The actual iron sights align with the view ray and replace the HUD dot")
	_expect(_player.character_visual.weapon_grip_transform().origin.y > low + 0.12,
			"The hero raises the rifle to the eye")
	Input.action_press("move_forward")
	await _frames(12)
	_expect(_player.velocity.slide(Vector3.UP).length() > 0.2
			and camera.unproject_position(post.global_position).distance_to(midpoint) < 8.0,
			"Walking keeps the first-person sight aligned")
	Input.action_release("move_forward")
	var rifle := _player.inventory.catalog[1]
	var rounds := _player.inventory.ammo_for(rifle).x
	var bolt := rifle_model.get_node("Bolt") as Node3D
	var closed := bolt.position
	_mouse(MOUSE_BUTTON_LEFT)
	await _frames(3)
	_expect(_player.firearm.recoil > 0.6
			and _world.get_node("WeaponEffects").get_node_or_null("RifleDischarge") != null
			and _player.inventory.ammo_for(rifle).x == rounds - 1,
			"Firing through the sights spends one round and creates recoil and flash")
	_expect(health.get_current_health() == 5, "The shot through the sights hits the visible target")
	await _frames(27)
	_expect(bolt.position.z > closed.z + 0.05 and _player.uses_rifle_sights(),
			"The bolt cycles while the camera remains at the eye")
	_mouse(MOUSE_BUTTON_LEFT)
	await _frames(3)
	_expect(_player.inventory.ammo_for(rifle).x == rounds - 1, "The rifle cannot fire while cycling")
	await _frames(37)
	_expect(bolt.position.distance_to(closed) < 0.001, "The bolt returns to battery")
	_key(KEY_R)
	await _frames(48)
	_expect(_player.uses_rifle_sights() and rifle_model.get_node("ReloadClip").visible,
			"Reload animates the clip while right mouse retains the eye view")
	await _frames(52)
	_expect(_player.inventory.ammo_for(rifle).x == rifle.ammo_capacity, "Reload finishes in sight view")
	Input.action_release("aim_weapon")
	await _frames(10)
	_expect(camera.position.is_zero_approx() and is_equal_approx(camera.fov, orbit_fov)
			and _player.character_visual.weapon_grip_transform().origin.y < low + 0.075,
			"Releasing right mouse quickly restores third person and lowers the rifle")
	Input.action_press("aim_weapon")
	await _frames(17)
	_key(KEY_1)
	_expect(not _player.uses_rifle_sights() and camera.position.is_zero_approx(),
			"Switching equipment leaves the rifle view immediately")
	Input.action_release("aim_weapon")


func _portal(portal: Variant) -> void:
	_player.respawn_at(portal.marker.global_position + Vector3.UP * 0.04)
	await _frames(8)
	_key(KEY_F)
	await _frames(5)


func _key(key: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	event.pressed = true
	root.push_input(event, true)


func _mouse(button: MouseButton) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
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
		_failures += 1
		push_error(message)
