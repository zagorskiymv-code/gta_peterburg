extends RefCounted

const Citizen = preload("res://scripts/npc/citizen_npc.gd")
const LINK_REACH := 6.5

var graph := AStar3D.new()
var _cells: Dictionary[Vector2i, PackedInt64Array] = {}
var _space: PhysicsDirectSpaceState3D
var _probe := PhysicsShapeQueryParameters3D.new()
var _floor := PhysicsRayQueryParameters3D.new()


func build(citizens: Array[Citizen], space: PhysicsDirectSpaceState3D,
		approaches := PackedVector3Array(), moving_bodies: Array[RID] = []) -> void:
	_space = space
	_probe.exclude = moving_bodies
	_floor.exclude = moving_bodies
	var shape := CapsuleShape3D.new()
	shape.height = 1.65
	shape.radius = 0.26
	_probe.shape = shape
	_probe.collision_mask = 1
	_floor.collision_mask = 1
	for npc in citizens:
		if not npc.route:
			continue
		var previous := -1
		for index in npc.city_route_size():
			var point := npc.city_route_point(index)
			var id := graph.get_available_point_id()
			graph.add_point(id, point)
			if previous >= 0:
				if _clear(graph.get_point_position(previous), point):
					graph.connect_points(previous, id)
			previous = id
	for point in approaches:
		if _clear(point, point):
			graph.add_point(graph.get_available_point_id(), point)
	_cells.clear()
	var ids := graph.get_point_ids()
	for id in ids:
		var cell := _cell(graph.get_point_position(id))
		var members: PackedInt64Array = _cells.get(cell, PackedInt64Array())
		members.append(id)
		_cells[cell] = members
	for a in ids:
		var start := graph.get_point_position(a)
		var cell := _cell(start)
		var candidates := PackedInt64Array()
		for x in range(-1, 2):
			for z in range(-1, 2):
				candidates.append_array(_cells.get(cell + Vector2i(x, z), PackedInt64Array()))
		candidates.sort()
		for b in candidates:
			if b <= a or graph.are_points_connected(a, b):
				continue
			var finish := graph.get_point_position(b)
			if start.distance_squared_to(finish) <= LINK_REACH * LINK_REACH and _clear(start, finish):
				graph.connect_points(a, b)
	_space = null


func _cell(point: Vector3) -> Vector2i:
	return Vector2i(floori(point.x / LINK_REACH), floori(point.z / LINK_REACH))


func route(from: Vector3, to: Vector3, space: PhysicsDirectSpaceState3D) -> PackedVector3Array:
	if graph.get_point_count() == 0:
		return PackedVector3Array()
	_space = space
	var start := _reachable_point(from)
	var finish := _reachable_point(to)
	var result := PackedVector3Array()
	if start >= 0 and finish >= 0:
		result = graph.get_point_path(start, finish)
	_space = null
	return result


func _reachable_point(point: Vector3) -> int:
	var result := -1
	var closest := 9.0 * 9.0
	var center := _cell(point)
	var candidates := PackedInt64Array()
	for x in range(-2, 3):
		for z in range(-2, 3):
			candidates.append_array(_cells.get(center + Vector2i(x, z), PackedInt64Array()))
	candidates.sort()
	for id in candidates:
		var vertex := graph.get_point_position(id)
		var gap := point.distance_squared_to(vertex)
		if gap < closest and _clear(point, vertex):
			result = id
			closest = gap
	return result


func _clear(from: Vector3, to: Vector3) -> bool:
	var steps := maxi(1, ceili(from.distance_to(to) / 0.45))
	for index in steps + 1:
		var sample := from.lerp(to, float(index) / steps)
		_floor.from = sample + Vector3.UP * 0.26
		_floor.to = sample - Vector3.UP * 0.23
		var ground := _space.intersect_ray(_floor)
		if ground.is_empty() or ground.normal.y < 0.68:
			return false
		_probe.transform.origin = ground.position + Vector3.UP * 0.88
		if not _space.intersect_shape(_probe, 1).is_empty():
			return false
	return true


func debug_mesh() -> ImmediateMesh:
	var mesh := ImmediateMesh.new()
	if graph.get_point_count() == 0:
		return mesh
	mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	for source in graph.get_point_ids():
		for target in graph.get_point_connections(source):
			if source >= target:
				continue
			mesh.surface_add_vertex(graph.get_point_position(source) + Vector3.UP * 0.13)
			mesh.surface_add_vertex(graph.get_point_position(target) + Vector3.UP * 0.13)
	mesh.surface_end()
	return mesh
