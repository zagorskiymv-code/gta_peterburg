extends SceneTree

## godot --headless --path . --script res://scripts/tools/test_horse_stride.gd
## Deterministic timing across update rates. The separate motion-screen test
## drives the actual riding controller, stables, reins and Jolt on city roads.

const Horse = preload("res://scripts/vehicles/horse_visual.gd")
const HEEL := Vector3(0, -0.087, 0.057)
const TOE := Vector3(0, -0.087, -0.096)
const LF := 1
const RF := 2
const LH := 4
const RH := 8

var _errors := {}
var _slip := 0.0
var _gap := 0.0
var _samples := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await physics_frame
	for hz in [30, 60, 120]:
		_run_gait(hz, 1.40, [LH, LF, RH, RF])
		_run_gait(hz, 4.60, [LH | RF, RH | LF])
		_run_gait(hz, 6.20, [LH | RF, RH | LF])
		_run_gait(hz, 7.30, [LH, RH | LF, RF])
		_run_gait(hz, 14.80, [LH, RH, LF, RF])
		_run_gait(hz, 0.0, [])
	_expect(_gap < 0.0005 and _slip < 0.0005 and _samples > 1000, "Lost the planted sole")
	print("HORSE STRIDE samples=%d worst slide=%.4fmm gap error=%.4fmm failures=%d" % [
			_samples, _slip * 1000.0, _gap * 1000.0, _errors.size()])
	quit(int(not _errors.is_empty()))


func _run_gait(hz: int, cruise: float, sequence: Array) -> void:
	var model := Horse.new()
	root.add_child(model)
	var dt := 1.0 / hz
	var previous := [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
	var on_heel := [false, false, false, false]
	var support := 0
	var beats := 0
	var start := 0
	var speed := cruise
	var min_support := 4
	var min_flex := INF
	var max_flex := -INF
	var mixed := sequence.is_empty()
	for frame in range(hz * (9 if mixed else 7)):
		var time := dt * frame
		if mixed:
			# A full stop while steering, then a backing step and square up.
			var goal := (4.6 if time < 2.0 else 14.8) if time < 4.0 else (-2.6 if time >= 7.0 and time < 8.0 else 0.0)
			speed = move_toward(speed, goal, dt * (9.5 if goal == 0.0 else 6.4))
			if time > 1.0 and time < 6.0:
				model.rotate_y(sin(time * 3.0) * 1.5 * dt)
		model.position -= model.basis.z * speed * dt
		model.animate_gait(dt, speed * dt, speed > 4.8 and cruise != 6.2, false, 0.0, cruise == 6.2)
		var mask := 0
		var count := 0
		for i in 4:
			var hoof := model._hooves[i]
			var heel := hoof.to_global(HEEL)
			var toe := hoof.to_global(TOE)
			var at_heel := heel.y <= toe.y + 0.00001
			var sole := heel if at_heel else toe
			_expect(sole.is_finite() and sole.y >= -0.0005, "Foot below flat floor")
			if model._hoof_support[i]:
				count += 1
				mask |= 1 << i
				_gap = maxf(_gap, absf(sole.y - 0.001))
				if support & (1 << i) and on_heel[i] == at_heel:
					_samples += 1
					_slip = maxf(_slip, sole.distance_to(previous[i]))
			previous[i] = sole
			on_heel[i] = at_heel
		if time >= 2.0 and not mixed:
			min_support = mini(min_support, count)
			var flex := model._fetlocks[0].rotation.x
			min_flex = minf(min_flex, flex)
			max_flex = maxf(max_flex, flex)
			var onset := mask & ~support
			if onset != 0:
				if beats == 0:
					start = sequence.find(onset)
				_expect(start >= 0 and onset == sequence[(start + beats) % sequence.size()],
						"Incorrect beat order at %s m/s, %d Hz" % [cruise, hz])
				beats += 1
		support = mask
	if mixed:
		_expect(support == 15, "Did not plant all four feet after stopping")
	else:
		_expect(beats >= 3 * sequence.size(), "Too few completed strides")
		_expect(max_flex - min_flex > 0.2, "Rigid pastern")
		_expect(min_support >= 2 if cruise < 2.0 else min_support == 0, "Bad support or suspension")
	model.free()


func _expect(ok: bool, message: String) -> void:
	if not ok and not _errors.has(message):
		_errors[message] = true
		push_error(message)
