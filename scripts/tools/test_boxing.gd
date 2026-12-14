extends "res://scripts/tools/test_citizen_combat.gd"

## Godot with a window, --fixed-fps 60 --disable-render-loop.
var contacts: Array[StringName] = []
var location := Vector3.INF


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Mouse capture needs a display")
		quit(1)
		return
	await _check_contact(-17, &"face", 1.43, 1.76)
	await _check_contact(-31, &"chest", 1.12, 1.43)
	await _check_contact(-46, &"abdomen", 0.82, 1.12)
	await _check_miss()
	current_scene = null
	_arena.queue_free()
	await _frames(5)
	var until := Time.get_ticks_msec() + 180
	while Time.get_ticks_msec() < until:
		await process_frame
	print("BOXING: %d failures" % _failures)
	quit(int(_failures > 0))


func _check_contact(pitch: float, zone: StringName, low: float, high: float) -> void:
	await _setup_arena()
	current_scene = _arena
	contacts.clear()
	var rival := _spawn(_arena, Vector3.FORWARD * 0.82)
	rival.rotation.y = PI
	_player.melee.punch_landed.connect(func(_target, region, point):
		contacts.append(region)
		location = point)
	_player.camera_pitch = deg_to_rad(pitch)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	await _frames(8)
	_click()
	for frame in 26:
		await physics_frame
		if not contacts.is_empty():
			break
	_expect(contacts.size() == 1 and contacts[0] == zone, "Actual hit region: " + zone)
	var impact := ImmersiveAudio.instance.library.get_event(StringName("boxing/" + zone))
	var at_contact := func(voice):
		return voice.event == impact and voice.player.global_position.is_equal_approx(location)
	_expect(ImmersiveAudio.instance._voices.any(at_contact), "Audio at contact: " + zone)
	_expect(location.y >= low and location.y <= high, "Height of " + zone)
	await _frames(5)
	_expect(rival.visual.punch_zone == zone and rival.visual.is_damage_reacting(), "Reaction: " + zone)
	_expect(rival.global_position.z < -0.82, "Contact pushes the rival back")
	if zone == &"abdomen":
		_expect(rival.visual.upper_body.rotation.x < -0.25, "Abdominal impact bends the torso")
		_expect(rival.combat != null and rival.combat.melee.guard_energy < 1, "Impact depletes guard")
	elif zone == &"face":
		_expect(rival.visual.head.rotation.x > 0.1, "Head recoils")
	else:
		_expect(rival.visual.upper_body.rotation.x > 0.1, "Shoulders recoil")
	var bag := rival.visual.find_child("WorkBag", true, false) as Node3D
	_expect(bag != null and not bag.visible, "Hands are free while fighting")
	_expect(rival.visual._hero_rig._curl[0] > 0.8 and rival.visual._hero_rig._curl[1] > 0.8, "Both hands close in guard")
	_expect(rival.visual._blood_marks.size() == 1, "One attached mark")
	await _frames(25)
	_expect(contacts.size() == 1 and rival.visual.punch_zone == &"", "Single contact and recovery")
	_player.leave_combat_context()
	await _frames(65)
	_expect(bag != null and bag.visible, "Accessory returns once the guard drops")
	rival.visual.clear_blood_marks()
	_expect(rival.visual._blood_marks.is_empty(), "Injuries clear with visual reset")


func _check_miss() -> void:
	await _setup_arena()
	current_scene = _arena
	var rival := _spawn(_arena, Vector3.FORWARD * 0.81)
	await _frames(5)
	var sensor := preload("res://scripts/combat/melee_hit_detector.gd").new()
	var start := Vector3(0.28, 1.52, -0.48)
	var end := start + Vector3.FORWARD * 0.36
	_expect(sensor.find_target(_player, Vector3.FORWARD, 1, start, end, rival) != null, "Sweep overlaps locomotion capsule")
	_expect(sensor.find_target(_player, Vector3.FORWARD, 1, start, end, rival, true) == null, "Sweep beside face misses")
