extends RefCounted

const Health = preload("res://scripts/combat/health_component.gd")
const FIST_RADIUS := 0.085
const TARGET_LAYERS := 2 | 4 | 16
const SOLID_LAYERS := 1 | 8 | TARGET_LAYERS

var _sweep := CapsuleShape3D.new()
var _query := PhysicsShapeQueryParameters3D.new()
var _ray := PhysicsRayQueryParameters3D.new()
var contact_zone: StringName
var contact_position := Vector3.INF
var contact_normal := Vector3.ZERO


func _init() -> void:
	_sweep.radius = FIST_RADIUS
	_query.shape = _sweep
	_query.collision_mask = TARGET_LAYERS
	_ray.collision_mask = SOLID_LAYERS
	_ray.hit_from_inside = true


func find_target(attacker: CharacterBody3D, facing: Vector3, reach: float,
		from: Vector3, to: Vector3, only_target: CharacterBody3D = null, punch := false) -> Health:
	contact_zone = &""
	contact_position = Vector3.INF
	contact_normal = Vector3.ZERO
	var space := attacker.get_world_3d().direct_space_state
	var sweep := to - from
	_sweep.height = sweep.length() + 2.0 * FIST_RADIUS
	var basis := Basis.IDENTITY if sweep.is_zero_approx() else Basis(Quaternion(Vector3.UP, sweep.normalized()))
	_query.transform = Transform3D(basis, from.lerp(to, 0.5))
	_query.exclude = [attacker.get_rid()]
	var selected: Health
	var best := INF
	for contact in space.intersect_shape(_query, 8):
		var target := contact.collider as CharacterBody3D
		if not is_instance_valid(target) or (only_target != null and target != only_target):
			continue
		var health := target.get_node_or_null("Health") as Health
		if health == null or not health.accepts_damage() \
				or (target.is_in_group(&"story_contacts") and not health.is_in_group(&"story_damage_policy")):
			continue
		var offset := (target.global_position - attacker.global_position).slide(Vector3.UP)
		var separation := offset.length_squared()
		if separation >= best or separation > reach * reach or offset.dot(facing) < offset.length() * 0.32:
			continue
		# Check the path at the height of the swinging hand. Character capsules
		# and vehicles can shield a target as well as solid world geometry.
		_ray.from = Vector3(attacker.global_position.x, from.lerp(to, 0.5).y, attacker.global_position.z)
		_ray.to = Vector3(target.global_position.x, _ray.from.y, target.global_position.z)
		_ray.exclude = [attacker.get_rid()]
		var ray_hit := space.intersect_ray(_ray)
		if not ray_hit.is_empty() and target.has_method(&"vehicle_body") \
				and ray_hit.collider == target.call(&"vehicle_body"):
			_ray.exclude = [attacker.get_rid(), ray_hit.collider.get_rid()]
			ray_hit = space.intersect_ray(_ray)
		if not ray_hit.is_empty() and ray_hit.collider != target:
			continue
		var visual := target.get_node_or_null("CharacterVisual")
		if punch and visual and visual.has_method(&"head_hit_center"):
			if not _check_punch(visual, from, to, facing):
				continue
			best = separation
			selected = health
			continue
		best = separation
		selected = health
		contact_position = ray_hit.position if not ray_hit.is_empty() else from.lerp(to, 0.5)
		contact_normal = ray_hit.normal if not ray_hit.is_empty() else -facing
	return selected


# Character capsules are for locomotion. Refine their broad-phase result
# against the animated head and two short, torso-local capsule segments.
func _check_punch(visual: Node, from: Vector3, to: Vector3, facing: Vector3) -> bool:
	var torso: Node3D = visual.upper_body
	var scale := torso.global_basis.y.length()
	var head: Vector3 = visual.head_hit_center()
	var nearest := INF
	var zone: StringName
	var point := Vector3.ZERO
	var normal := Vector3.ZERO
	for region in [&"face", &"chest", &"abdomen"]:
		var a := head
		var b := head
		var radius: float = visual.head_hit_radius()
		if region != &"face":
			var high: bool = region == &"chest"
			a = torso.to_global(Vector3.UP * (0.26 if high else 0.02))
			b = torso.to_global(Vector3.UP * (0.40 if high else 0.13))
			radius = (0.176 if high else 0.153) * scale
		var pair := Geometry3D.get_closest_points_between_segments(from, to, a, b)
		var separation := pair[0] - pair[1]
		var gap := separation.length() - radius
		if gap > FIST_RADIUS or gap >= nearest:
			continue
		nearest = gap
		zone = region
		# A sample ending inside a hurt volume must still mark the entry side.
		var entry := from - pair[1]
		normal = entry.normalized() if entry.dot(facing) < -0.04 else -facing
		point = pair[1] + normal * radius
	if zone == &"":
		return false
	contact_zone = zone
	contact_position = point
	contact_normal = normal
	return true
