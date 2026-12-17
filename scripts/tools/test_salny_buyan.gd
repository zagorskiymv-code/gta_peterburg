extends SceneTree

var checks := 0
var failures := 0
var excluded: Array[RID] = []


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ",label)


func _ray(space: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3) -> Dictionary:
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(a,b,1,excluded))


func _run() -> void:
	change_scene_to_file("res://scenes/world/petersburg_district.tscn")
	await scene_changed
	for tick in 9:
		await physics_frame
	var hero := current_scene.get_node("PlayerSpawn/Player") as CharacterBody3D
	var city := current_scene.get_node("Capital1899")
	var hud := current_scene.get_node("DistrictHUD")
	var chart: Dictionary = city.map_directory()
	for word in ["Сальный буян","Сальнобуяновский мост","Амбары Сального буяна",
			"Корабельная набережная","Складской проезд Сального буяна"]:
		_check(chart.has(word),"Missing chart entry "+word)
	for item in [[-517.4,-346.,"Сальнобуяновский мост"],[-566.,-351.8,"Корабельная набережная"],
			[-552.,-309.5,"Складской проезд Сального буяна"],[-558.,-331.,"Сальный буян"]]:
		_check(hud._area_at(Vector3(item[0],0,item[1])) == item[2],"Wrong HUD: "+item[2])
	excluded.append(hero.get_rid())
	for npc in get_nodes_in_group(&"street_citizens"):
		excluded.append(npc.get_rid())
	var world := hero.get_world_3d().direct_space_state
	for k in 59:
		var x := lerpf(-501.,-530.2,k/58.)
		for z in [-350.13,-348.17,-346.,-343.83,-341.87]:
			var p := Vector3(x,0,z)
			var floor_hit := _ray(world,p+Vector3.UP,p-Vector3.UP)
			_check(not floor_hit.is_empty() and absf(floor_hit.position.y)<.22,"Missing bridge or pavement at "+str(p))
	for x in [-522.,-518.,-514.]:
		for z in [-354.,-338.]:
			var p := Vector3(x,0,z)
			var land := _ray(world,p+Vector3.UP,p-Vector3.UP)
			_check(land.is_empty() or land.position.y<-.3,"Filled channel at "+str(p))
		_check(_ray(world,Vector3(x,-.78,-344.3),Vector3(x,-2.28,-344.3)).is_empty(),
				"Unexpected pier in the clear iron span at x="+str(x))
	_scan_portals(city,world)
	_scan_annexes(city,world)
	_scan_shared_vault()
	print("Salny Buyan: ",checks," bridge, court, door and directory checks before the stock walking route.")
	if "surfaces" in OS.get_cmdline_user_args():
		quit(int(failures>0))
		return
	hero.respawn_at(Vector3(-495,.17,-346))
	for tick in 17:
		await physics_frame
	for p in [
			Vector2(-534.5,-346),Vector2(-538,-351.8),Vector2(-558,-351.8),Vector2(-558,-346.1),
			Vector2(-558,-331),Vector2(-552.865,-332),Vector2(-552.865,-346.15),
			Vector2(-563.135,-346.15),Vector2(-563.135,-334.5),Vector2(-558,-334.5),
			Vector2(-558,-346.1),Vector2(-558,-351.8),Vector2(-538,-351.8),
			Vector2(-534.3,-346),Vector2(-495,-346)]:
		await _walk(hero,Vector3(p.x,0,p.y))
	print("SALNY BUYAN: ",checks," live checks, ",failures," failures; both bridge approaches and all three portals.")
	quit(int(failures>0))


func _scan_portals(city: Node, world: PhysicsDirectSpaceState3D) -> void:
	var pose: Array = city.survey.salny_portal
	for bay in [[0.,1.64,4.5675],[-5.135,.48,2.814],[5.135,.48,2.814]]:
		var x: float = pose[0]+bay[0]
		var crown: float = bay[2]
		var z: float = pose[1]
		var arch := _ray(world,Vector3(x,1.9,z),Vector3(x,6.6,z))
		_check(not arch.is_empty() and absf(arch.position.y-crown)<.06,"Missing or misplaced vault soffit at "+str(x))
		for k in 17:
			for side in [-1,0,1]:
				var p := Vector3(x+bay[1]*side,0,z-4.+k*.5)
				var surface := _ray(world,p+Vector3.UP,p-Vector3.UP)
				var obstruction := _ray(world,p+Vector3.UP*1.41,p+Vector3(0,1.41,.48))
				_check(not surface.is_empty() and absf(surface.position.y)<.22 and obstruction.is_empty(),
						"Blocked or missing threshold at "+str(p))
	# Roof, gate jambs, and courtyard: test both sides, not just absence
	# of blockers. All three openings are cut into a real masonry shell.
	for pier: Array in city.survey.salny_piers:
		var p := Vector3(pier[0],1.2,pier[1])
		_check(not _ray(world,p-Vector3.BACK*3.1,p+Vector3.BACK*3.1).is_empty(),"Missing pier "+str(p))
	var court := Vector3(-558,0,-331)
	_check(_ray(world,court+Vector3.UP*.6,court+Vector3.UP*11.).is_empty(),"Covered main court")


func _scan_annexes(city: Node, world: PhysicsDirectSpaceState3D) -> void:
	for lot: Array in city.survey.salny_annexes:
		var pose := Transform3D(Basis(Vector3.UP,lot[4]),Vector3(lot[0],0,lot[1]))
		var visited := 0
		for door: Transform3D in city.front_doors:
			var at := pose.affine_inverse()*door.origin
			if absf(at.x)>lot[2]*.49 or absf(at.z-lot[3]*.5)>.08:
				continue
			visited += 1
			for dx in [-.27,0.,.27]:
				var a := door*Vector3(dx,1.1,.4)
				var b := door*Vector3(dx,1.1,2.16)
				_check(_ray(world,a,b).is_empty(),"Annex blocked at "+str(a))
		_check(visited == 1,"Missing or duplicated annex frontage: "+str(pose.origin))


func _scan_shared_vault() -> void:
	var workers := 0
	for npc in get_nodes_in_group(&"capital_residents"):
		var curve: Curve3D = npc.route.curve
		for i in range(1,curve.point_count):
			var a := curve.get_point_position(i-1)
			var b := curve.get_point_position(i)
			if minf(a.z,b.z)<-342. and maxf(a.z,b.z)>-339. and absf(a.x+558.)<2.6:
				workers += 1
				_check(a.x < -559.35 and b.x < -559.35 and a.x > -560.14 and b.x > -560.14,
						"Worker uses the middle of the shared vaulted carriage lane")
	_check(workers==1,"Expected one worker using the shared vault")


func _walk(hero: CharacterBody3D, end: Vector3) -> void:
	var start := hero.global_position
	Input.action_press(&"move_forward")
	# Budget the long bridge approach by distance, allowing the last
	# three metres at walking speed and a start from a standstill.
	var tick_limit := maxi(270,ceili(start.distance_to(end)*60./3.2)+180)
	for tick in tick_limit:
		var delta := end-hero.global_position
		delta.y = 0.
		var d := delta.length_squared()
		if d < .14:
			break
		hero.camera_yaw = atan2(-delta.x,-delta.z)
		if d > 9.:
			Input.action_press(&"sprint")
		else:
			Input.action_release(&"sprint")
		await physics_frame
	Input.action_release(&"sprint")
	Input.action_release(&"move_forward")
	for tick in 8:
		await physics_frame
	var p := hero.global_position
	_check(hero.is_on_floor() and absf(p.y)<.24 and Vector2(end.x,end.z).distance_to(Vector2(p.x,p.z))<.55,
			"Cannot walk from %s to %s; stopped at %s"%[start,end,p])
