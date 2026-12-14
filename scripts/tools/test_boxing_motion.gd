extends "res://scripts/tools/test_citizen_combat.gd"

## godot --headless --fixed-fps 60 --script res://scripts/tools/test_boxing_motion.gd
## Sample the actual rig on flat ground without an opponent interrupting the clips.
const Melee = preload("res://scripts/combat/melee_controller.gd")
const Foot = preload("res://scripts/player/human_foot_placement.gd")


func _run() -> void:
	for rate in [30, 60, 120]:
		await _setup_arena()
		_player.set_physics_process(false)
		_check_pose(rate)
		_check_rebound(1.0 / rate)
	print("BOXING MOTION: %d failures" % _failures)
	quit(int(_failures > 0))


func _tick(delta: float, guard := false) -> void:
	var visual := _player.character_visual
	_player.melee.advance(delta, guard, true)
	_player.melee.apply_animation(visual)
	visual.animate(delta, Vector3.ZERO, Vector3.FORWARD, true, Vector3.UP, 0.0, false, 1.0, true, true)


func _check_pose(rate: int) -> void:
	var visual := _player.character_visual
	var melee := _player.melee
	var dt := 1.0 / rate
	for frame in rate:
		_tick(dt, frame > rate * 0.65)
	var feet: Array = visual.ankles
	var span: Vector3 = feet[1].global_position - feet[0].global_position
	_expect(span.x > 0.30 and span.z > 0.32, "Guard has a staggered base")
	var toes: Array[Vector3] = []
	for i in 2:
		toes.append(feet[i].to_global(Foot.TOE))
		var guard: Vector3 = visual.melee_fist_position(i) - visual.head_hit_center()
		_expect(guard.length() < 0.23 and guard.z < -0.12, "Both hands cover the face")
	_check_body_cover(dt)
	for index in melee.combo.size():
		var attack := melee.combo[index]
		var label := "Clip %d at %d Hz" % [index, rate]
		melee._start_attack(index)
		var slip := 0.0
		var reach := 0.0
		var heel_rise := 0.0
		var free_hand_gap := 0.0
		var pivot := 0 if index == 2 else 1
		for frame in ceili(attack.duration() * rate):
			_tick(dt)
			for i in 2:
				slip = maxf(slip, toes[i].distance_to(feet[i].to_global(Foot.TOE)))
			var heel: Vector3 = feet[pivot].to_global(Foot.HEEL)
			heel_rise = maxf(heel_rise, heel.y - toes[pivot].y)
			var time := (frame + 1) * dt
			if time >= attack.hit_open and time <= attack.hit_close:
				reach = maxf(reach, -visual.melee_fist_position(attack.hand).z)
				var off_hand: Vector3 = visual.melee_fist_position(1 - attack.hand)
				free_hand_gap = maxf(free_hand_gap, off_hand.distance_to(visual.head_hit_center()))
		_expect(slip < 0.01, "%s keeps toes planted (drift %.3f m)" % [label, slip])
		_expect(heel_rise > 0.025, label + " lifts the pivot heel")
		_expect(reach > 0.65, label + " reaches the opponent during the hit window")
		_expect(free_hand_gap < 0.24, label + " keeps the free hand near the chin")
		_expect(visual.melee_fist_position(attack.hand).z > -0.42, label + " returns to guard")


func _check_body_cover(dt: float) -> void:
	var opponent := CharacterBody3D.new()
	_arena.add_child(opponent)
	opponent.position = Vector3.FORWARD * 0.85
	var incoming := Melee.new()
	opponent.add_child(incoming)
	incoming.combo = _player.melee.combo
	incoming.request_attack(Vector3.BACK, 1)
	var visual := _player.character_visual
	var high: float = visual.melee_fist_position(0).y
	for frame in ceili(incoming.combo[1].hit_open / dt):
		incoming.advance(dt)
		_tick(dt, true)
	_expect(visual.melee_fist_position(0).y < high - 0.38, "Forearm covers a low punch")
	incoming.cancel()
	for frame in ceili(0.25 / dt):
		_tick(dt, true)
	_expect(absf(visual.melee_fist_position(0).y - high) < 0.04, "High cover resumes")
	opponent.queue_free()


func _check_rebound(dt: float) -> void:
	var melee := _player.melee
	var jab := melee.combo[0]
	melee._start_attack(0)
	for frame in ceili(jab.hit_open / dt):
		_tick(dt)
	melee._bounce()
	for frame in ceili(0.14 / dt):
		_tick(dt)
	_expect(melee.is_attacking(), "Block preserves recovery time")
	_expect(_player.character_visual.melee_fist_position(0).z > -0.48, "Blocked jab retracts early")
