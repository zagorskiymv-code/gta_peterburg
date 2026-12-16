extends SceneTree

## godot --headless --path . --fixed-fps 60 --script res://scripts/tools/test_region_1899.gd
const Victoria = preload("res://scenes/vehicles/benz_victoria.tscn")
var failures := 0
var region: Node3D
var approach: Node3D
var space: PhysicsDirectSpaceState3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	change_scene_to_file("res://scenes/world/petersburg_district.tscn")
	await scene_changed
	await physics_frame
	await physics_frame
	region = current_scene.get_node("Region1899")
	approach = current_scene.get_node("BirmenburgApproach")
	space = region.get_world_3d().direct_space_state
	var forest := []
	for x in range(0,321,2):
		forest.append(Vector2(201+x,-27+approach.bend(x)))
	forest.append(Vector2(607,-27))
	_strip(forest,true)
	var turn: float = region.CROSSROAD
	_strip([Vector2(turn,-218),Vector2(turn,-114)])
	_strip([Vector2(turn,-114),Vector2(turn,78)],true)
	_strip([Vector2(turn,78),Vector2(turn,162)])
	for center: Vector2 in region.PARISHES:
		_strip([center-Vector2.RIGHT*31,center+Vector2.RIGHT*31])
	_check_country_seams()
	_strip([Vector2(170,-251.4)]+region.NORTH+[Vector2(607,-71),Vector2(607,-27)])
	_strip([Vector2(71,81)]+region.SOUTH+[Vector2(607,-27)])
	for z in [-71,-27]:
		_strip([Vector2(733,z),Vector2(930,z)])
	for x in [71,155,239]:
		_strip([Vector2(x,212),Vector2(x,250)])
	# Only suspend traffic and simulation after all static physics objects are ready.
	for node in current_scene.find_children("*","Node",true,false):
		node.set_physics_process(false)
		node.set_process(false)
	var car := Victoria.instantiate()
	root.add_child(car)
	for person in get_nodes_in_group(&"street_citizens"):
		car.add_collision_exception_with(person)
	for line in [[turn,-122,turn,-104],[turn,68,turn,88],[turn,-29,turn,1],
			[71,81,71,102],[191,-251.4,214,-251.4],[515,-27,593,-27],
			[575,-71,600,-71],[607,75,607,51],[155,212,155,248],[489,137,518,137],
			[756,-27,841,-27],[756,-71,841,-71]]:
		var a := Vector2(line[0],line[1])
		var b := Vector2(line[2],line[3])
		await _drive(car,a,b)
		await _drive(car,b,a)
	car.free()
	print("REGION 1899: %d failures" % failures)
	quit(int(failures>0))


func _check_country_seams() -> void:
	# Probe both sides of each former gap, allowing for trees above the floor.
	for x in range(203,521,3):
		for z in [-114.1,-113.9,-102.0,56.0,77.9,78.1]:
			var p := Vector3(x+.03,0,z)
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p+Vector3.UP*30,p-Vector3.UP,1))
			if hit.is_empty():
				failures += 1
				printerr("Missing country ground ",p)
				return


func _strip(route: Array, forest := false) -> void:
	for offset in [-1.4,0.0,1.4]:
		var last := INF
		for i in range(1,route.size()):
			var a: Vector2 = route[i-1]
			var b: Vector2 = route[i]
			for j in range(ceili(a.distance_to(b)*2)+1):
				var p: Vector2 = a.move_toward(b,j*.5)+a.direction_to(b).orthogonal()*offset
				var grade: float = region._height(p.x,p.y)
				if forest:
					grade = approach._height(p.x-201,p.y+27) if p.x<521 else region.town_grade(p.x-521,p.y+27)
				var pos := Vector3(p.x+.012,grade,p.y+.007)
				var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(pos+Vector3.UP*2,pos-Vector3.UP,1))
				if hit.is_empty() or absf(hit.position.y-grade)>.3 or (is_finite(last) and absf(hit.position.y-last)>.19):
					failures += 1
					print("Road discontinuity ",p," grade ",grade," last ",last," hit ",hit.get("position"))
					return
				last = hit.position.y
	print("Clear road ",route.front()," to ",route.back())


func _drive(car: CharacterBody3D,a: Vector2,b: Vector2) -> void:
	var start := Vector3(a.x,region._height(a.x,a.y)+.16,a.y)
	if a.x==515:
		start.y = approach._height(314,0)+.16
	var direction := Vector3(b.x-a.x,0,b.y-a.y).normalized()
	car.reset_drive(Transform3D(Basis.looking_at(direction),start))
	for tick in 20:
		await physics_frame
	car.set_drive_input(1,0,false)
	for tick in 1500:
		await physics_frame
		if (car.global_position-start).dot(direction)>=a.distance_to(b) and car.is_on_floor():
			return
	failures += 1
	print("Blocked ",a," to ",b," at ",car.global_position)
