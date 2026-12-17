extends SceneTree

## Exercise the stock hero on the old west seam, then test the new side names
## and the six-column portico against the actual 1899 campaign collision world.
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL ",label)


func _run() -> void:
	change_scene_to_file("res://scenes/world/petersburg_district.tscn")
	await scene_changed
	for tick in 8:
		await physics_frame
	var city := current_scene.get_node("Capital1899")
	var hud := current_scene.get_node("DistrictHUD")
	var hero := current_scene.get_node("PlayerSpawn/Player") as CharacterBody3D
	var book: Dictionary = city.map_directory()
	for title in ["8-я линия В.О.","9-я линия В.О.","10-я линия В.О.","11-я линия В.О.",
			"Большой проспект В.О.","Средний проспект В.О.","Малый проспект В.О."]:
		_check(book.has(title), "Missing map entry: "+title)
		if book.has(title):
			var pin: Vector2 = book[title]
			var found: String = hud._area_at(Vector3(pin.x,0,pin.y))
			_check(found==title, "Wrong side on %s: %s"%[title,found])
	var axis := Transform3D(Basis(Vector3.UP,atan(.4)),Vector3(-550,0,-501))
	var space := hero.get_world_3d().direct_space_state
	var omit: Array[RID] = [hero.get_rid()]
	for npc in get_nodes_in_group(&"street_citizens"):
		omit.append(npc.get_rid())
	var entrance := axis * Vector3(-22,0,-10.1)
	_check(city.front_doors.any(func(t: Transform3D): return t.origin.distance_to(entrance)<.02),
			"Press entrance faces Bolshoy")
	var hits := 0
	# All six shafts must stop a player, but the five bays between them
	# (including the central entrance) must lead through to the porch.
	for i in 11:
		var u := -22.0 + (i-5)*31.4/22.0
		var ray := PhysicsRayQueryParameters3D.create(axis*Vector3(u,1.3,-7.0),
				axis*Vector3(u,1.3,-9.6),1,omit)
		var stop := space.intersect_ray(ray)
		if not stop.is_empty():
			hits += 1
		_check((i%2==0)==(not stop.is_empty()), "Portico bay/shaft %d"%i)
	# Start on the old bank, face along the axis and walk past x=-525.
	# The former granite parapet used to span the whole width of this road.
	hero.respawn_at(axis * Vector3(28.7,.17,0))
	hero.camera_yaw = PI*.5 + atan(.4)
	for tick in 16:
		await physics_frame
	var start := hero.global_position
	Input.action_press(&"move_forward")
	for tick in 192:
		await physics_frame
	Input.action_release(&"move_forward")
	var end := hero.global_position
	_check(start.x > -525 and end.x < -526 and start.distance_to(end)>3.4
			and hero.is_on_floor() and absf(end.y)<.2,"Blocked at old shore: %s -> %s"%[start,end])
	print("V.O. hero: ",start," -> ",end,", portico shafts: ",hits,", failures: ",failures)
	quit(int(failures>0))
