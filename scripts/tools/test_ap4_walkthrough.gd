extends SceneTree
## Each trip starts just outside a measured parcel opening. The real hero walks from
## there to the selected yard and BACK, with actual world collisions, no mid-trip
## warps, jumps or collision disabling for walls/ground. Transient road users are
## deliberately excluded from this test of permanent street access.
const Player = preload("res://scripts/player/player_controller.gd")
var hero: Player
var failures := 0
var completed := 0
var total := 0
var traversed := 0.0

func _initialize() -> void: _run.call_deferred()

static func _add(g: AStar2D, keys: Dictionary, p: Vector2) -> int:
	var key := Vector2i(roundi(p.x*1000),roundi(p.y*1000))
	if keys.has(key): return keys[key]
	var n := g.get_available_point_id()
	g.add_point(n,p); keys[key]=n
	return n

static func _edge(g: AStar2D,keys: Dictionary,a: Vector2,b: Vector2) -> void:
	var i := _add(g,keys,a); var j := _add(g,keys,b)
	if i!=j and not g.are_points_connected(i,j): g.connect_points(i,j)

func _run() -> void:
	change_scene_to_file("res://scenes/world/petersburg_district.tscn")
	await scene_changed
	for i in 3: await physics_frame
	hero = current_scene.get_node("PlayerSpawn/Player") as Player
	hero.set_physics_process(false); hero.collision_mask=1
	var subset := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--block="): subset=arg.trim_prefix("--block=")
	for block: Node3D in get_nodes_in_group(&"ap4_city_block"):
		if not current_scene.is_ancestor_of(block) or (subset!="" and String(block.name)!=subset): continue
		var graph := AStar2D.new(); var keys := {}; var starts := PackedInt64Array(); var street_ports := {}
		var rows: Array=block.get_meta(&"ap4_courts")
		for r: Dictionary in rows:
			for walk: PackedVector2Array in r.walk_edges:
				for i in range(1,walk.size()): _edge(graph,keys,walk[i-1],walk[i])
			for gate: Dictionary in r.gates:
				var a: Vector2=gate.outer; var b: Vector2=gate.inner
				_edge(graph,keys,a,b)
				if gate.external:
					var threshold := a+(a-b).normalized()*0.55
					_edge(graph,keys,threshold,a)
					starts.append(_add(graph,keys,threshold))
					street_ports[String(gate.id).get_file()] = _add(graph,keys,threshold)
		for r: Dictionary in rows:
			total+=1
			var target := _add(graph,keys,r.walk_point)
			var route := PackedVector2Array()
			for start in starts:
				var path := graph.get_point_path(start,target)
				if path.size()>1 and (route.is_empty() or path.size()<route.size()): route=path
			if route.is_empty():
				failures+=1;printerr("NO STREET PATH: ",r.id);continue
			hero.global_position=Vector3(route[0].x,float(r.grade)+0.13,route[0].y)
			hero.velocity=Vector3.ZERO
			for i in 16:
				await physics_frame
				hero._physics_process(1.0/Engine.physics_ticks_per_second)
			var trip := route.duplicate()
			for i in range(route.size()-2,-1,-1): trip.append(route[i])
			var ok := await _walk(trip)
			if not ok:
				failures+=1;printerr("HERO BLOCKED ",r.id," at ",hero.global_position)
			else: completed+=1
		# Two physically different public streets through four real cells, without
		# teleporting between courts. Individual nearest-gate round trips alone
		# would not establish this cross-district connection.
		if block.name==&"NevaHexagonalCourt":
			if not street_ports.has("CrossStreet") or not street_ports.has("MerchantCourtCrossStreet"):
				printerr("FOUR-COURT ROUTE: missing real public endpoints: ",street_ports.keys()); failures+=1
			else:
				var path := graph.get_point_path(street_ports.CrossStreet,street_ports.MerchantCourtCrossStreet)
				var first: Vector2 = path[0]
				hero.global_position=Vector3(first.x,rows[0].grade+0.13,first.y);hero.velocity=Vector3.ZERO
				for f in 16:
					await physics_frame
					hero._physics_process(1.0/Engine.physics_ticks_per_second)
				var pass_through := await _walk(path)
				print("FOUR-COURT PUBLIC ROUTE: ",path.size()," measured waypoints; endpoint ",hero.global_position,"; passed=",pass_through)
				if not pass_through: failures+=1
	print("AP4 HERO ROUND TRIPS: %d / %d courts; %.1f m measured; %d failures"%[completed,total,traversed,failures])
	quit(int(failures>0 or total==0))

func _walk(points: PackedVector2Array) -> bool:
	for i in range(1,points.size()):
		var p := points[i]
		var distance := Vector2(hero.global_position.x,hero.global_position.z).distance_to(p)
		var arrived := false
		Input.action_press(&"move_forward")
		for tick in ceili(90+distance*55):
			var pos := hero.global_position
			var d := p-Vector2(pos.x,pos.z)
			if d.length()<0.25: arrived=true;break
			hero.camera_yaw=atan2(-d.x,-d.y)
			hero.character_visual.global_rotation.y=hero.camera_yaw
			await physics_frame
			hero._physics_process(1.0/Engine.physics_ticks_per_second)
			traversed+=hero.global_position.distance_to(pos)
			if hero.global_position.y < -0.5: break
		Input.action_release(&"move_forward")
		if not arrived: return false
	return hero.is_on_floor()
