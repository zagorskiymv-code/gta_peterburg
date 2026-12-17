extends SceneTree

const CITY := "res://scenes/world/petersburg_district.tscn"
const HALL := "Васильевская пожарная часть · Большой проспект В.О. 73"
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
	var pause_menu := current_scene.get_node("PauseMenu")
	var hero := current_scene.get_node("PlayerSpawn/Player") as CharacterBody3D
	_check(current_scene.get_node("MissionManager")._mission==null and not paused,"Stock Free Play")
	var book: Dictionary = city.map_directory()
	for i in range(16,22):
		var name := "%d-я линия В.О."%i
		_check(book.has(name),"Atlas: "+name)
		if book.has(name):
			var at: Vector2 = book[name]
			_check(hud._area_at(Vector3(at.x,0,at.y))==name,"Opposite side at "+name)
	_check(hud._area_at(grid*Vector3(-284,0,-110))=="Смоленское поле","Field area")
	_check(book.has(HALL),"Fire station address")
	pause_menu._pause()
	pause_menu._page("Карта")
	await process_frame
	var result: String = pause_menu._map.search("Васильевская пожарная часть",book)
	_check(result==HALL,"Actual atlas search -> "+result)
	pause_menu._resume()
	await physics_frame

	var space := hero.get_world_3d().direct_space_state
	var omit: Array[RID] = [hero.get_rid()]
	for npc in get_nodes_in_group(&"street_citizens"):
		omit.append(npc.get_rid())
	for x in [-11.02,-7.56,-4.1,0.,4.1,7.56,11.02]:
		var station := -313.+float(x)
		var door := grid*Vector3(station,0,-11.393 if is_zero_approx(float(x)) else -11.65)
		_check(city.front_doors.any(func(t: Transform3D): return t.origin.distance_to(door)<.02),
				"One central entrance and six carriage gates at %.2f"%x)
		for j in 17:
			var p := grid*Vector3(station,1.3,-7.58-j*.22)
			var floor_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p,p-Vector3.UP*2,1,omit))
			_check(not floor_hit.is_empty() and absf(floor_hit.position.y)<.2,"Apron %s %d"%[x,j])
		var exterior := grid*Vector3(station,1.3,-11.25)
		var wall := grid*Vector3(station,1.3,-12.1)
		var clear := PhysicsRayQueryParameters3D.create(grid*Vector3(station,1.3,-7.56),exterior,1,omit)
		_check(space.intersect_ray(clear).is_empty(),"Clear approach to gate %.2f"%x)
		_check(not space.intersect_ray(PhysicsRayQueryParameters3D.create(exterior,wall,1,omit)).is_empty(),
				"Closed historic gate with physical wall %.2f"%x)
	var canopy := city.get_node_or_null("VasilyWatchCanopy") as MeshInstance3D
	_check(canopy!=null and canopy.mesh!=null,"Canopy in actual map")
	if canopy and canopy.mesh:
		var peak := canopy.global_transform*(Vector3.UP*canopy.mesh.get_aabb().end.y)
		_check(peak.y>23.9 and peak.y<24.2,"Historic lookout silhouette: %.3f m"%peak.y)
	for u in [-201.,-253.,-310.]:
		for v in [-183.,47.]:
			var p := grid*Vector3(u,1.3,v)
			_check(space.intersect_ray(PhysicsRayQueryParameters3D.create(p,p-Vector3.UP*2,1,omit)).is_empty(),
					"Open water %.1f,%.1f"%[u,v])

	await _traverse(hero,Vector3(-154,.18,0),PI*.5+atan(.4),250)
	var over := grid.affine_inverse()*hero.global_position
	_check(hero.is_on_floor() and over.x < -165 and absf(over.z)<.25,"Hero beyond R2 shore: %s"%over)
	await _traverse(hero,Vector3(-311.1,.18,2.1),atan(.4),212)
	var court := grid.affine_inverse()*hero.global_position
	_check(hero.is_on_floor() and court.z < -8.12 and court.z > -11.9 and absf(court.x+311.1)<.25,
			"Hero reaches the fire station forecourt: %s"%court)
	print("V.O. west shore ",over,"; depot ",court,"; ",checks," checks, ",failures," failures")
	quit(int(failures>0))


func _traverse(hero: CharacterBody3D, from: Vector3, yaw: float, ticks: int) -> void:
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
