extends RefCounted

const ANKLE_HEIGHT := 0.108
const HEEL := Vector3(0.0, -0.105, 0.0575)
const TOE := Vector3(0.0, -0.105, -0.1695)
const STEP_TIME := 0.24

var settling: bool:
	get:
		return _step_index != -1 or _step_progress > 0.0

var contacts: Array[Dictionary] = [{}, {}]
var _plants: Array[Transform3D] = [Transform3D.IDENTITY, Transform3D.IDENTITY]
var _planted := [false, false]
var _swung := [false, false]
var _soles: Array[Transform3D] = [Transform3D.IDENTITY, Transform3D.IDENTITY]
var _release_offsets: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _last_position := Vector3.ZERO
var _initialized := false
var _ground_ray := PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.ZERO, 1)
var _step_index := -1
var _step_progress := 0.0
var _step_lift := 0.0
var _step_from := Transform3D.IDENTITY


func reset() -> void:
	contacts = [{}, {}]
	_planted.fill(false)
	_swung.fill(false)
	_initialized = false
	_release_offsets.fill(Vector3.ZERO)
	_step_index = -1
	_step_progress = 0.0


func sample(visual: Node3D, delta: float, normal: Vector3, offsets: Array[Vector3],
		yaws: Vector2, swing: Vector2, moving: bool) -> void:
	contacts[0] = {}
	contacts[1] = {}
	var world := visual.global_transform
	if _last_position.distance_squared_to(world.origin) > 1.0:
		reset()
	_last_position = world.origin
	var space := visual.get_world_3d().direct_space_state
	var orientation := world.basis.orthonormalized()
	var targets: Array[Transform3D] = []
	var grounded: Array[bool] = []
	var hits: Array[Dictionary] = []
	var up := (world.basis.inverse().transposed() * normal).normalized()
	for index in 2:
		var offset := offsets[index]
		if not moving:
			offset.z = 0.0
		offset.y = -(normal.x * offset.x + normal.z * offset.z) / maxf(normal.y, 0.55)
		var point := world * offset
		_ground_ray.from = point + Vector3.UP * 0.28
		_ground_ray.to = point - Vector3.UP * 0.30
		var hit := space.intersect_ray(_ground_ray)
		var valid: bool = not hit.is_empty() and hit.normal.y >= 0.67
		var forward := orientation * Vector3.FORWARD.rotated(Vector3.UP, yaws[index])
		if valid:
			point = hit.position
			up = hit.normal
		var right := forward.cross(up).normalized()
		targets.append(Transform3D(Basis(right, up, right.cross(up)), point))
		var static_floor: bool = valid and hit.collider is StaticBody3D and not hit.collider is AnimatableBody3D
		grounded.append(static_floor)
		hits.append(hit)

	if not _initialized:
		_soles.assign(targets)
		_initialized = true

	if moving:
		_step_index = -1
		_step_progress = 0.0
		for index in 2:
			var target := targets[index]
			var plant := _plants[index]
			var neutral := world * Vector3(offsets[index].x, 0.0, 0.0)
			var max_reach := 0.65 * world.basis.z.length()
			var reachable := neutral.slide(Vector3.UP).distance_squared_to(plant.origin.slide(Vector3.UP)) < max_reach * max_reach
			if swing[index] > 0.0:
				_swung[index] = true
			if _planted[index] and (swing[index] > 0.0 or not reachable):
				_release_offsets[index] = (plant.origin - target.origin).slide(Vector3.UP)
				_planted[index] = false
			if swing[index] <= 0.0 and not _planted[index] and grounded[index]:
				if _swung[index]:
					contacts[index] = hits[index]
				_swung[index] = false
				_plants[index] = target
				_planted[index] = true
				_release_offsets[index] = Vector3.ZERO
			if _planted[index]:
				_soles[index] = _plants[index]
			else:
				# A swinging boot clears changes in grade before the next contact.
				target.origin += _release_offsets[index] * (1.0 - smoothstep(0.0, 0.50, swing[index]))
				target.origin.y = move_toward(_soles[index].origin.y, target.origin.y, delta * 2.8)
				_soles[index] = target
	else:
		_planted.fill(false)
		_swung.fill(false)
		_settle(delta, targets, grounded)


func _settle(delta: float, targets: Array[Transform3D], grounded: Array[bool]) -> void:
	if _step_index == -1:
		var largest_error := 0.028
		for index in 2:
			if not grounded[index]:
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
			_step_lift = minf(0.085, 0.022 + largest_error * 0.35)
	if _step_index != -1:
		_step_progress = minf(_step_progress + delta / STEP_TIME, 1.0)
		_soles[_step_index] = _step_from.interpolate_with(targets[_step_index],
				smoothstep(0.0, 1.0, _step_progress))
		_soles[_step_index].origin.y += sin(PI * _step_progress) * _step_lift
		if _step_progress >= 1.0:
			_step_index = -1


func ankle_pose(index: int, visual: Node3D, lift: float, pitch: float, check_edges: bool) -> Transform3D:
	var contact := _soles[index]
	var orientation := visual.global_basis.orthonormalized()
	var basis := orientation.transposed() * contact.basis
	var tilt := Basis(Vector3.RIGHT, pitch)
	var pivot := HEEL if pitch >= 0.0 else TOE
	var offset := Vector3.UP * (ANKLE_HEIGHT + lift) + pivot - tilt * pivot
	var local_point := visual.to_local(contact.origin) + basis * offset
	var ankle := Transform3D(basis * tilt, local_point)
	if check_edges:
		ankle.origin.y += _edge_clearance(visual, ankle) / visual.global_basis.y.length()
	return ankle


func _edge_clearance(visual: Node3D, ankle: Transform3D) -> float:
	# The heel and toe can straddle a curb even when the ankle probe lands below it.
	var space := visual.get_world_3d().direct_space_state
	var clearance := 0.0
	for sole_end in [HEEL, TOE]:
		var point := visual.to_global(ankle * sole_end)
		_ground_ray.from = point + Vector3.UP * 0.20
		_ground_ray.to = point - Vector3.UP * 0.008
		var hit := space.intersect_ray(_ground_ray)
		if not hit.is_empty() and hit.normal.y >= 0.67:
			clearance = maxf(clearance, hit.position.y - point.y + 0.003)
	return clearance
