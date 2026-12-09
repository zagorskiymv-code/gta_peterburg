extends RefCounted


# Shared by ambient law and the scripted pursuit. Static geometry occludes both heights.
static func sees(observer: Node3D, subject: Node3D, distance: float, facing: Vector3,
		eye_height: float = 1.48) -> bool:
	var eye := observer.global_position + Vector3.UP * eye_height
	var offset := subject.global_position + Vector3.UP * 1.25 - eye
	if offset.length_squared() > distance * distance:
		return false
	if offset.length_squared() > 9.0 and facing.dot(offset.slide(Vector3.UP).normalized()) < 0.13:
		return false
	var excluded: Array[RID] = []
	for person in [observer, subject]:
		if person is CollisionObject3D:
			excluded.append(person.get_rid())
	var space := observer.get_world_3d().direct_space_state
	for height: float in [1.18, 1.58]:
		var ray := PhysicsRayQueryParameters3D.create(eye, subject.global_position + Vector3.UP * height, 1, excluded)
		if space.intersect_ray(ray).is_empty():
			return true
	return false


static func collect(citizens: Array, subject: Node3D, victim: Node3D,
		fog: bool, night: bool) -> Array[Node3D]:
	var found: Array[Node3D] = []
	var radius := 8.0 if fog else (13.0 if night else 22.0)
	for npc in citizens:
		if not is_instance_valid(npc) or npc.city_at_home or npc.health.is_dead() or npc == victim:
			continue
		if sees(npc, subject, radius, -npc.global_basis.z):
			found.append(npc)
	return found
