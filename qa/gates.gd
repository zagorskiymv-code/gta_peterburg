extends SceneTree
# temporary isolated QA against actual Jolt collision; no simulation override
var failure_count := 0
var checks := 0
var controls := 0
var space: PhysicsDirectSpaceState3D
var query := PhysicsShapeQueryParameters3D.new()
var omit: Array[RID] = []

func _initialize() -> void:
	_run.call_deferred()

func _at(p: Vector3, name: String, expect_wall := false) -> void:
	checks += 1
	p.y = 1.18
	query.transform = Transform3D(Basis.IDENTITY,p)
	var wall := space.intersect_shape(query,1)
	var floor_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p,p-Vector3.UP*1.6,1,omit))
	if expect_wall:
		controls += 1
	if wall.is_empty()==expect_wall or floor_hit.is_empty() or absf(floor_hit.position.y)>.2:
		failure_count += 1
		if failure_count < 10:
			prints("OBSTACLE",name,p,wall,floor_hit)

func _run() -> void:
	change_scene_to_file("res://scenes/world/petersburg_district.tscn")
	await scene_changed
	for tick in 9:
		await physics_frame
	var city := current_scene.get_node("Capital1899")
	var player := current_scene.get_node("PlayerSpawn/Player") as CharacterBody3D
	space = player.get_world_3d().direct_space_state
	omit.append(player.get_rid())
	for npc in get_nodes_in_group(&"street_citizens"):
		omit.append(npc.get_rid())
	for agent in current_scene.find_children("*","AnimatableBody3D",true,false):
		omit.append(agent.get_rid())
	query.shape = player.get_node("CollisionShape3D").shape
	print("Player capsule ",query.shape.radius," x ",query.shape.height)
	query.exclude = omit
	query.collision_mask = 1
	var center: Vector2 = city.DESTINATIONS["Гостиный двор"]
	var pose := Transform3D(Basis(Vector3.UP,PI-atan(3.0/13)),Vector3(center.x,0,center.y))
	print("Gostiny site ",center)
	for i in 14:
		for side in [-.36,0.,.36]:
			for j in 17:
				_at(pose*Vector3((i-6.5)*2.4+side,0,11.55+j*.25),"Gostiny cross")
	for j in 171:
		_at(pose*Vector3(j*.2-17.,0,12.79),"Gostiny gallery")
	print("Gallery checks ",checks," failures ",failure_count)
	for id in ["3170387","16774540"]:
		var data: Dictionary = city.AddressBook.data.sites[id]
		var ring := preload("res://scripts/world/isaac1899/frontages.gd").points(data.walls[0])
		var facing := Basis(Vector3.UP,data.get("quay_yaw",0.))*Vector3.RIGHT
		for i in ring.size():
			var a := ring[i-1]
			var b := ring[i]
			var edge := b-a
			var out := Vector3(edge.y,0,-edge.x).normalized()
			if (id=="3170387" and out.dot(facing)<.67) or (id=="16774540" and out.x<.9 and out.z>-.9):
				continue
			for r in [.74,1.05]:
				var mid := (a+b)*.5
				var p: Vector3 = Vector3(mid.x,0,mid.y)+out*r
				# At the tiny inward-facing return on the back of the Duma a
				# projected sample is in the next wall, not in the street.
				var q := Vector2(p.x,p.z)
				var wall := Geometry2D.is_point_in_polygon(q,ring)
				for k in ring.size():
					var near := Geometry2D.get_closest_point_to_segment(q,ring[k-1],ring[k])
					wall = wall or near.distance_to(q)<query.shape.radius
				_at(p,id,wall)
				if wall:
					_at(Vector3(p.x,0,-417.5+r),id+" behind inside corner")
	for z in [-610.,-587.]:
		for i in 40:
			_at(Vector3(-273,0,z)+Vector3.BACK.rotated(Vector3.UP,i*TAU/40.)*3.1,"Rostral")
	print("Expected wall controls: ",controls)
	if controls!=2:
		failure_count += 1
	print("R2 REAL CITY: ",checks," checks, ",failure_count," failures")
	quit(int(failure_count>0))
