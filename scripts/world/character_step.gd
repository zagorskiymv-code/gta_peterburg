extends RefCounted

const MAX_HEIGHT := 0.19
const MARGIN := 0.005


static func try_step(body: CharacterBody3D, motion: Vector3, radius: float, collision: KinematicCollision3D,
		query: PhysicsRayQueryParameters3D = null) -> bool:
	var rise := height_at(body, motion, radius, collision, query)
	if rise == 0.0:
		return false
	body.global_position.y += rise + MARGIN
	return true


static func height_at(body: CharacterBody3D, motion: Vector3, radius: float, collision: KinematicCollision3D,
		query: PhysicsRayQueryParameters3D = null) -> float:
	if motion.length_squared() < 0.0000001:
		return 0.0
	# Probe slightly ahead even when the edge has nearly stopped the capsule.
	var forward := motion.normalized()
	var probe := forward * maxf(motion.length(), 0.035)
	if not body.test_move(body.global_transform, probe, collision, MARGIN):
		return 0.0
	var floor_cosine := cos(body.floor_max_angle)
	if collision.get_normal().y >= floor_cosine or not collision.get_collider() is StaticBody3D \
			or collision.get_collider() is AnimatableBody3D:
		return 0.0
	var lift := Vector3.UP * (MAX_HEIGHT + MARGIN)
	if body.test_move(body.global_transform, lift, null, MARGIN):
		return 0.0
	var raised := body.global_transform.translated(lift)
	if body.test_move(raised, motion, null, MARGIN):
		return 0.0

	# Look past the rounded nose for the tread rather than the riser.
	var nose := body.global_position + probe + forward * radius
	if query == null:
		query = PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.ZERO, 1)
	query.from = nose + lift
	query.to = nose - Vector3.UP * MARGIN
	var hit := body.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty() or hit.normal.y < floor_cosine:
		return 0.0
	var height: float = hit.position.y - body.global_position.y
	return height if height > MARGIN and height <= MAX_HEIGHT else 0.0
