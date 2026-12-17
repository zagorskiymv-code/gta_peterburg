extends SceneTree

var failures := 0
var checks := 0
var excluded: Array[RID] = []


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ",what)


func _pos(u: float, v: float) -> Vector3:
	const C := 0.9492354180824408
	const S := 0.31456656061611776
	return Vector3(-353.-u*C+v*S,0,-429.-u*S-v*C)


func _ray(space: PhysicsDirectSpaceState3D, p: Vector3) -> Dictionary:
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(p+Vector3.UP,p-Vector3.UP,1,excluded))


func _run() -> void:
	change_scene_to_file("res://scenes/world/petersburg_district.tscn")
	await scene_changed
	for tick in 8:
		await physics_frame
	var hero := current_scene.get_node("PlayerSpawn/Player") as CharacterBody3D
	var city := current_scene.get_node("Capital1899")
	var hud := current_scene.get_node("DistrictHUD")
	var chart: Dictionary = city.map_directory()
	for word in ["Адмиралтейский мост","Новое Адмиралтейство","Главная аллея Нового Адмиралтейства",
			"Проезд между эллингами","Старый каменный эллинг · 1838","Большой каменный эллинг · 1893",
			"Контора Нового Адмиралтейства"]:
		_check(chart.has(word),"Missing chart address "+word)
	for item in [[9.4,0.,"Адмиралтейский мост"],[24.,0.,"Главная аллея Нового Адмиралтейства"],
			[44.,11.,"Проезд между эллингами"],[60.,6.,"Новое Адмиралтейство"]]:
		_check(hud._area_at(_pos(item[0],item[1]))==item[2],"Wrong HUD: "+item[2])
	excluded.append(hero.get_rid())
	for npc in get_nodes_in_group(&"street_citizens"):
		excluded.append(npc.get_rid())
	var world := hero.get_world_3d().direct_space_state
	_store_approaches(city,world)
	if "doors" in OS.get_cmdline_user_args():
		print("NOVO-ADMIRALTY doors: ",checks," checks, ",failures," failures.")
		quit(int(failures>0))
		return
	for k in 47:
		var u := 1.+k*.5
		for v in [-4.18,-2.61,0.,2.61,4.18]:
			var p := _pos(u,v)
			var hit := _ray(world,p)
			_check(not hit.is_empty() and absf(hit.position.y)<.22,"Broken deck, kerb or landing at "+str(p))
	for v in [-6.25,6.25]:
		var water := _pos(9.4,v)
		var hit := _ray(world,water)
		_check(hit.is_empty() or hit.position.y<-.3,"Bridge closes the channel at "+str(water))
	for p in [Vector3(-433.,0,-425.),Vector3(-416.,0,-411.),Vector3(-397.,0,-397.)]:
		var hit := _ray(world,p)
		_check(hit.is_empty() or hit.position.y<-.3,"New fill in the existing Bolshaya Neva at "+str(p))
	# Keep space over the whole bridge and through the open yard gates.
	var carriage := BoxShape3D.new()
	carriage.size = Vector3(3.55,2.15,2.35)
	var clearance := PhysicsShapeQueryParameters3D.new()
	clearance.shape = carriage
	clearance.collision_mask = 1
	clearance.exclude = excluded
	for i in 41:
		clearance.transform = Transform3D(Basis(Vector3.UP,PI-.32),_pos(i+2.,0.)+Vector3.UP*1.14)
		_check(world.intersect_shape(clearance,1).is_empty(),"Carriage obstruction at "+str(clearance.transform.origin))
	# The characteristic glazed ends must be closed to the player.
	for work: Array in city.survey.admiralty_works.slice(0,2):
		var face := Vector3(sin(work[4]),0,cos(work[4]))
		var center := Vector3(work[0],1.7,work[1])
		var glass := PhysicsRayQueryParameters3D.create(center+face*(work[3]*.5+.6),
				center+face*(work[3]*.5-.33),1,excluded)
		_check(not world.intersect_ray(glass).is_empty(),"Walk-through glazed end: "+work[5])
	hero.respawn_at(Vector3(-342.5,.15,-420.))
	for t in 17:
		await physics_frame
	var path := [
		Vector3(-347,0,-425.75),_pos(0,0),_pos(18.6,0),_pos(43.8,0),
		_pos(44,15.05),_pos(48.9,15.04),_pos(53,8),_pos(53,0),_pos(32,-.35),
		_pos(18.4,0),_pos(0,0),Vector3(-347,0,-425.75),Vector3(-342.5,0,-420.)
	]
	for point: Vector3 in path:
		await _walk(hero,point)
	print("NOVO-ADMIRALTY: ",checks," checks, ",failures," failures. Closed yard loop and both bridge approaches with stock hero.")
	quit(int(failures>0))


func _store_approaches(city: Node, world: PhysicsDirectSpaceState3D) -> void:
	for lot: Array in city.survey.admiralty_works.slice(2):
		var pose := Transform3D(Basis(Vector3.UP,lot[4]),Vector3(lot[0],0,lot[1]))
		var visited := 0
		for door: Transform3D in city.front_doors:
			var at := pose.affine_inverse()*door.origin
			if absf(at.x)>lot[2]*.49 or absf(at.z-lot[3]*.5)>.08:
				continue
			visited += 1
			for dx in [-.27,0.,.27]:
				var from := door*Vector3(dx,1.1,.4)
				var to := door*Vector3(dx,1.1,2.16)
				_check(world.intersect_ray(PhysicsRayQueryParameters3D.create(from,to,1,excluded)).is_empty(),
						"Door clearance at "+str(from))
		_check(visited==1,"Missing or duplicate front door for "+str(pose.origin))


func _walk(hero: CharacterBody3D, point: Vector3) -> void:
	var start := hero.global_position
	Input.action_press(&"move_forward")
	for tick in 1370:
		var delta := point-hero.global_position
		delta.y = 0.
		if delta.length_squared()<.23:
			break
		hero.camera_yaw = atan2(-delta.x,-delta.z)
		await physics_frame
	Input.action_release(&"move_forward")
	for tick in 9:
		await physics_frame
	var end := hero.global_position
	_check(hero.is_on_floor() and absf(end.y)<.24 and Vector2(end.x,end.z).distance_to(Vector2(point.x,point.z))<.62,
			"Unwalkable route: %s to %s; stopped at %s"%[start,point,end])
