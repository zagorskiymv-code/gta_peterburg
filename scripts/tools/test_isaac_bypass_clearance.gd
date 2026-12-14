extends SceneTree
## Separate local control for test_palace_routes. Run the same script on the
## release base and candidate; no production geometry, collision layers,
## movement settings or ordinary path tests are changed by this fixture.
const AXIS := -84.6
const TICKS := 620
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _expect(ok: bool, message: String) -> void:
	if not ok:
		_failures += 1
		push_error(message)


func _run() -> void:
	seed(0x1899)
	change_scene_to_file(ProjectSettings.get_setting("application/run/world_scene"))
	await scene_changed
	var clock := current_scene.get_node("Lighting")
	clock.call("restore_city_time", 960)
	clock.set_process(false)
	var player := current_scene.get_node("PlayerSpawn/Player") as CharacterBody3D
	var capsule := player.get_node("CollisionShape3D") as CollisionShape3D
	var carriage := current_scene.get_node("DistrictTraffic/CarriageFleet/Carriage02") as PhysicsBody3D
	var space := player.get_world_3d().direct_space_state
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = capsule.shape
	query.collision_mask = 1
	# This first probe is strictly site geometry. The real walk below uses
	# normal actor collision, including a positive control with actual traffic.
	var other_rids: Array[RID] = []
	for body in current_scene.find_children("*", "CollisionObject3D", true, false):
		if not body is StaticBody3D or body is AnimatableBody3D:
			other_rids.append((body as CollisionObject3D).get_rid())
	query.exclude = other_rids
	player.set_process_unhandled_input(false)
	player.global_position = Vector3(AXIS, 0.15, -130.0)
	for frame in 4:
		await physics_frame
	var clear := 0
	for x: float in [-88.4, -86.5, AXIS, -82.1, -80.6]:
		for i in 411:
			var pos := Vector3(x, 0.10, -129.0 - i * 0.1)
			var floor := space.intersect_ray(PhysicsRayQueryParameters3D.create(
				pos + Vector3.UP * 0.2, pos - Vector3.UP * 0.3, 1, other_rids))
			query.transform = Transform3D(capsule.global_basis, pos + capsule.position)
			if not floor.is_empty() and floor.collider.name == &"BypassRoadCollision" and floor.normal.y > 0.98 \
					and space.intersect_shape(query, 1).is_empty():
				clear += 1
	_expect(clear == 2055, "All 2055 original road positions support the real capsule without masonry")

	# Park one actual carriage in the test area to prove that the full game
	# can legitimately stop a player walking in the carriageway. Remove just
	# this test obstacle and require the same held input to continue unaided.
	carriage.set_physics_process(false)
	carriage.global_transform = Transform3D(Basis.IDENTITY, Vector3(AXIS, 0.05, -136.99))
	player.camera_yaw = 0.0
	player._update_camera_pivot()
	Input.action_press("move_forward")
	var contact := ""
	var stopped_at := Vector3.ZERO
	for frame in TICKS:
		await physics_frame
		if frame == 350:
			stopped_at = player.global_position
			carriage.queue_free()
		if frame < 350:
			for i in player.get_slide_collision_count():
				var hit := player.get_slide_collision(i)
				if hit.get_collider() == carriage:
					contact = str(current_scene.get_path_to(carriage))
	Input.action_release("move_forward")
	_expect(contact == "DistrictTraffic/CarriageFleet/Carriage02"
		and absf(stopped_at.z - (-133.7694)) < 0.07, "Real carriage stops the player on the disputed axis")
	_expect(player.global_position.z < -138.0 and player.is_on_floor(), "Normal movement resumes past the disputed point")
	print("ISAAC BYPASS CLEARANCE: ", clear, "/2055 support+capsule; live contact=", contact,
		"; blocked_z=", snappedf(stopped_at.z, 0.001), "; resumed_z=", snappedf(player.global_position.z, 0.001),
		"; failures=", _failures)
	quit(int(_failures != 0))
