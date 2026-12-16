extends SceneTree

## godot --headless --path . --fixed-fps 60 --script res://scripts/tools/test_district_compounds.gd
## Check the live Jolt shapes, not just the generator's CollisionShape3D children.
const Preferences = preload("res://scripts/ui/game_preferences.gd")
const DISTRICTS := ["EastBirmingham", "BirmenburgApproach", "Capital1899", "Region1899"]
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(1660)
	var preferences := Preferences.new()
	preferences.use_preset(3)
	var started := Time.get_ticks_usec()
	var city := (load("res://scenes/world/petersburg_district.tscn") as PackedScene).instantiate()
	city.set_meta(&"performance_preferences", preferences)
	city.set_meta(&"performance_benchmark", true)
	root.add_child(city)
	current_scene = city
	print("District ready (ms): ", (Time.get_ticks_usec() - started) / 1000.0)
	for district in DISTRICTS:
		var body: StaticBody3D = city.get_node(district).solid
		_check(body.process_mode == Node.PROCESS_MODE_INHERIT, district + " still disabled")
		_check(PhysicsServer3D.body_get_space(body.get_rid()) == body.get_world_3d().space,
				district + " not active before first tick")
	await physics_frame
	for district in DISTRICTS:
		_verify(city.get_node(district).solid, district)
	quit(int(failures > 0))


func _verify(body: StaticBody3D, district: String) -> void:
	var rid := body.get_rid()
	var count := PhysicsServer3D.body_get_shape_count(rid)
	_check(count > 0 and count == body.get_child_count(), district + " shape count")
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	var hit := false
	for i in count:
		var node := body.get_child(i) as CollisionShape3D
		var shape := PhysicsServer3D.body_get_shape(rid, i)
		var pose := PhysicsServer3D.body_get_shape_transform(rid, i)
		_check(node.shape.get_rid() == shape and pose.is_equal_approx(node.transform),
				district + " shape/transform " + str(i))
		digest.update(var_to_bytes([pose, node.shape.get_class()]))
		if node.shape is BoxShape3D:
			digest.update(var_to_bytes(node.shape.size))
			if not hit:
				var span: Vector3 = node.global_basis.y * (0.25 + node.shape.size.y * 0.5)
				var ray := PhysicsRayQueryParameters3D.create(node.global_position + span,
						node.global_position - span, body.collision_layer)
				hit = body.get_world_3d().direct_space_state.intersect_ray(ray).get("rid") == rid
	_check(hit, district + " no solid surface on first tick")
	print(district, " shapes=", count, " digest=", digest.finish().hex_encode(), " hit=", hit)


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		if failures <= 8:
			push_error(message)
