extends RefCounted

## Local velocity planner. Physics broadphase only, on a staggered clock:
## no scene-wide character scan, spawn, teleport, navigation or path rewriting.
const PERSONAL_SPACE := 0.87
# Two 32 cm capsule radii plus 6 cm. Personal space is a comfort
# preference, not a wall between already non-intersecting parallel lanes.
const PASSING_GAP := 0.70
const MAX_NEIGHBOURS := 12
const FORECAST := 1.15
const FOOTWAY_DROP := 0.068

var _query := PhysicsShapeQueryParameters3D.new()
var _support := PhysicsRayQueryParameters3D.new()
var _hit := KinematicCollision3D.new()
var _next_scan := 0.0
var _heading := Vector3.ZERO
var _speed_limit := INF
var _scale := 1.0
var _passing: CharacterBody3D
var _origin := Vector3.ZERO
var _forward := Vector3.ZERO
var _side := Vector3.ZERO
var _width := 0.0
var _pass_end := 0.0
var step_ahead := false
var attention: Node3D
var traffic_hazard := false
var _phase: float


func configure(actor: CharacterBody3D, phase: float) -> void:
	var shape := SphereShape3D.new()
	shape.radius = 3.35
	_query.shape = shape
	_query.collision_mask = 2 | 4 | 8
	_query.exclude = [actor.get_rid()]
	_support.collision_mask = 1
	_support.exclude = _query.exclude
	_phase = phase


func reset() -> void:
	_heading = Vector3.ZERO
	_width = 0.0
	_passing = null
	attention = null
	traffic_hazard = false
	_next_scan = 0.0


func neighbours(actor: CharacterBody3D) -> Array[Dictionary]:
	_query.transform.origin = actor.global_position + Vector3.UP * 0.89
	return actor.get_world_3d().direct_space_state.intersect_shape(_query, MAX_NEIGHBOURS)


func steer(actor: CharacterBody3D, heading: Vector3, distance: float, speed: float,
		delta: float, lod: int) -> Vector3:
	_next_scan -= delta
	if _width > 0.0:
		var along := (actor.global_position - _origin).dot(_forward)
		if along >= _pass_end or heading.dot(_forward) < 0.60:
			_width = 0.0
		elif is_instance_valid(_passing) and (_passing.global_position - actor.global_position).dot(_forward) < -0.66:
			_width = 0.0
		if _width == 0.0:
			_passing = null
			_next_scan = 0.0
	if _next_scan <= 0.0 or heading.dot(_heading) < 0.94:
		var first := _heading.is_zero_approx()
		_heading = heading
		_scan(actor, heading, distance, speed)
		var interval := (0.09 + 0.026 * lod) if _scale >= 1.0 and _speed_limit == INF else 0.062
		_next_scan = interval * (0.4 + 0.6 * _phase if first else 1.0)
	var desired := minf(speed * _scale, _speed_limit)
	if _width > 0.0:
		# Hold a lane in the original street frame until the other body is behind.
		var error := _width - (actor.global_position - _origin).dot(_side)
		var turn := clampf(2.75 * error, -0.38, 0.72)
		heading = (_forward + _side * turn).normalized()
	return heading * desired


func _scan(actor: CharacterBody3D, heading: Vector3, distance: float, speed: float) -> void:
	_speed_limit = INF
	_scale = 1.0
	attention = null
	traffic_hazard = false
	var nearest := INF
	for result: Dictionary in neighbours(actor):
		var other := result.collider as PhysicsBody3D
		if other == null:
			continue
		var offset := other.global_position - actor.global_position
		if absf(offset.y) > 1.2:
			continue
		offset.y = 0.0
		var depth := offset.dot(heading)
		if other.collision_layer & 8:
			_consider_traffic(other, heading, speed, offset)
			continue
		var pedestrian := other as CharacterBody3D
		if not pedestrian or depth < 0.04:
			continue
		var other_motion := pedestrian.velocity.slide(Vector3.UP)
		var relative := heading * speed - other_motion
		var eta := clampf(offset.dot(relative) / maxf(0.01, relative.length_squared()), 0.0, FORECAST)
		var miss := (offset - relative * eta).length()
		var side := heading.cross(Vector3.UP)
		var lateral := offset.dot(side)
		if not traffic_hazard and depth < nearest and absf(lateral) < 1.3:
			nearest = depth
			attention = pedestrian
		if absf(lateral) >= PERSONAL_SPACE and miss >= PERSONAL_SPACE:
			continue
		var following := other_motion.dot(heading)
		if absf(lateral) >= PASSING_GAP and miss >= PASSING_GAP and absf(other_motion.dot(side)) < 0.28:
			_scale = minf(_scale, lerpf(0.82, 1.0, smoothstep(PASSING_GAP, PERSONAL_SPACE, miss)))
			continue
		if pedestrian == _passing and _width > 0.0:
			_scale = minf(_scale, 0.84)
			if depth < 0.7 and absf(lateral) < 0.66:
				_scale = minf(_scale, 0.45)
			continue
		if _width == 0.0 and following < -0.35 and miss < PERSONAL_SPACE and distance > 1.6 \
				and pedestrian.is_in_group(&"street_citizens") and depth > 1.20:
			# Both take their own right on a head-on encounter. If already
			# separated, widen that gap instead of crossing each other.
			var away := -side if lateral > 0.12 else side
			var width := clampf((0.95 + offset.dot(away)) * 0.53, 0.12, 0.55)
			if _clear_lane(actor, heading, away, width, minf(distance, 2.10)):
				_commit(actor, pedestrian, heading, away, width, minf(distance - 0.35, depth + 0.45))
				_scale = minf(_scale, 0.84)
				continue
		if miss >= PERSONAL_SPACE:
			continue
		if absf(other_motion.dot(side)) > 0.46 and lateral < -0.2 and depth > 0.75:
			# Crossing pedestrians give the person arriving from the right priority.
			continue
		var gap := maxf(0.0, depth - PERSONAL_SPACE)
		var matching := clampf(following, 0.0, speed)
		_speed_limit = minf(_speed_limit, matching + gap * 1.60 if gap > 0.08 else 0.0)
	# Avoid street furniture only where a complete, supported bypass is clear.
	# Low risers are left to CharacterStep; walls on narrow lanes are not rounded blindly.
	step_ahead = false
	if _width <= 0.0 and actor.is_on_floor() and actor.test_move(actor.global_transform,
			heading * minf(distance, 1.35), _hit, 0.005) and _hit.get_normal().y < 0.68:
		var obstacle := _hit.get_collider()
		if obstacle is StaticBody3D and not obstacle is AnimatableBody3D:
			var raised := actor.global_transform.translated(Vector3.UP * 0.195)
			if not actor.test_move(raised, heading * minf(distance, 1.35), null, 0.005):
				step_ahead = true
			elif distance > 2.6:
				var right := heading.cross(Vector3.UP)
				for sign_x: float in [1.0, -1.0]:
					if _clear_lane(actor, heading, right * sign_x, 0.78, 2.48):
						_commit(actor, null, heading, right * sign_x, 0.78, 2.48)
						_scale = minf(_scale, 0.78)
						break


func _consider_traffic(other: PhysicsBody3D, heading: Vector3, speed: float, offset: Vector3) -> void:
	var forward := -other.global_basis.z.slide(Vector3.UP).normalized()
	var travel := (other as CharacterBody3D).velocity.dot(forward) if other is CharacterBody3D else 0.0
	if other.is_in_group(&"traffic_road_agents"):
		travel = float(other.get(&"speed"))
	var right := forward.cross(Vector3.UP)
	var box := other.get_node_or_null(^"VehicleFootprint") as CollisionShape3D
	var size := (box.shape as BoxShape3D).size if box and box.shape is BoxShape3D else Vector3(1.85, 1.0, 3.5)
	var side_limit := size.x * 0.5 + 0.50
	var front_limit := size.z * 0.5 + 0.54
	var crossing := offset.dot(right) * heading.dot(right)
	if absf(offset.dot(right)) >= side_limit and crossing <= 0.0:
		return # a parallel pavement, or already leaving the lane
	var relative := heading * speed - forward * travel
	for i in 6:
		var future := offset - relative * (0.18 * (i + 1))
		if absf(future.dot(right)) <= side_limit and absf(future.dot(forward)) <= front_limit:
			_speed_limit = 0.0
			attention = other
			traffic_hazard = true
			return


func _commit(actor: CharacterBody3D, other: CharacterBody3D, heading: Vector3,
		side: Vector3, width: float, end: float) -> void:
	_passing = other
	_origin = actor.global_position
	_forward = heading
	_side = side
	_width = width
	_pass_end = end


func _clear_lane(actor: CharacterBody3D, heading: Vector3, side: Vector3, width: float, extent: float) -> bool:
	var space := actor.get_world_3d().direct_space_state
	var start := actor.global_transform.translated(Vector3.UP * 0.018)
	var offset := side * width
	if actor.test_move(start, offset, null, 0.01) or actor.test_move(start.translated(offset),
			heading * extent, null, 0.01):
		return false
	# Check both feet and the outer edge. Do not turn a passing move into a
	# step down from a pavement, onto a carriageway or off a quay.
	for i in 5:
		_support.from = actor.global_position + side * (width + 0.19) + heading * (extent * i * 0.25) + Vector3.UP * 0.12
		_support.to = _support.from - Vector3.UP * (0.12 + FOOTWAY_DROP)
		var floor_hit := space.intersect_ray(_support)
		if floor_hit.is_empty() or floor_hit.normal.y < 0.90:
			return false
		var floor_name := String(floor_hit.collider.name)
		if floor_name.contains("Road") or floor_name.contains("Carriageway"):
			return false
	return true
