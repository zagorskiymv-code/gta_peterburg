extends SceneTree

const CITY := "res://scenes/world/petersburg_district.tscn"
const SHELTER := "Александринский приют для женщин · Большой проспект В.О. 49–51"
var failures := 0
var checks := 0
var grid := Transform3D(Basis(Vector3.UP,atan(.4)),Vector3(-550,0,-501))


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, subject: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ",subject)


func _run() -> void:
	seed(1899)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	for tick in 2400:
		await process_frame
		if not current_scene._intro or not current_scene._intro.is_running():
			break
	var clicked := false
	for button: Button in current_scene.find_children("*","Button",true,false):
		if button.text=="Свободная игра" and button.is_visible_in_tree() and not button.disabled:
			clicked = true
			button.pressed.emit()
			break
	if not clicked:
		printerr("Free Play button unavailable")
		quit(1)
		return
	var end := Time.get_ticks_msec()+150000
	while Time.get_ticks_msec()<end and (not current_scene or current_scene.scene_file_path!=CITY):
		OS.delay_msec(3)
		await process_frame
	if not current_scene or current_scene.scene_file_path!=CITY:
		printerr("Free Play did not load the main map")
		quit(1)
		return
	for tick in 16:
		await physics_frame
	var city := current_scene.get_node("Capital1899")
	var hud := current_scene.get_node("DistrictHUD")
	var menu := current_scene.get_node("PauseMenu")
	var hero := current_scene.get_node("PlayerSpawn/Player") as CharacterBody3D
	_check(current_scene.get_node("MissionManager")._mission==null and not paused,"Free Play without campaign")
	var book: Dictionary = city.map_directory()
	for title in ["12-я линия В.О.","13-я линия В.О.","14-я линия В.О.","15-я линия В.О.",
			"Камская улица","Николаевская набережная"]:
		_check(book.has(title), "Atlas entry: "+title)
		if book.has(title):
			var pin: Vector2 = book[title]
			_check(hud._area_at(Vector3(pin.x,0,pin.y))==title,"HUD side: "+title)
	_check(book.has(SHELTER),"Shelter historical address")
	menu._pause()
	menu._page("Карта")
	await process_frame
	var result: String = menu._map.search("Александринский приют",book)
	_check(result==SHELTER,"Atlas search -> "+result)
	menu._resume()
	await physics_frame

	var space := hero.get_world_3d().direct_space_state
	var omit: Array[RID] = [hero.get_rid()]
	for npc in get_nodes_in_group(&"street_citizens"):
		omit.append(npc.get_rid())
	for v in [-32.,-30.,-28.]:
		var origin := grid*Vector3(-138,1.3,v)
		var court := grid*Vector3(-112.85,1.3,v)
		var ray := PhysicsRayQueryParameters3D.create(origin,court,1,omit)
		_check(space.intersect_ray(ray).is_empty(),"Open carriage court %.1f"%v)
		var wall := grid*Vector3(-104,1.3,v)
		ray = PhysicsRayQueryParameters3D.create(court,wall,1,omit)
		_check(not space.intersect_ray(ray).is_empty(),"Sane back wall %.1f"%v)
		for j in 52:
			var p := origin.lerp(court,j/51.0)
			ray = PhysicsRayQueryParameters3D.create(p,p-Vector3.UP*2,1,omit)
			var floor_hit := space.intersect_ray(ray)
			_check(not floor_hit.is_empty() and absf(floor_hit.position.y)<.2,"Ground in court %.1f %d"%[v,j])
	for u in [-105.,-118.,-132.]:
		for v in [-183.,48.]:
			var water := grid*Vector3(u,1.0,v)
			var ray := PhysicsRayQueryParameters3D.create(water,water-Vector3.UP*2,1,omit)
			_check(space.intersect_ray(ray).is_empty(),"Clear water at %.1f,%.1f"%[u,v])
	var portal := grid*Vector3(-111.75,0,-30)
	_check(city.front_doors.any(func(t: Transform3D): return t.origin.distance_to(portal)<.01),
			"Principal portal faces 14th Line")
	# Use the stock hero controller from the title scene, not a surrogate
	# collision body. Place him on the approach and use normal inputs.
	await _walk(hero,Vector3(-61,.18,0),PI*.5+atan(.4),194)
	var reached := grid.affine_inverse()*hero.global_position
	_check(reached.x < -69 and absf(reached.z)<.25 and hero.is_on_floor(),
			"Crossed 11th Line's former shore: %s"%reached)
	print("Second-round Bolshoy crossing, local ",reached)
	await _walk(hero,Vector3(-140,.18,-28.3),-PI*.5+atan(.4),360)
	var inside := grid.affine_inverse()*hero.global_position
	_check(inside.x > -125 and inside.x < -111.6 and absf(inside.z+28.3)<.25 and hero.is_on_floor(),
			"Entered the shelter courtyard from 14th Line: %s"%inside)
	print("Second-round shelter approach, local ",inside)
	print("V.O. 12–15: ",checks," checks, ",failures," failures")
	quit(int(failures>0))


func _walk(hero: CharacterBody3D, from: Vector3, yaw: float, ticks: int) -> void:
	hero.respawn_at(grid*from)
	hero.camera_yaw = yaw
	for tick in 16:
		await physics_frame
	Input.action_press(&"move_forward")
	Input.action_press(&"sprint")
	for tick in ticks:
		await physics_frame
	Input.action_release(&"sprint")
	Input.action_release(&"move_forward")
