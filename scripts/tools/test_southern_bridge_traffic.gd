extends SceneTree
## Checks the production roaming pose and collision sweeps on the real road mesh in both directions.
const Agent = preload("res://scripts/systems/traffic_agent.gd")
const Traffic = preload("res://scripts/systems/district_traffic.gd")

var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/world_scene"))
	await scene_changed
	var traffic := current_scene.get_node("DistrictTraffic") as Traffic
	# Isolate this crossing from other moving road users, not its static collisions.
	for other in get_nodes_in_group(&"traffic_road_agents"):
		other.queue_free()
	await process_frame
	await physics_frame
	var agents: Array[Agent] = []
	var exclude: Array[RID] = []
	for i in 2:
		var z: float = [66.37, 69.63][i]
		var from_x: float = [40.0, 71.0][i]
		var to_x: float = [71.0, 40.0][i]
		var road := traffic._build_path("SouthBridgeTest%d" % i, PackedVector3Array([
			Vector3(from_x, 0, z), Vector3(to_x, 0, z)]))
		var car := Agent.new()
		traffic.add_child(car)
		car.setup(road, Agent.Profile.AUTOMOBILE if i == 0 else Agent.Profile.CARRIAGE)
		var only_this_lane: Array[Path3D] = [road]
		car.enable_roaming(only_this_lane, 1.0)
		agents.append(car)
		exclude.append(car.get_rid())
	# A passing forecast must recognize the named carriageways, never arbitrary dirt or footways.
	for position: Vector3 in [Vector3(71.1, 0.06, 28), Vector3(79, 0.06, -27), Vector3(27, 0.06, 68)]:
		if not agents[0]._road_supports(Transform3D(Basis.IDENTITY, position)):
			printerr("Existing road incorrectly rejected by traffic at ", position)
			failures += 1
	if agents[0]._road_supports(Transform3D(Basis.IDENTITY, Vector3(5.5, 0.06, 51))):
		printerr("Traffic must not treat a sidewalk as a passing lane")
		failures += 1
	var probes := [0, 0]
	var bad_support := [0, 0]
	for frame in 1440:
		await physics_frame
		for i in 2:
			var agent := agents[i]
			var p := agent.global_position
			if frame % 6 != 0 or p.x < 44 or p.x > 67:
				continue
			probes[i] += 1
			var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, 3.0, p.z), Vector3(p.x, -0.5, p.z), 1, exclude)
			var hit := agent.get_world_3d().direct_space_state.intersect_ray(q)
			if hit.is_empty() or hit.collider.name != &"CarriagewayCollision" \
					or p.y - hit.position.y < -0.015 or p.y - hit.position.y > 0.30:
				bad_support[i] += 1
		if agents[0].at_terminal and agents[1].at_terminal:
			break
	for i in 2:
		var agent := agents[i]
		if probes[i] < 15 or bad_support[i] != 0 or not agent.at_terminal or agent.distance_driven < 30.9:
			failures += 1
			printerr("South bridge lane %d incomplete or off the deck: %s, distance %.2f, %d/%d invalid contacts" % [
				i, agent.global_position, agent.distance_driven, bad_support[i], probes[i]])
	print("SOUTHERN BRIDGE TRAFFIC: %d failures; floor probes %s, invalid %s" % [failures, probes, bad_support])
	quit(int(failures != 0))
