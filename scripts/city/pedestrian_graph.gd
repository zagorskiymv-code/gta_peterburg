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
	# The point set is fixed through this pass. Neighbours are identical for
	# every point in a given cell, but obstruction checks must stay live.
	var neighbourhoods: Dictionary[Vector2i, PackedInt64Array] = {}
	for a in ids:
		var start := graph.get_point_position(a)
		var cell := _cell(start)
		if not neighbourhoods.has(cell):
			neighbourhoods[cell] = _nearby_ids(cell, 1)
		for b in neighbourhoods[cell]:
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


func _nearby_ids(center: Vector2i, radius: int) -> PackedInt64Array:
	var candidates := PackedInt64Array()
	for x in range(-radius, radius + 1):
		for z in range(-radius, radius + 1):
			var cell := center + Vector2i(x, z)
			if _cells.has(cell):
				candidates.append_array(_cells[cell])
	candidates.sort()
	return candidates


func _reachable_point(point: Vector3) -> int:
	# A short, clear nearest connection wins regardless of ID. Test that first
	# instead of probing every successively closer candidate. Ties still go to
	# the lower ID; retain the ordered scan if the closest route is obstructed.
	var candidates := _nearby_ids(_cell(point), 2)
	var nearest := -1
	var closest := 9.0 * 9.0
	for id in candidates:
		var gap := point.distance_squared_to(graph.get_point_position(id))
		if gap < closest:
			closest = gap
			nearest = id
	if nearest < 0 or _clear(point, graph.get_point_position(nearest)):
		return nearest
	var result := -1
	closest = 9.0 * 9.0
	for id in candidates:
		var vertex := graph.get_point_position(id)
		var gap := point.distance_squared_to(vertex)
		if gap < closest and id != nearest and _clear(point, vertex):
			result = id
			closest = gap
	return result


func _clear(from: Vector3, to: Vector3) -> bool:
	var steps := maxi(1, ceili(from.distance_to(to) / 0.45))
	# An exact vertex query has the same support sample at both ends.
	for index in (1 if from == to else steps + 1):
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

# Live court spines opt in *after* the old network is built. Never all-pairs
# connect the new interiors. Every edge is walked by the same capsule/ground
# probe as the original graph; a parallel lane behind masonry will not join.
var court_anchors: Dictionary = {}
var _court_nodes := {}
var court_edges := 0

func attach_courts(courts: Array, entrances: Dictionary, space: PhysicsDirectSpaceState3D) -> void:
	_space=space
	for c:Dictionary in courts:
		var anchor:={"nodes":PackedInt64Array(),"doors":{},"gates":PackedInt64Array()}
		var y:=float(c.grade);var inner:=PackedInt64Array()
		for gate:Dictionary in c.gates:
			var inside:Vector2=gate.inner;var outside:Vector2=gate.outer
			var entry:=_court_line(PackedVector2Array([outside+inside.direction_to(outside)*.70,outside,inside]),y,anchor)
			if not entry.is_empty():
				anchor.gates.append(entry[0]);inner.append(entry[-1]);_join_local(entry[0],3)
		var spine:=PackedInt64Array()
		for line:PackedVector2Array in c.get("walk_edges",[c.links]):spine.append_array(_court_line(line,y,anchor))
		if spine.is_empty():continue
		for id in inner:
			_join_from(id,spine,2)
		for door:String in c.door_ids:
			var p:Vector3=entrances[StringName(door)]
			var id:=_court_point(p)
			if id<0:continue
			if _join_from(id,spine,1):anchor.doors[StringName(door)]=id;anchor.nodes.append(id)
		court_anchors[c.id]=anchor
	_space=null

func _court_line(points:PackedVector2Array,y:float,anchor:Dictionary)->PackedInt64Array:
	var ids:=PackedInt64Array();var last:=-1
	for i in points.size():
		var a:=points[maxi(i-1,0)];var b:=points[i]
		var n:=maxi(1,ceili(a.distance_to(b)/4.3))
		for j in range(1,n+1):
			var p:=a.lerp(b,float(j)/n);var id:=_court_point(Vector3(p.x,y,p.y))
			if id>=0:
				if last>=0 and last!=id and not graph.are_points_connected(last,id) and _clear(graph.get_point_position(last),graph.get_point_position(id)):
					graph.connect_points(last,id);court_edges+=1
				if ids.is_empty() or ids[-1]!=id:ids.append(id);anchor.nodes.append(id)
			last=id # rejected samples never bridge across a gap
	return ids

func _court_point(p:Vector3)->int:
	var key:=Vector3i((p*30.0).round())
	if _court_nodes.has(key):return _court_nodes[key]
	if not _clear(p,p):_court_nodes[key]=-1;return -1
	var id:=graph.get_available_point_id();graph.add_point(id,p);_court_nodes[key]=id
	var cell:=_cell(p);var members:PackedInt64Array=_cells.get(cell,PackedInt64Array());members.append(id);_cells[cell]=members
	return id

func _join_local(id:int,limit:int)->void:
	var result:=PackedInt64Array();var cell:=_cell(graph.get_point_position(id))
	for x in range(-1,2):
		for z in range(-1,2):result.append_array(_cells.get(cell+Vector2i(x,z),PackedInt64Array()))
	_join_from(id,result,limit,LINK_REACH)

func _join_from(id:int,others:PackedInt64Array,limit:int,max_gap:=20.0)->bool:
	var p:=graph.get_point_position(id);var sorted:=Array(others)
	sorted.sort_custom(func(a:int,b:int)->bool:return p.distance_squared_to(graph.get_point_position(a))<p.distance_squared_to(graph.get_point_position(b)))
	var count:=0
	for other:int in sorted:
		if id==other or graph.are_points_connected(id,other):continue
		var end:=graph.get_point_position(other)
		if p.distance_squared_to(end)>max_gap*max_gap:break
		if _clear(p,end):graph.connect_points(id,other);count+=1;court_edges+=1
		if count>=limit:break
	return count>0

func clear_footpath(a:Vector3,b:Vector3,space:PhysicsDirectSpaceState3D)->bool:
	_space=space;var ok:=_clear(a,b);_space=null;return ok
