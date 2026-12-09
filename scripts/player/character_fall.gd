extends RefCounted

const Visual = preload("res://scripts/player/historical_character_visual.gd")
const DURATION := 1.08

var _visual: Visual
var _driver_nodes: Array[Node3D] = []
var _start_angles: Array[Vector3] = []
var _start_hips: Transform3D
var _direction := Vector3.BACK
var _floor_y := -INF
var _room := 1.0


func _init(actor: CharacterBody3D, visual: Visual, impact: Vector3, use_floor: bool) -> void:
	_visual = visual
	_start_hips = visual.body.transform
	_driver_nodes.assign([visual.upper_body, visual.head, visual.arms[0], visual.arms[1],
		visual.elbows[0], visual.elbows[1], visual.legs[0], visual.legs[1],
		visual.knees[0], visual.knees[1], visual.ankles[0], visual.ankles[1]])
	for driver in _driver_nodes:
		_start_angles.append(driver.rotation)

	var direction := impact.slide(Vector3.UP).normalized()
	if direction.is_zero_approx():
		direction = visual.global_basis.z.slide(Vector3.UP).normalized()
	if use_floor:
		direction = _find_clear_fall(actor, direction)
	_direction = (visual.global_basis.inverse() * direction).slide(Vector3.UP).normalized()


func sample(progress: float) -> void:
	var p := clampf(progress, 0.0, 1.0)
	var drop := smoothstep(0.09, 0.76, p)
	var tip := smoothstep(0.08, 0.81, p)
	var tuck := sin(PI * smoothstep(0.02, 0.88, p))
	var settle := sin(smoothstep(0.72, 1.0, p) * TAU) * (1.0 - p)
	var body := _visual.body
	var angle := lerpf(0.88, 1.54, _room) * tip + settle * 0.09
	var fall_basis := Basis(Vector3.UP.cross(_direction).normalized(), angle)
	body.basis = _start_hips.basis.slerp(fall_basis, smoothstep(0.0, 0.29, p))
	var height := 0.185 if is_finite(_floor_y) else -0.22
	body.position = _start_hips.origin.lerp(Vector3.UP * height + _direction * (0.32 * _room), drop)
	body.position.y += settle * 0.025

	var blend := smoothstep(0.0, 0.25, p)
	_driver_nodes[0].rotation = _start_angles[0].lerp(Vector3(-0.15 * tuck, _direction.x * 0.14 * tip, _direction.x * 0.09 * tuck), blend)
	_driver_nodes[1].rotation = _start_angles[1].lerp(Vector3(-0.27 * tuck, -_direction.x * 0.24 * tip, 0.08 * tip), blend)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		_driver_nodes[2 + i].rotation = _start_angles[2 + i].lerp(
				Vector3(0.12 + tuck * (0.62 - side * 0.13), side * 0.15 * tuck, side * (0.31 + tuck * 0.12)), blend)
		_driver_nodes[4 + i].rotation = _start_angles[4 + i].lerp(Vector3(0.20 + tuck * 0.80, 0, 0), blend)
		_driver_nodes[6 + i].rotation = _start_angles[6 + i].lerp(
				Vector3(0.11 + tuck * (0.66 + side * 0.19), 0, side * 0.11 * tip), blend)
		_driver_nodes[8 + i].rotation = _start_angles[8 + i].lerp(Vector3(-0.21 - tuck * 0.85, 0, 0), blend)
		_driver_nodes[10 + i].rotation = _start_angles[10 + i].lerp(Vector3(0.07 + 0.23 * tuck, 0, 0), blend)
	if is_finite(_floor_y) and p > 0.0:
		_fit_to_floor(blend)
	_visual._sync_hero_rig()


func _fit_to_floor(blend: float) -> void:
	var lowest := minf(_visual.body.global_position.y - 0.14, _visual.head.to_global(Vector3(0, 0.16, 0)).y - 0.14)
	for i in 2:
		lowest = minf(lowest, _visual.knees[i].global_position.y - 0.075)
		lowest = minf(lowest, _visual.elbows[i].global_position.y - 0.065)
		lowest = minf(lowest, _visual.elbows[i].to_global(Vector3(0, -0.32, 0)).y - 0.045)
		lowest = minf(lowest, _visual.ankles[i].to_global(Vector3(0, -0.10, -0.17)).y)
	var correction := maxf(_floor_y + 0.015 - lowest, 0.0) * blend
	_visual.body.global_position.y += correction


func _find_clear_fall(actor: CharacterBody3D, preferred: Vector3) -> Vector3:
	var space := actor.get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.ZERO, 1, [actor.get_rid()])
	var ground := _floor_at(space, ray, actor.global_position)
	if not is_finite(ground):
		return preferred
	_floor_y = ground
	var query := PhysicsShapeQueryParameters3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.21
	query.shape = sphere
	query.collision_mask = 1 | 8
	query.exclude = [actor.get_rid()]
	query.transform.origin = Vector3(actor.global_position.x, ground + 0.48, actor.global_position.z)
	var best := -1.0
	var direction := preferred
	for candidate in [preferred, preferred.rotated(Vector3.UP, PI * 0.5),
			preferred.rotated(Vector3.UP, -PI * 0.5), -preferred]:
		query.motion = candidate * 1.47
		var clearance := space.cast_motion(query)[0]
		if clearance > best + 0.05:
			best = clearance
			direction = candidate
		if best >= 0.96:
			break
	_room = smoothstep(0.25, 0.95, best)
	for offset in [1.01 * _room, -0.64 * _room]:
		var end_ground := _floor_at(space, ray, actor.global_position + direction * offset)
		if is_finite(end_ground):
			_floor_y = maxf(_floor_y, end_ground)
	return direction


func _floor_at(space: PhysicsDirectSpaceState3D, ray: PhysicsRayQueryParameters3D, at: Vector3) -> float:
	ray.from = at + Vector3.UP * 0.42
	ray.to = at - Vector3.UP * 0.54
	var result := space.intersect_ray(ray)
	return result.position.y if not result.is_empty() and result.normal.y >= 0.68 else -INF
