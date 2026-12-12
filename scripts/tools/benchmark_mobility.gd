extends SceneTree
## Replay CPU/Jolt work against one fixed live district snapshot, never wall-clock FPS.
## godot --headless --fixed-fps 60 --path . --script res://scripts/tools/benchmark_mobility.gd -- user://mobility.json

const HORIZONS := [0.90, 1.8, 3.6, 5.4, 7.2, 8.9]
const City = preload("res://scripts/city/city_simulation.gd")
const Paths = preload("res://scripts/city/pedestrian_graph.gd")
const Traffic = preload("res://scripts/systems/district_traffic.gd")
const Agent = preload("res://scripts/systems/traffic_agent.gd")
const Mount = preload("res://scripts/vehicles/riding_horse.gd")

class ProbeAgent extends Agent:
	var narrow_steps := 0
	func _free_step(start: Transform3D, finish: Transform3D, turning_maneuver := false) -> float:
		narrow_steps += 1
		return super._free_step(start, finish, turning_maneuver)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(1660)
	var scene := (load("res://scenes/world/petersburg_district.tscn") as PackedScene).instantiate()
	scene.set_meta(&"performance_benchmark", true)
	root.add_child(scene)
	current_scene = scene
	await process_frame
	await physics_frame
	var city: City = scene.get_node("CitySimulation")
	var traffic: Traffic = scene.get_node("DistrictTraffic")
	var horse: Mount = get_first_node_in_group(&"riding_horses")
	var exclude: Array[RID] = []
	for body: Agent in get_nodes_in_group(Agent.ROAD_GROUP):
		exclude.append(body.get_rid())
	var probes: Array[ProbeAgent] = []
	for kind in [Agent.Profile.AUTOMOBILE, Agent.Profile.CARRIAGE, Agent.Profile.BICYCLE]:
		var probe := ProbeAgent.new()
		traffic.add_child(probe)
		probe.setup(traffic._roaming[0], kind, 0.0, true)
		probe.enable_roaming(traffic._roaming, 1.0)
		probe.collision_layer = 0
		probe.set_physics_process(false)
		probes.append(probe)
	var results := {
		"engine": Engine.get_version_info().string, "cpu": OS.get_processor_name(),
		"seed": 1660, "warmup": 1, "citizens": city.citizens.size(), "fleet": exclude.size(),
		"roaming_lanes": traffic._roaming.size(), "street_citizens": get_nodes_in_group(&"street_citizens").size(),
		"samples": []
	}
	for iteration in 6:
		var row := {}
		_walks(city, exclude, row)
		_schedule(city, row)
		_traffic(traffic, probes, row)
		_support(horse, row)
		_bicycles(scene.get_node("DistrictRiding"), row)
		if iteration:
			results.samples.append(row)
		print(JSON.stringify(row))
	var args := OS.get_cmdline_user_args()
	var file := FileAccess.open(args[0] if args else "user://mobility.json", FileAccess.WRITE)
	if not file:
		quit(2)
		return
	file.store_string(JSON.stringify(results, "\t") + "\n")
	file.close()
	quit()


func _walks(city: City, exclude: Array[RID], row: Dictionary) -> void:
	var space := city.world.get_world_3d().direct_space_state
	var survey: Dictionary = city.world.get_meta(&"ap4_street_survey")
	var paths := Paths.new()
	var start := Time.get_ticks_usec()
	paths.build(city.citizens, space, city._civic_approaches(), exclude)
	paths.attach_courts(survey.court_uses, survey.entrances, space)
	row.build_us = Time.get_ticks_usec() - start
	var ids := paths.graph.get_point_ids()
	var network := []
	for id in ids:
		network.append([id, paths.graph.get_point_position(id), paths.graph.get_point_connections(id)])
	row.graph_hash = hash(network)
	row.nodes = ids.size()
	var routes: Array[PackedVector3Array] = []
	start = Time.get_ticks_usec()
	for i in range(0, ids.size(), 4):
		var a := paths.graph.get_point_position(ids[i]) + Vector3(0.35, 0, 0.06)
		var b := paths.graph.get_point_position(ids[(i + 3) % ids.size()])
		routes.append(paths.route(a, b, space))
	row.route_us = Time.get_ticks_usec() - start
	row.route_hash = hash(routes)
	row.routes = routes.size()
	row.reachable = routes.filter(func(route): return not route.is_empty()).size()


func _schedule(city: City, row: Dictionary) -> void:
	var goals := PackedByteArray()
	var start := Time.get_ticks_usec()
	for p: City.Profile in city.profiles.values():
		for rain in [false, true]:
			for minute in range(0, 1440, 10):
				goals.append(p.occupation.goal_at(minute, p.stagger, rain))
	row.schedule_us = Time.get_ticks_usec() - start
	row.goals = goals.size()
	row.goals_hash = hash(goals)


func _traffic(traffic: Traffic, probes: Array[ProbeAgent], row: Dictionary) -> void:
	var limits := PackedFloat64Array()
	var steps := 0
	var start := Time.get_ticks_usec()
	for probe in probes:
		probe.narrow_steps = 0
		for lane in traffic._roaming:
			probe.lane = lane
			for i in 120:
				probe.progress = lane.curve.get_baked_length() * i / 120.0
				var horizon: float = HORIZONS[i % 6]
				limits.append(probe._clear_distance(horizon, probe._pose_at(probe.progress)))
		steps += probe.narrow_steps
	row.traffic_us = Time.get_ticks_usec() - start
	row.sweeps = limits.size()
	row.narrow_steps = steps
	row.braking_hash = hash(limits)


func _support(horse: Mount, row: Dictionary) -> void:
	var supports := PackedByteArray()
	var start := Time.get_ticks_usec()
	for i in 1000:
		supports.append(int(horse._delivery_support(0.08 if i % 2 else -0.04)))
	row.horse_us = Time.get_ticks_usec() - start
	row.hoof_hash = hash(supports)


func _bicycles(riding: Node, row: Dictionary) -> void:
	var sites := PackedVector2Array()
	var parked := []
	var bicycles := []
	for person: Node in riding.get_node("ParkedBicycles").get_children():
		if person.bicycle:
			bicycles.append(person.bike_model)
			parked.append([String(person.name), person.global_transform])
			var p: Vector3 = person.global_position
			sites.append(Vector2(p.x, p.z))
	# Include occupied pavements, not just the selected parking sites.
	for person: Node3D in get_nodes_in_group(&"street_citizens").slice(0, 12):
		sites.append(Vector2(person.global_position.x, person.global_position.z))
	row.parked = parked.size()
	row.parked_hash = hash(parked)
	var start := Time.get_ticks_usec()
	var blocked := PackedByteArray()
	if riding.has_method(&"_parking_exclusions"):
		blocked = riding.call(&"_parking_exclusions", sites)
	else: # The same harness can be copied back to the reference commit.
		for site in sites:
			blocked.append(int(riding.call(&"_crosses_pedestrian_route", site)))
	row.parking_us = Time.get_ticks_usec() - start
	row.blocked_hash = hash(blocked)
	start = Time.get_ticks_usec()
	for i in 200:
		for bike in bicycles:
			bike.roll(0.0, 1.0 / 60.0)
	row.parked_roll_us = Time.get_ticks_usec() - start
