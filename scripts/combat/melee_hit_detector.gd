extends RefCounted

const Health = preload("res://scripts/combat/health_component.gd")
const FIST_RADIUS := 0.085
const TARGET_LAYERS := 2 | 4 | 16
const SOLID_LAYERS := 1 | 8 | TARGET_LAYERS

var _sweep := CapsuleShape3D.new()
var _query := PhysicsShapeQueryParameters3D.new()
var _ray := PhysicsRayQueryParameters3D.new()
var contact_position := Vector3.INF
var contact_normal := Vector3.ZERO


func _init() -> void:
	_sweep.radius = FIST_RADIUS
	_query.shape = _sweep
	_query.collision_mask = TARGET_LAYERS
	_ray.collision_mask = SOLID_LAYERS
	_ray.hit_from_inside = true


func find_target(attacker: CharacterBody3D, facing: Vector3, reach: float,
		from: Vector3, to: Vector3, only_target: CharacterBody3D = null) -> Health:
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
		best = separation
		selected = health
		contact_position = ray_hit.position if not ray_hit.is_empty() else from.lerp(to, 0.5)
		contact_normal = ray_hit.normal if not ray_hit.is_empty() else -facing
	return selected
