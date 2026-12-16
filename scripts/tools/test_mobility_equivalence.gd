extends SceneTree

## godot --headless --fixed-fps 60 --path . --script res://scripts/tools/test_mobility_equivalence.gd
const Paths = preload("res://scripts/city/pedestrian_graph.gd")
const Schedule = preload("res://scripts/city/citizen_schedule.gd")
const Agent = preload("res://scripts/systems/traffic_agent.gd")
const Traffic = preload("res://scripts/systems/district_traffic.gd")
const Geometry = preload("res://scripts/world/district_geometry.gd")
const SLOTS := [300, 480, 720, 900, 1140, 1380]
var failures := 0
var sweeps := 0
var blocked := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_schedule()
	var road := Traffic.new()
	root.add_child(road)
	Geometry.collider(road, "Road", Vector3(0, -0.05, 0), Vector3(80, 0.1, 80))
	await physics_frame
	await _walking(road)
	await _traffic(road)
	print("MOBILITY EQUIVALENCE: %d sweeps, %d obstructed, %d failures" % [sweeps, blocked, failures])
	quit(int(failures != 0))


func _check(ok: bool, message: String) -> void:
	if not ok:
		if failures < 6:
			printerr(message)
		failures += 1


func _schedule() -> void:
	var timetable := Schedule.new()
	timetable.goals = PackedInt32Array([0, 1, 2, 3, 4, 5])
	for shift: int in [-20, 0, 20]:
		for minute in 1440:
			var t := posmod(minute + shift, 1440)
			var expected := 5
			for k in 5:
				if SLOTS[k] <= t and t < SLOTS[k + 1]:
					expected = k
			_check(timetable.goal_at(minute, shift, false) == expected, "Changed dry timetable")
			var wet := Schedule.Goal.SHELTER if expected == Schedule.Goal.WALK else expected
			_check(timetable.goal_at(minute, shift, true) == wet, "Changed shelter transition")
	timetable.rainy_walk = true
	_check(timetable.goal_at(912, -12, true) == Schedule.Goal.WALK, "Rainy walk override")


func _walking(road: Traffic) -> void:
	var paths := Paths.new()
	var space := road.get_world_3d().direct_space_state
	var points := PackedVector3Array([Vector3(-2, 0, 0), Vector3(2, 0, 0)])
	paths.build([], space, points)
	var route := paths.route(Vector3.ZERO, points[1], space)
	_check(route == points, "Equal-distance tie must select the smaller graph ID")
	var wall := Geometry.collider(road, "Wall", Vector3(-1, 1, 0), Vector3(0.16, 2, 3))
	await physics_frame
	route = paths.route(Vector3(-0.10, 0, 0), points[1], space)
	_check(route == PackedVector3Array([points[1]]), "Blocked nearest endpoint must not mask the next one")
	_check(not paths.clear_footpath(points[0], points[1], space), "Stale survey across a new wall")
	wall.queue_free()
	await physics_frame
	_check(paths.clear_footpath(points[0], points[1], space), "Stale survey after wall removal")


func _traffic(road: Traffic) -> void:
	var lane := road._build_path("Lane", PackedVector3Array([Vector3.ZERO, Vector3(0, 0, -30)]))
	var corner := road._build_path("Turn", PackedVector3Array([Vector3.ZERO, Vector3(0, 0, -7), Vector3(7, 0, -9)]))
	var obstacle := Geometry.collider(road, "ThinObstacle", Vector3(14, 0.6, -9), Vector3(0.05, 0.25, 0.01))
	for kind in [Agent.Profile.AUTOMOBILE, Agent.Profile.CARRIAGE, Agent.Profile.BICYCLE]:
		var agent := Agent.new()
		road.add_child(agent)
		agent.setup(lane, kind, 3.0)
		agent.set_physics_process(false)
		await physics_frame
		_check(agent._empty_corridor(7.2, agent._pose_at(agent.progress)), "No clear straight corridor")
		# A stopped car beyond a short stopping distance must not force a
		# segmented sweep. The same obstruction must block a longer proof
		# and the short proof must work again without a stale query size.
		obstacle.collision_layer = 1
		obstacle.global_position = Vector3(0, 0.6, -agent.progress - 7.0)
		await physics_frame
		var origin := agent._pose_at(agent.progress)
		_check(agent._empty_corridor(2.14, origin), "Obstacle seen beyond the short horizon")
		_check(not agent._empty_corridor(8.9, origin), "New obstruction missed in a longer horizon")
		_check(agent._empty_corridor(2.14, origin), "Long query extent retained on a short sweep")
		_compare(agent, 2.14)
		_compare(agent, 8.9)
		obstacle.global_position = Vector3(14, 0.6, -9)
		await physics_frame
		agent.lane = corner
		_check(not agent._empty_corridor(7.2, agent._pose_at(agent.progress)), "Bend must use full sweep")
		_compare(agent, 7.2)
		agent.lane = lane
		# Same body enters/leaves the lane. Exercise all four masks, near-field,
		# thin obstructions, margin grazing and false positives beyond the horizon.
		for mask: int in [1, 2, 4, 8]:
			obstacle.collision_layer = mask
			for x: float in [0.0, agent._shape.size.x * 0.5 + 0.04, -0.95, 1.30]:
				for z: float in [0.0, 2.08, 3.85, 6.72, 10.2]:
					obstacle.global_position = Vector3(x, 0.6, -agent.progress - z)
					await physics_frame
					for horizon: float in [0.9, 1.8, 2.14, 4.5, 7.2, 9.0, 9.01]:
						_compare(agent, horizon)
		obstacle.global_position = Vector3(14, 0.60, -9)
		agent.queue_free()
		await physics_frame
	_check(blocked > 100, "Fixture did not encounter enough real obstructions")


func _compare(agent: Agent, horizon: float) -> void:
	var start := agent._pose_at(agent.progress)
	var actual := agent._clear_distance(horizon, start)
	# Original 0.9 m segmented trace with a fresh start-overlap and cast at every knot.
	var checked := 0.0
	var expected := horizon
	while checked < horizon:
		var next := minf(checked + 0.9, horizon)
		var finish := agent._pose_at(agent.progress + next)
		var fraction := agent._free_step(start, finish, agent._shift_length > 0.0)
		if fraction < 1.0:
			expected = lerpf(checked, next, fraction)
			blocked += 1
			break
		checked = next
		start = finish
	sweeps += 1
	_check(actual == expected, "Sweep %d changed: %.8f versus %.8f" % [sweeps, actual, expected])
