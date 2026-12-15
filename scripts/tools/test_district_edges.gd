extends SceneTree

## godot --headless --path . --fixed-fps 60 --script res://scripts/tools/test_district_edges.gd

const RouteLinks = preload("res://scripts/world/district_route_links.gd")
const PlayerController = preload("res://scripts/player/player_controller.gd")

var failures := 0
var space: PhysicsDirectSpaceState3D
var player: CharacterBody3D


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/world_scene"))
	await scene_changed
	await physics_frame
	var district := current_scene as Node3D
	space = district.get_world_3d().direct_space_state
	player = district.get_node("PlayerSpawn/Player")
	var edges := district.get_node("DistrictEdges")
	_sweep(edges.get_node("East"), -289.8, -255.45, 1.0, 2.0)
	_sweep(edges.get_node("East"), -247.35, -32.05, 1.0, 2.0)
	for z: float in [-254.5, -252.5, -250.5, -248.5]:
		_expect(_ray(Vector3(88,1,z),Vector3(92,1,z)).is_empty(), "Open Millionnaya passage at %s" % z)
		for i in 25:
			_expect(not _floor_at(Vector3(87+i*0.25,0,z)).is_empty(), "Supported Millionnaya threshold")
	_sweep(edges.get_node("East"), -21.95, 89.8, 1.0, 2.0)
	_sweep(edges.get_node("North"), -89.8, -43.1, 1.0, 2.0)
	_sweep(edges.get_node("North"), -34.9, 13.9, 1.0, 2.0)
	_sweep(edges.get_node("North"), 26.1, 89.8, 1.0, 2.0)
	_sweep(edges.get_node("South"), -89.8, 23.80, -1.0, 1.0)
	_sweep(edges.get_node("South"), 29.2, 47.9, -1.0, 1.0)
	_sweep(edges.get_node("South"), 62.1, 67.45, -1.0, 2.0)
	_sweep(edges.get_node("South"), 74.55, 89.8, -1.0, 2.0)
	# In this +90°-rotated frame local +Z points east, onto the quay.
	var access := -RouteLinks.WATER_STEPS_Z
	var half_width := RouteLinks.WATER_STEPS_HALF_WIDTH
	_sweep(edges.get_node("WestQuay"), -89.8, access - half_width - 0.04, 1.0, 1.0)
	_sweep(edges.get_node("WestQuay"), access + half_width + 0.04, 93.8, 1.0, 1.0)
	_expect(not _ray(Vector3(-96.9, -1.12, RouteLinks.WATER_STEPS_Z),
			Vector3(-98.2, -1.12, RouteLinks.WATER_STEPS_Z)).is_empty(), "Neva stair landing retains its water guard")
	_sweep(edges.get_node("WestQuay"), 226.85, 289.8, 1.0, 1.0)

	_expect(_floor_at(Vector3(-90.20, 0, -71)).is_empty(),
			"Water side of the west quay remains open, not paved to satisfy the edge sweep")

	# Sample the full usable width of the island bridge at both approaches.
	for x in [24.25, 25.5, 26.5, 28.75]:
		var previous := 0.0
		for i in 40:
			var at := Vector3(x, 0, 86.8 + i * 0.30)
			var hit := _floor_at(at)
			_expect(not hit.is_empty(), "New Holland deck gap at %s" % at)
			if not hit.is_empty():
				_expect(absf(hit.position.y - previous) <= 0.12, "New Holland deck step at %s" % at)
				previous = hit.position.y
	# Every dry road approach has a floor up to its visible gate or quay.
	for from: Vector3 in [Vector3(0,0,75.5),
			Vector3(64,0,84), Vector3(-52.5,0,85), Vector3(10,0,-285)]:
		var outward := Vector3.RIGHT if from.x > 80 else Vector3.BACK
		if from.x < -70:
			outward = Vector3.LEFT
		elif from.z < -280:
			outward = Vector3.FORWARD
		_approach(from, outward)

	for side: float in [-1.0, 1.0]:
		_approach(Vector3(-77, 0, RouteLinks.WATER_STEPS_Z + side * RouteLinks.STAIR_BOLLARD_OFFSET), Vector3.LEFT)

	await _walk(Vector3(0,0.12,79), Vector3.BACK, 89.26, true)
	await _walk(Vector3(82,0.12,-251.4), Vector3.RIGHT, 105.0, false)
	await _walk(Vector3(82,0.12,-27), Vector3.RIGHT, 130.0, false)
	# The former eastern wall opens onto the Birmenburg road.
	await _walk(Vector3(192,0.12,-27), Vector3.RIGHT, 209.0, false)
	for z in [-32.5,-21.5]:
		_expect(not _ray(Vector3(198,1,z),Vector3(202,1,z)).is_empty(), "Eastern wall return at %s" % z)
	await _walk(Vector3(-39,0.12,-283), Vector3.FORWARD, 298.0, false)
	await _walk(Vector3(20,0.12,-283), Vector3.FORWARD, 298.0, false)
	await _walk(Vector3(197,0.12,-283), Vector3.FORWARD, 298.0, false)
	await _walk(Vector3(71,0.12,84), Vector3.BACK, 98.0, false)
	await _walk(Vector3(26.5,0.12,86), Vector3.BACK, 98.0, false)
	print("DISTRICT EDGES: %d failures" % failures)
	quit(int(failures > 0))


func _sweep(edge: Node3D, start: float, end: float, inside: float, height: float) -> void:
	var samples := ceili((end - start) / 0.25)
	for index in samples + 1:
		var x := lerpf(start, end, float(index) / samples)
		var inner := edge.to_global(Vector3(x, height, inside * 0.56))
		var outer := edge.to_global(Vector3(x, height, -inside * 0.50))
		_expect(not _ray(inner, outer).is_empty(), "%s: barrier gap at %.2f" % [edge.name, x])
		_expect(not _floor_at(edge.to_global(Vector3(x, 0, inside * 0.42))).is_empty(),
				"%s: ground gap at %.2f" % [edge.name, x])


func _approach(from: Vector3, outward: Vector3) -> void:
	for i in 70:
		var at := from + outward * (i * 0.25)
		var next := at + outward * 0.26
		if not _ray(at + Vector3.UP * 0.6, next + Vector3.UP * 0.6).is_empty():
			return
		_expect(not _floor_at(at).is_empty(), "Unsupported street at %s" % at)
	_expect(false, "Road has no visible stopping point from %s" % from)


func _floor_at(at: Vector3) -> Dictionary:
	return _ray(at + Vector3.UP * 0.22, at - Vector3.UP * 0.22)


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1, [player.get_rid()]))


func _walk(from: Vector3, direction: Vector3, limit: float, closed: bool) -> void:
	player.global_position = from
	player.velocity = Vector3.ZERO
	player.camera_yaw = atan2(-direction.x, -direction.z)
	player._update_camera_pivot()
	for i in 8:
		await physics_frame
	Input.action_press("move_forward")
	Input.action_press("sprint")
	# Allow enough time to reach the barrier or cross the sampled boundary at human sprint speed.
	var travel := limit - from.dot(direction)
	var frames := ceili((travel / PlayerController.SPRINT_SPEED + 1.0) * Engine.physics_ticks_per_second)
	for i in frames:
		if closed and i == 15:
			Input.action_press("jump")
		elif closed and i == 28:
			Input.action_release("jump")
		await physics_frame
	Input.action_release("move_forward")
	Input.action_release("sprint")
	var progress := player.global_position.dot(direction)
	_expect(player.is_on_floor() and not player.is_dead, "Player stays grounded from %s" % from)
	_expect(progress <= limit and progress > limit - 0.8 if closed else progress > limit,
			"Player at %s from %s" % [player.global_position, from])


func _expect(condition: bool, message: String) -> void:
	if not condition:
		printerr(message)
		failures += 1
