extends SceneTree

var failures := 0
var checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr(message)


func _frames(count := 10) -> void:
	for i in count:
		await physics_frame


func _press(key: Key, count := 10) -> void:
	for down in [true,false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = down
		root.push_input(event,true)
	await _frames(count)


func _run() -> void:
	change_scene_to_file("res://scenes/ui/main_menu.tscn")
	await scene_changed
	var start: Button
	for button: Button in current_scene.find_children("*","Button",true,false):
		if "Исаакий" in button.text:
			start = button
	if not start:
		printerr("No historical walk in the main menu")
		quit(1)
		return
	start.pressed.emit()
	await scene_changed
	_check(current_scene.name == &"Isaac1899" and not current_scene.has_node("MissionManager"),
			"Free walk must not start a campaign")
	await _frames(30)
	var player: CharacterBody3D = current_scene.player
	var church := current_scene.get_node("Landmarks/SaintIsaacsCathedral") as Node3D
	var peter := current_scene.get_node("Landmarks/Peter") as Node3D
	_check(player.is_on_floor(),"Unsupported spawn")
	_check(absf(church.global_position.distance_to(peter.global_position)-340)<1,"Monument separation")
	var bounds := AABB(church.global_position,Vector3.ZERO)
	for part: MeshInstance3D in church.find_children("*","MeshInstance3D",true,false):
		if part.mesh:
			bounds = bounds.merge(part.global_transform * part.get_aabb())
	_check(absf(bounds.end.y - 101.5) < .15,"Cathedral height")
	var space := player.get_world_3d().direct_space_state
	for route in [[Vector3(-130,2,-284),Vector3(-65,2,-276)],
			[Vector3(1765,2,-959),Vector3(1794,2,-947)],
			[Vector3(1879,2,-935.5),Vector3(1901,2,-947.3)],
			[Vector3(1596,2,-904),Vector3(1597,2,-878)],
			[Vector3(-71,1,55),Vector3(-71,1,-101)],
			[Vector3(-71,1,-101),Vector3(-58,1,-380)],
			[Vector3(78,1,81),Vector3(81,1,-70)]]:
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(route[0],route[1],1))
		_check(hit.is_empty(),"Blocked street %s" % str(hit))
	var entry: Node3D = church.get_node("InteriorDoor")
	player.respawn_at(entry.global_position)
	await _frames(24)
	await _press(KEY_F)
	_check(player.interior_location == "Исаакиевский собор","Entry")
	await _press(KEY_F)
	_check(player.global_position.distance_to(entry.global_position)<1,"Return from nave")
	var access := church.get_node("ColonnadeAccess")
	player.respawn_at(access.ground_stop.global_position)
	await _frames()
	await _press(KEY_E)
	_check(player.global_position.distance_to(access.upper_stop.global_position)<1,"Ascent")
	await _press(KEY_E)
	_check(player.global_position.distance_to(access.ground_stop.global_position)<1,"Descent")
	for point: Vector3 in [Vector3(3,.1,69),Vector3(8.3,.1,68)]:
		player.respawn_at(point)
		await _frames()
		await _press(KEY_E)
		var mount = current_scene.riding.mounted_transport()
		_check(mount != null and mount.bicycle == (point.x == 3),"Mount at %s" % point)
		await _press(KEY_E)
		_check(not current_scene.riding.mounted_transport(),"Dismount")
	var car := current_scene.get_node("BenzVictoria") as Node3D
	player.respawn_at(car.to_global(Vector3(1.7,.06,0)))
	await _frames()
	await _press(KEY_E,55)
	_check(current_scene.driving.current_vehicle() == car,"Car entry")
	await _press(KEY_E,55)
	_check(player.is_physics_processing(),"Car exit")
	var menu := current_scene.get_node("PauseMenu")
	menu._pause()
	menu._page("Карта")
	await process_frame
	_check(menu._map._plan.map_bounds == current_scene.BOUNDS,"Map extent")
	var centre = current_scene.centre
	_check(centre.buildings == 4488 and centre.labels.has("Невский проспект"),"City extract")
	_check("Дом Зингера" in centre.nearest(Vector2(979,569)),"Facade lookup")
	for pair in [["Невский, 28","Дом Зингера"],["Казанская площадь 2","Казанский собор"],
			["Дворцовая набережная 38","Зимний дворец"],["Петропавловский собор","3 литЖ"]]:
		var match_name: String = menu._map.search(pair[0],centre.directory)
		_check(pair[1] in match_name, "Address lookup %s produced %s" % [pair[0],match_name])
	_check(menu._map.search("НетТакойУлицы",centre.directory)=="Совпадений нет","Missing street")
	menu._resume()
	change_scene_to_file("res://scenes/ui/main_menu.tscn")
	await scene_changed
	_check(current_scene.name == &"MainMenu" and not paused,"Return to menu")
	await _frames(15)
	current_scene.queue_free()
	await process_frame
	await process_frame
	print("ISAAC 1899: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
