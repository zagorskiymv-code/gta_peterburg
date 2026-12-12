extends SceneTree
## Physics and topology of the actual street -> arc -> court -> connected court
## network. 19 legacy ring mouths are still covered by test_courtyard_world_audit.
const Guard := preload("res://scripts/world/protected_zones.gd")
const P := preload("res://scripts/world/courtyard_partition.gd")
var failures := 0
var checks := 0
var physics: PhysicsDirectSpaceState3D
var omit: Array[RID]=[]
var person := CapsuleShape3D.new()

func _initialize() -> void: _run.call_deferred()

func _check(ok: bool, label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		printerr("CADASTRE FAIL ",label)

func _clear(a: Vector2,b: Vector2, grade: float, title: String) -> void:
	var steps:=maxi(1,ceili(a.distance_to(b)/0.70))
	for i in steps+1:
		var v:=a.lerp(b,float(i)/steps)
		var pos:=Vector3(v.x,grade,v.y)
		var floor_hit:=physics.intersect_ray(PhysicsRayQueryParameters3D.create(pos+Vector3.UP*0.55,pos-Vector3.UP*0.6,1,omit))
		_check(not floor_hit.is_empty() and floor_hit.normal.y>0.75,title+" unsupported "+str(v)+(" (no support)" if floor_hit.is_empty() else " normal="+str(floor_hit.normal)+" "+str(floor_hit.collider.get_path())))
		if floor_hit.is_empty(): continue
		var q:=PhysicsShapeQueryParameters3D.new()
		q.shape=person
		q.transform.origin=floor_hit.position+Vector3.UP*0.90
		q.collision_mask=1
		q.exclude=omit
		var h:=physics.intersect_shape(q,1)
		_check(h.is_empty(),title+" obstruction "+str(v)+(" "+str(h[0].collider.get_path()) if not h.is_empty() else ""))

func _run() -> void:
	change_scene_to_file("res://scenes/world/petersburg_district.tscn")
	await scene_changed
	await physics_frame
	await physics_frame
	physics=(current_scene as Node3D).get_world_3d().direct_space_state
	for o: CollisionObject3D in current_scene.find_children("*","CollisionObject3D",true,false):
		if not o is StaticBody3D or o is AnimatableBody3D: omit.append(o.get_rid())
	person.height=1.65
	person.radius=0.28
	var party:=get_nodes_in_group(&"ap4_party_wall_returns")
	_check(party.size()==2,"two surveyed dead party-wall gaps, no built-over streets")
	for home:Node3D in party:
		var rec=home.get_meta(&"city_building")
		_check(not rec.has_main_entrance and current_scene.get_node("CityBuildingRegistry").find_building(home.get_meta(&"ap4_parent_house_id"))!=null,"real ancillary range retains parent dwelling")
	var blocks:=get_nodes_in_group(&"ap4_city_block")
	var kinds: Dictionary={}
	var gates: Dictionary={}
	var ids: Dictionary={}
	var multi:=0
	var returns:=0
	var triangle:=false
	var cross_street_chain:=false
	for block: Node3D in blocks:
		var rows: Array=block.get_meta(&"ap4_courts")
		var outer: PackedVector2Array=block.get_meta(&"ap4_parcel")
		_check(Guard.allows_polygon(outer),"%s outside protected zones"%block.name)
		if rows.size()>=2: multi+=1
		returns+=int(block.get_meta(&"ap4_inner_ranges",0))
		print("CADASTRE_BLOCK ",block.name," cells=",rows.size()," range=",block.get_meta(&"ap4_inner_ranges",0)," boundary=",outer)
		var cells_by_gate: Dictionary={}
		var starts: Array=[]
		var north_id:=""
		var south_id:=""
		for row: Dictionary in rows:
			var id:=String(row.id)
			_check(not ids.has(id),"unique "+id)
			ids[id]=true
			kinds[row.archetype]=true
			triangle=triangle or row.polygon.size()==3
			_check(P.area(row.polygon)>2.0 and Geometry2D.is_point_in_polygon(row.walk_point,row.polygon),"bounded usable floor "+id)
			var point:=Vector3(row.walk_point.x,row.grade,row.walk_point.y)
			_check(physics.intersect_ray(PhysicsRayQueryParameters3D.create(point+Vector3.UP*2,point+Vector3.UP*65,1,omit)).is_empty(),"open sky "+id)
			for g: Dictionary in row.gates:
				var members: Array=cells_by_gate.get(g.id,[])
				members.append(id)
				cells_by_gate[g.id]=members
				if g.external: starts.append(id)
				if g.id=="NevaHexagonalCourt/CrossStreet":north_id=id
				if g.id=="NevaHexagonalCourt/MerchantCourtCrossStreet":south_id=id
				if not gates.has(g.id):
					_check(g.width>=1.8,"width "+String(g.id))
					_clear(g.outer,g.inner,row.grade,g.id)
					gates[g.id]=true
			for path: PackedVector2Array in row.walk_edges:
				for i in range(1,path.size()): _clear(path[i-1],path[i],row.grade,id)
		if not north_id.is_empty() and not south_id.is_empty():
			var q: Array=[north_id]
			var levels: Dictionary={north_id:0}
			while not q.is_empty():
				var next_id:String=q.pop_front()
				for members:Array in cells_by_gate.values():
					if not next_id in members: continue
					for m in members:
						if not levels.has(m):
							levels[m]=int(levels[next_id])+1
							q.append(m)
			cross_street_chain=int(levels.get(south_id,-1))>=3
		var visited: Dictionary={}
		while not starts.is_empty():
			var id:String=starts.pop_back()
			if visited.has(id):continue
			visited[id]=true
			for members: Array in cells_by_gate.values():
				if id in members:
					for k in members:
						if not visited.has(k):starts.append(k)
		_check(visited.size()==rows.size(),"all courts connected to street "+String(block.name))
	_check(blocks.size()>=16,"districts actually reconstructed")
	_check(multi>=3 and returns>=5,"several real divided estates")
	_check(triangle,"walkable triangular yard at skewed return")
	_check(cross_street_chain,"four consecutive physical courts between two different public streets")
	for kind in ["narrow_well","large_rectangular","trapezoid","irregular","through","linked","service","merchant","artisan","garden","winged","intimate"]:
		_check(kinds.has(StringName(kind)),"live archetype "+kind)
	print("AP4 CADASTRE blocks=",blocks.size()," courts=",ids.size()," portals=",gates.size()," compound=",multi," cross_wings=",returns," archetypes=",kinds," checks=",checks," failures=",failures)
	quit(int(failures>0))
