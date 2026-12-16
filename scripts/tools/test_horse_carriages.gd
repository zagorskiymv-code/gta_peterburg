extends SceneTree

## godot --headless --path . --fixed-fps 60 --script res://scripts/tools/test_horse_carriages.gd

const Agent = preload("res://scripts/systems/traffic_agent.gd")
const Horse = preload("res://scripts/vehicles/horse_visual.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/world_scene"))
	await scene_changed
	await physics_frame
	var stable := current_scene.get_node("PalaceStables") as Node3D
	var observer := current_scene.get_node("PlayerSpawn/Player") as CharacterBody3D
	var space := observer.get_world_3d().direct_space_state
	var boxes := stable.find_children("Horse*", "AnimatableBody3D", true, false)
	_expect(boxes.size() == 5 and stable.global_position.x < -36.0, "Five horses in the stable outside Palace Square")
	var coat_indices := {}
	for horse in boxes:
		var model := horse.get_node("HorseVisual") as Horse
		coat_indices[model.coat_index] = true
		_expect(model._legs.size() == 4, "Four articulated legs")
	_expect(coat_indices.size() == 5, "Five distinct coats")

	var player_pose := observer.global_transform
	player_pose.origin = stable.to_global(Vector3(0, 0.075, 6.0))
	_expect(not observer.test_move(player_pose, Vector3.FORWARD * 5.75), "The stable entrance and center aisle are clear")

	observer.global_position = player_pose.origin
	# W is camera-relative. Free Play starts at the Admiralty; a
	# teleport to this fixture retains that heading unless we face the aisle.
	var toward_aisle := stable.to_global(Vector3(0, 0.075, 0)) - player_pose.origin
	observer.camera_yaw = atan2(-toward_aisle.x, -toward_aisle.z)
	observer._update_camera_pivot()
	for frame in 12:
		await physics_frame
	Input.action_press("move_forward")
	for frame in 300:
		await physics_frame
		if stable.to_local(observer.global_position).z < 1.2:
			break
	Input.action_release("move_forward")
	_expect(stable.to_local(observer.global_position).z < 1.2 and observer.is_on_floor(), "Player walks in over the stable threshold")
	observer.global_position = Vector3(0, 0.06, 12)

	var carriages := current_scene.get_node("DistrictTraffic/CarriageFleet").get_children()
	_expect(carriages.size() == 4, "Four moving carriages")
	var distance := {}
	var pose := {}
	var collisions := {}
	var clear_ground := true
	var walker_first: Vector3 = boxes[-1].global_position
	var walked := false
	var bent_leg := false
	var mixed_fleet: Array[Node] = carriages.duplicate()
	mixed_fleet.append_array(current_scene.get_node("DistrictTraffic/TrafficFleet").get_children())
	var excludes: Array[RID] = []
	for agent: Agent in mixed_fleet:
		excludes.append(agent.get_rid())

	for agent: Agent in carriages:
		var carriage := agent.get_node("HorseCarriage")
		_expect(carriage.get_node("Coachman/CharacterVisual").legs[0].rotation.x > 1.4 and carriage.has_node("OpenCoach/PassengerBench"),
				"Coachman and passenger bench")
		distance[agent] = agent.distance_driven
		pose[agent] = carriage.get_node("HarnessHorse")._legs[0].rotation.x

	_check_batched_visuals(carriages)

	var walker := boxes[-1] as AnimatableBody3D
	for frame in 60 * 90:
		await physics_frame
		if frame % 35 != 0:
			continue
		if frame < 60 * 18:
			walked = walked or walker.global_position.distance_to(walker_first) > 0.9
			for horse: AnimatableBody3D in boxes:
				if not _body_clear(space, horse, horse.get_child(0) as CollisionShape3D):
					collisions[horse.name] = horse.global_position
		for agent: Agent in carriages:
			bent_leg = bent_leg or absf(agent.get_node("HorseCarriage/HarnessHorse")._legs[0].rotation.x - pose[agent]) > 0.18
			var shape := agent.get_node("VehicleFootprint") as CollisionShape3D
			if not _body_clear(space, agent, shape):
				collisions[agent.name] = agent.global_position
			for axle_z: float in [-1.41, 0.47, 1.97]:
				var base := agent.to_global(Vector3(0, 0, axle_z))
				var floor_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
						base + Vector3.UP * 0.65, base - Vector3.UP * 0.68, 1, excludes))
				clear_ground = clear_ground and not floor_hit.is_empty() and floor_hit.normal.y > 0.70

	_expect(walked and bent_leg, "Stable horse walks in the pen and traffic horses articulate their gait")
	_expect(collisions.is_empty(), "No overlap with other bodies: %s" % collisions)
	_expect(clear_ground, "Horse and axles remain over the existing roads")
	for agent: Agent in carriages:
		var traveled: float = agent.distance_driven - distance[agent]
		_expect(traveled > 45.0, "%s moves through the network (%.1f m)" % [agent.name, traveled])
	print("HORSE CARRIAGES: %d failures" % failures)
	quit(int(failures > 0))


func _check_batched_visuals(carriages: Array[Node]) -> void:
	var first_shell: Mesh
	var first_wheel: Mesh
	var paint_colors := {}
	for vehicle in carriages:
		var carriage := vehicle.get_node("HorseCarriage")
		var coach := carriage.get_node("OpenCoach/Coachwork") as MeshInstance3D
		var wheel := carriage._wheels[0].get_node("WheelAssembly") as MeshInstance3D
		var horse: Horse = carriage.get_node("HarnessHorse")
		var legs := horse._rig.get_node("WeightedLegs") as MeshInstance3D
		var hair := horse._rig.get_node("WeightedManeAndTail") as MeshInstance3D
		_expect(legs.skin == hair.skin and legs.mesh.get_surface_count() == 1, "Joined horse skin retains its skeleton")
		var skin_arrays := legs.mesh.surface_get_arrays(0)
		var unique := {}
		var bone_ids: PackedInt32Array = skin_arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = skin_arrays[Mesh.ARRAY_WEIGHTS]
		for i in weights.size():
			if weights[i] > 0.0001:
				unique[bone_ids[i]] = true
		for leg in ["LeftFore", "RightFore", "LeftHind", "RightHind"]:
			for joint in ["Upper", "Lower", "Hoof"]:
				_expect(unique.has(horse._rig.find_bone(leg + joint)), "Independent skin weights: " + leg + joint)
		_expect(horse._rig.has_node("HeadMesh/HeadAndJaw") and horse.head.get_child_count() >= 2,
				"Rigid details follow the head socket; bit attachments remain on the articulated head")
		paint_colors[(coach.get_active_material(3) as StandardMaterial3D).albedo_color] = true
		if first_shell == null:
			first_shell = coach.mesh
			first_wheel = wheel.mesh
		else:
			_expect(coach.mesh == first_shell and wheel.mesh == first_wheel, "Coaches reuse shell and wheel geometry")
	_expect(paint_colors.size() == carriages.size(), "Batched coachwork preserves the fleet liveries")


func _body_clear(space: PhysicsDirectSpaceState3D, body: AnimatableBody3D, collision: CollisionShape3D) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	var slightly_smaller := BoxShape3D.new()
	slightly_smaller.size = collision.shape.size - Vector3(0.04, 0.05, 0.04)
	query.shape = slightly_smaller
	query.transform = collision.global_transform
	query.exclude = [body.get_rid()]
	query.collision_mask = 15
	return space.intersect_shape(query, 1).is_empty()


func _expect(condition: bool, message: String) -> void:
	if not condition:
		printerr(message)
		failures += 1
