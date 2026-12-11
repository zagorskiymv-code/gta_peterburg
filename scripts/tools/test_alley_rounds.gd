extends SceneTree

## godot --headless --path . --fixed-fps 60 --script res://scripts/tools/test_alley_rounds.gd
const City = preload("res://scripts/city/city_simulation.gd")
const Citizen = preload("res://scripts/npc/citizen_npc.gd")
const Roster = preload("res://scripts/city/citizen_roster.gd")

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(1660)
	change_scene_to_file("res://scenes/world/petersburg_district.tscn")
	await scene_changed
	var city: City = current_scene.get_node("CitySimulation")
	for frame in 30:
		await physics_frame
	var residents := get_nodes_in_group(&"alley_residents")
	var clerk := current_scene.get_node("PalaceEastQuarter/PalaceEastResidents/BindersClerk")
	_expect(residents.size() == 8 and city.citizens.size() == 91 and city.citizens.has(clerk),
			"Eight alley residents and the quarter clerk retain distinct permanent identities")
	var routes := {}
	var professions := {}
	var work_rounds := 0
	var sleeping := 0
	var route_length := 0.0
	for npc: Citizen in residents:
		_expect(city.profiles.has(npc) and npc.open_itinerary and npc.crowd_lod, "%s roster / LOD" % npc.name)
		if not city.profiles.has(npc):
			continue
		var p: City.Profile = city.profiles[npc]
		professions[p.occupation.profession] = true
		_expect(not routes.has(p.id) and npc.city_route_size() >= 3, "%s unique itinerary" % npc.name)
		routes[p.id] = true
		_expect(p.home == npc.city_route_point(0), "%s home" % npc.name)
		for index in range(1, npc.city_route_size()):
			var a := npc.city_route_point(index - 1)
			var b := npc.city_route_point(index)
			var graph := city.pathways.graph
			var ai := graph.get_closest_point(a)
			var bi := graph.get_closest_point(b)
			_expect(ai >= 0 and bi >= 0 and graph.get_point_position(ai).is_equal_approx(a)
					and graph.get_point_position(bi).is_equal_approx(b)
					and graph.are_points_connected(ai, bi), "%s usable public leg %d" % [npc.name, index])
			route_length += a.distance_to(b)
		var rendered := npc.visual.find_children("*", "MeshInstance3D", true, false)
		_expect(not rendered.is_empty() and rendered.all(func(mesh: MeshInstance3D) -> bool:
				return mesh.visibility_range_end == Citizen.ALLEY_RENDER_DISTANCE), "%s bounded visibility" % npc.name)
		sleeping += int(npc._lod_sleeping)
		var tried_work := false
		for hour in [6, 9, 13, 16, 20]:
			Roster.update(npc, p, hour * 60, false, false)
			if p.goal == Roster.Schedule.Goal.WORK:
				tried_work = true
				_expect(npc._city_goal == (-1 if npc.working_round else npc.city_route_size() - 1),
						"%s occupation works at its post or follows a round" % npc.name)
				break
		_expect(tried_work, "%s has working hours" % npc.name)
		work_rounds += int(npc.working_round)
		Roster.update(npc, p, 60, false, false)
		_expect(p.goal == Roster.Schedule.Goal.HOME and npc._city_goal == 0, "%s returns home" % npc.name)
	_expect(professions.size() >= 6 and work_rounds == 5, "Independent occupations and rounds")
	_expect(sleeping > 0 and sleeping < residents.size(), "Existing distance tiers activate locally")

	# Hold the clock and assign a daytime promenade to every route. No warps, fake physics,
	# simplified district, disabled collision or NPC replacements: measure their actual steps.
	city.clock.set_process(false)
	var before := {}
	var previous := {}
	var max_step := 0.0
	var ground_misses := {}
	for npc: Citizen in residents:
		npc.activity_radius = 0.0
		npc.set_city_goal(-1, 1.0, 0.0)
		previous[npc] = npc.global_position
		before[npc] = 0.0
	for frame in 60 * 32:
		await physics_frame
		for npc: Citizen in residents:
			var delta: Vector3 = npc.global_position - previous[npc]
			var horizontal := Vector2(delta.x, delta.z).length()
			before[npc] += horizontal
			max_step = maxf(max_step, horizontal)
			previous[npc] = npc.global_position
			if not npc.is_on_floor():
				ground_misses[npc] = int(ground_misses.get(npc, 0)) + 1
	var total := 0.0
	for npc: Citizen in residents:
		total += float(before[npc])
		_expect(before[npc] >= 7.0 and int(ground_misses.get(npc, 0)) < 12,
				"%s walked %.2f m; airborne frames %d" % [npc.name, before[npc], ground_misses.get(npc, 0)])
	_expect(max_step < 0.09, "No hidden recovery teleports (max per tick %.3f m)" % max_step)
	print("ALLEY ROUNDS: %d people, %d professions, %d mobile trades, %.1f m of routes, %d asleep at spawn; %.1f m walked in 32 s; max step %.3f m; %d failures"
			% [residents.size(), professions.size(), work_rounds, route_length, sleeping, total, max_step, failures])
	quit(int(failures != 0))


func _expect(condition: bool, message: String) -> void:
	if not condition:
		printerr(message)
		failures += 1
