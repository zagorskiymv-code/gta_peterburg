extends RefCounted

const ANKLE_HEIGHT := 0.108
const HEEL := Vector3(0.0, -0.105, 0.0575)
const TOE := Vector3(0.0, -0.105, -0.1695)
const STEP_TIME := 0.24
const Step = preload("res://scripts/world/character_step.gd")
const NONE := {}
const ENDS := [HEEL, TOE]

# Published with the foot contacts; idle sleepers can read it without
# evaluating another script getter on every physics tick.
var settling := false

var unwinding_turn: bool:
	get:
		return _release_yaw.length_squared() > 0.25 * 0.25

# Reuse the two slots across poses. contacts are impulses; support is sustained.
var contacts: Array[Dictionary] = [NONE, NONE]
var support: Array[Vector3] = [Vector3.INF, Vector3.INF]
var targets: Array[Vector3] = [Vector3.INF, Vector3.INF]
var pressure := 0.0
var stride_factor := 1.0
var _goal: Array[Transform3D] = [Transform3D.IDENTITY, Transform3D.IDENTITY]
var _grounded: Array[bool] = [false, false]
var _hits: Array[Dictionary] = [NONE, NONE]
var _platform: Array[AnimatableBody3D] = [null, null]
var _relative: Array[Transform3D] = [Transform3D.IDENTITY, Transform3D.IDENTITY]
var _prediction := Vector2(INF, INF)
var _swing := Vector2.ZERO
var _compact_time := 0.0
var _turn_duration := STEP_TIME
var _plants: Array[Transform3D] = [Transform3D.IDENTITY, Transform3D.IDENTITY]
var _planted := [false, false]
var _swung := [false, false]
var _soles: Array[Transform3D] = [Transform3D.IDENTITY, Transform3D.IDENTITY]
var _release_offsets: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _release_yaw := Vector2.ZERO
var _last_position := Vector3.ZERO
var _initialized := false
var _ground_ray := PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.ZERO, 1)
var _step_index := -1
var _step_progress := 0.0
var _step_lift := 0.0
var _step_from := Transform3D.IDENTITY


func reset() -> void:
	if not _initialized:
		return
	contacts.fill(NONE)
	targets.fill(Vector3.INF)
	support.fill(Vector3.INF)
	_hits.fill(NONE)
	_platform.fill(null)
	_prediction = Vector2(INF, INF)
	pressure = 0.0
	stride_factor = 1.0
	_compact_time = 0.0
	_planted.fill(false)
	_swung.fill(false)
	_initialized = false
	_release_offsets.fill(Vector3.ZERO)
	_release_yaw = Vector2.ZERO
	_step_index = -1
	_step_progress = 0.0
	settling = false


func sample(visual: Node3D, delta: float, normal: Vector3, offsets: Array[Vector3],
		yaws: Vector2, swing: Vector2, moving: bool, forecasts: Array[Vector3] = []) -> void:
	contacts.fill(NONE)
	support.fill(Vector3.INF)
	_swing = swing if moving else Vector2.ZERO
	var world := visual.global_transform
	if _last_position.distance_squared_to(world.origin) > 1.0:
		reset()
	_last_position = world.origin
	var space := visual.get_world_3d().direct_space_state
	var orientation := world.basis.orthonormalized()
	var floor_up := (world.basis.inverse().transposed() * normal).normalized()
	var scale_z := world.basis.z.length()
	_compact_time = maxf(0.0, _compact_time - delta)
	for index in 2:
		# Keep a plant still in world space (deck space for moving bridges).
		# No new physics query just to rediscover a static contact every tick.
		if moving and _planted[index] and swing[index] <= 0.0:
			if is_instance_valid(_platform[index]):
				_plants[index] = _platform[index].global_transform * _relative[index]
			var anchor := _plants[index]
			var neutral := world * Vector3(offsets[index].x, 0.0, 0.0)
			var reach := 0.65 * scale_z
			if is_instance_valid(_hits[index].get("collider")) and (
					(neutral - anchor.origin).slide(Vector3.UP).length_squared() < reach * reach):
				_goal[index] = anchor
				continue
			_planted[index] = false
		var offset := offsets[index]
		offset.y = -(normal.x * offset.x + normal.z * offset.z) / maxf(normal.y, 0.55)
		var point := world * offset
		var hit := _probe(space, point)
		var up := floor_up
		if not hit.is_empty():
			point = hit.position
			up = hit.normal
		var forward := orientation * Vector3.FORWARD.rotated(Vector3.UP, yaws[index])
		var right := forward.cross(up).normalized()
		_goal[index] = Transform3D(Basis(right, up, right.cross(up)), point)
		_grounded[index] = not hit.is_empty() and hit.collider is StaticBody3D
		_hits[index] = hit
		if moving and swing[index] > 0.0 and not forecasts.is_empty():
			# One lookahead per swing, not a ray fan per crowd member per tick.
			if not is_finite(_prediction[index]):
				var future := _probe(space, world * forecasts[index])
				_prediction[index] = future.position.y if not future.is_empty() else point.y
				if future.is_empty() or absf(_prediction[index] - point.y) > 0.055:
					_compact_time = 0.42
			var rise := clampf(_prediction[index] - point.y, 0.0, Step.MAX_HEIGHT)
			var anticipation := smoothstep(0.06, 0.60, swing[index]) * (1.0 - smoothstep(0.77, 1.0, swing[index]))
			_goal[index].origin.y += anticipation * rise
		else:
			_prediction[index] = INF
			if moving and _grounded[index]:
				_fit_plant(space, index, scale_z)
	stride_factor = lerpf(stride_factor, 0.78 if _compact_time > 0.0 else 1.0, 1.0 - exp(-delta * 9.0))

	if not _initialized:
		_soles.assign(_goal)
		_initialized = true

	if moving:
		_step_index = -1
		_step_progress = 0.0
		for index in 2:
			var target := _goal[index]
			var plant := _plants[index]
			if swing[index] > 0.0:
				_swung[index] = true
			if _planted[index] and swing[index] > 0.0:
				_release_offsets[index] = (plant.origin - target.origin).slide(Vector3.UP)
				# At toe-off keep the planted heading as well as the position.
				# Snapping to a turning body swings the toe sideways while loaded.
				var back := plant.basis.z.slide(target.basis.y)
				_release_yaw[index] = target.basis.z.signed_angle_to(back, target.basis.y)
				_planted[index] = false
			if swing[index] <= 0.0 and not _planted[index] and _grounded[index]:
				if _swung[index]:
					contacts[index] = _hits[index]
				_swung[index] = false
				_platform[index] = _hits[index].collider as AnimatableBody3D
				if _platform[index]:
					_relative[index] = _platform[index].global_transform.affine_inverse() * target
				_plants[index] = target
				_planted[index] = true
				_release_offsets[index] = Vector3.ZERO
				_release_yaw[index] = 0.0
			if _planted[index]:
				_soles[index] = _plants[index]
			else:
				# A swinging boot clears changes in grade before the next contact.
				target.origin += _release_offsets[index] * (1.0 - smoothstep(0.0, 0.50, swing[index]))
				# Unwind only in flight, around the current grade normal.
				if _release_yaw[index] != 0.0 and swing[index] < 0.72:
					var weight := 1.0 - smoothstep(0.04, 0.72, swing[index])
					target.basis = target.basis.rotated(target.basis.y, _release_yaw[index] * weight)
				target.origin.y = move_toward(_soles[index].origin.y, target.origin.y, delta * 2.8)
				_soles[index] = target
	else:
		_planted.fill(false)
		_swung.fill(false)
		_release_yaw = Vector2.ZERO
		_settle(delta, _goal, _grounded)
	var load := 0.0
	if _step_index != -1:
		load = (1.0 if _step_index == 0 else -1.0) * sin(PI * _step_progress)
	pressure = lerpf(pressure, load, 1.0 - exp(-delta * 18.0))
	settling = _step_index != -1 or _step_progress > 0.0


func _probe(space: PhysicsDirectSpaceState3D, point: Vector3) -> Dictionary:
	_ground_ray.from = point + Vector3.UP * 0.28
	_ground_ray.to = point - Vector3.UP * 0.30
	var hit := space.intersect_ray(_ground_ray)
	return hit if not hit.is_empty() and hit.normal.y >= 0.67 else NONE


func _fit_plant(space: PhysicsDirectSpaceState3D, index: int, scale_z: float) -> void:
	# On setts or uneven grades the end probes define a better pitch than a
	# single facet normal. A tall discontinuity is a tread, not a steep ramp.
	var sole := _goal[index]
	var heel_point := sole.origin + sole.basis.z * HEEL.z * scale_z
	var toe_point := sole.origin + sole.basis.z * TOE.z * scale_z
	var heel := _probe(space, heel_point)
	var toe := _probe(space, toe_point)
	if heel.is_empty() or toe.is_empty():
		return
	var dh: float = heel.position.y - heel_point.y
	var dt: float = toe.position.y - toe_point.y
	if absf(dh - dt) < 0.0005:
		return
	if absf(dh - dt) <= 0.06:
		var back: Vector3 = (heel.position - toe.position).normalized()
		var up := back.cross(sole.basis.x).normalized()
		sole.basis = Basis(up.cross(back), up, back)
		sole.origin.y += maxf(0.0, lerpf(dh, dt, HEEL.z / (HEEL.z - TOE.z)))
	else:
		sole.origin.y += maxf(0.0, maxf(dh, dt))
		_compact_time = 0.42
	_goal[index] = sole


func _settle(delta: float, targets: Array[Transform3D], grounded: Array[bool]) -> void:
	if _step_index == -1:
		var largest_error := 0.028
		for index in 2:
			if not grounded[index] or _hits[index].get("collider") is AnimatableBody3D:
				_soles[index] = targets[index]
				continue
			var distance := _soles[index].origin.distance_to(targets[index].origin)
			var angle := _soles[index].basis.z.angle_to(targets[index].basis.z)
			var error := maxf(distance, angle * 0.36)
			if error > largest_error:
				_step_index = index
				largest_error = error
		_step_progress = 0.0
		if _step_index != -1:
			_step_from = _soles[_step_index]
			# A small return step, not another full walking swing.
			_step_lift = minf(0.032, 0.010 + largest_error * 0.10)
			_turn_duration = lerpf(STEP_TIME, 0.195, smoothstep(0.12, 0.44, largest_error))
	if _step_index != -1:
		_step_progress = minf(_step_progress + delta / _turn_duration, 1.0)
		_soles[_step_index] = _step_from.interpolate_with(targets[_step_index],
				smoothstep(0.0, 1.0, _step_progress))
		# Start and finish at zero vertical velocity.
		_soles[_step_index].origin.y += (1.0 - cos(TAU * _step_progress)) * 0.5 * _step_lift
		if _step_progress >= 1.0:
			_step_index = -1


func ankle_pose(index: int, visual: Node3D, lift: float, pitch: float,
		check_edges: bool, landing := false) -> Transform3D:
	var contact := _soles[index]
	var orientation := visual.global_basis.orthonormalized()
	var basis := orientation.transposed() * contact.basis
	var tilt := Basis(Vector3.RIGHT, pitch)
	var pivot := HEEL if pitch >= 0.0 else TOE
	var offset := Vector3.UP * (ANKLE_HEIGHT + lift) + pivot - tilt * pivot
	var local_point := visual.to_local(contact.origin) + basis * offset
	var ankle := Transform3D(basis * tilt, local_point)
	# While the gait fades into idle, a residual lift is still in flight.
	# Snapping it to the floor 15 mm early made the last step stamp.
	# Keep the terrain tolerance for real plants and post-jump landings;
	# only an idle boot finishing its swing needs the stricter cutoff.
	var tolerance := 0.015 if _planted[index] or landing else 0.0001
	var loaded := _swing[index] <= 0.0 and _step_index != index and lift < tolerance
	if check_edges or not contacts[index].is_empty():
		ankle.origin.y += _edge_clearance(visual, ankle, index, loaded) / visual.global_basis.y.length()
	elif loaded and _grounded[index]:
		support[index] = visual.to_global(ankle * pivot)
	targets[index] = visual.to_global(ankle.origin)
	if not support[index].is_finite():
		contacts[index] = NONE
	return ankle


func _edge_clearance(visual: Node3D, ankle: Transform3D, index: int, loaded: bool) -> float:
	# The heel and toe can straddle a curb even when the ankle probe lands below it.
	var space := visual.get_world_3d().direct_space_state
	var clearance := -INF
	var nearest := NONE
	for sole_end: Vector3 in ENDS:
		var point := visual.to_global(ankle * sole_end)
		_ground_ray.from = point + Vector3.UP * 0.20
		_ground_ray.to = point - Vector3.UP * 0.045
		var hit := space.intersect_ray(_ground_ray)
		if not hit.is_empty() and hit.normal.y >= 0.67:
			var needed: float = hit.position.y - point.y + 0.003
			if needed > clearance:
				clearance = needed
				nearest = hit
	if loaded and clearance > -0.015:
		support[index] = nearest.position
		if not contacts[index].is_empty():
			contacts[index] = nearest
		# Only a loaded boot can close a small residual vertical gap on the
		# downhill side of a tread. Never pull the swing foot towards the floor.
		return clearance
	return maxf(clearance, 0.0)
