extends SceneTree

## godot --headless --path . --script res://scripts/tools/test_horse_stride.gd
## Deterministic timing across update rates. The separate motion-screen test
## drives the actual riding controller, stables, reins and Jolt on city roads.

const Horse = preload("res://scripts/vehicles/horse_visual.gd")
const HEEL := Vector3(0, -0.087, 0.057)
const TOE := Vector3(0, -0.087, -0.096)
const SHOE_CENTER := Vector3(0, -0.04, -0.017)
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
		_run_gait(hz, 0.0, [], true)
		_paddock_turn(hz)
		_test_reused_leg_poses(hz)
	_expect(_gap < 0.0005 and _slip < 0.0005 and _samples > 1000, "Lost the planted sole")
	print("HORSE STRIDE samples=%d worst slide=%.4fmm gap error=%.4fmm failures=%d" % [
			_samples, _slip * 1000.0, _gap * 1000.0, _errors.size()])
	quit(int(not _errors.is_empty()))


func _run_gait(hz: int, cruise: float, sequence: Array, pivot := false) -> void:
	var model := Horse.new()
	root.add_child(model)
	var dt := 1.0 / hz
	var previous := [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
	var centers := previous.duplicate()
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
			var goal := 4.6 if time < 2.0 else 14.8
			if time >= 4.0:
				goal = -2.6 if time >= 7.0 and time < 8.0 else 0.0
			speed = move_toward(speed, goal, dt * (9.5 if goal == 0.0 else 6.4))
			if time > 1.0 and time < 6.0:
				model.rotate_y((1.7 if pivot else sin(time * 3.0) * 1.5) * dt)
		model.position -= model.basis.z * speed * dt
		model.animate_gait(dt, speed * dt, speed > 4.8 and cruise != 6.2, false, 0.0, cruise == 6.2)
		var mask := 0
		var count := 0
		for i in 4:
			var hoof := model._hooves[i]
			# Catch deep crossovers in gait transitions. The street test
			# additionally tests the actual triangles during normal riding.
			centers[i] = hoof.to_global(SHOE_CENTER)
			if mixed or time >= 2.0:
				for j in i:
					_expect(centers[i].distance_to(centers[j]) > 0.132, "Intersecting hoof paths")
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


func _paddock_turn(hz: int) -> void:
	# PalaceStables turns its fifth horse through a half circle without
	# translating the root. Test both directions from a square stance.
	var model := Horse.new()
	root.add_child(model)
	var dt := 1.0 / hz
	for turn in [PI, -PI]:
		var start := model.rotation.y
		var placements := 0
		var prior := 15
		for frame in range(3 * hz):
			model.rotation.y = start + turn * smoothstep(0.0, 2.3, frame * dt)
			model.animate_gait(dt, 0.0)
			var mask := 0
			for i in 4:
				if model._hoof_support[i]:
					mask |= 1 << i
				if i % 2 == 1:
					var left := model._hooves[i - 1].to_global(SHOE_CENTER)
					var right := model._hooves[i].to_global(SHOE_CENTER)
					_expect(left.distance_to(right) > 0.132, "Paddock turn crosses opposite shoes")
			if mask & ~prior:
				placements += 1
			prior = mask
		_expect(placements >= 8 and prior == 15, "Missing turn steps or final stance")
	model.free()


func _test_reused_leg_poses(hz: int) -> void:
	var model := Horse.new()
	root.add_child(model)
	var dt := 1.0 / hz
	for frame in range(hz * 4):
		var travel := 2.8 * dt if frame < hz or frame >= hz * 3 else 0.0
		model.position.z -= travel
		model.animate_gait(dt, travel)
		if frame == hz * 3 - 1:
			_expect(model._stride.settled and model._rest_pose_ready, "No reused stance at %d Hz" % hz)
		var rig := model._rig
		var before: Array[Transform3D] = []
		for bone in rig.get_bone_count():
			before.append(rig.get_bone_pose(bone))
		# Republish all four legs as the previous implementation did and
		# check the actual Skeleton3D, rather than only the leg drivers.
		rig.sync_pose(sin(model._phase * TAU) * 0.045 * model._gait,
				sin(model._idle * 2.0 - 0.7) * (0.12 + model._gait * 0.14), 15)
		for bone in before.size():
			_expect(before[bone] == rig.get_bone_pose(bone), "Stale horse rig pose at %d Hz" % hz)
	model.free()


func _expect(ok: bool, message: String) -> void:
	if not ok and not _errors.has(message):
		_errors[message] = true
		push_error(message)
