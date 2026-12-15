extends SceneTree

var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	if not ok:
		printerr("FAIL ",label)
		failures += 1

func run() -> void:
	change_scene_to_file("res://scenes/world/petersburg_district.tscn")
	await scene_changed
	var bridge := current_scene.get_node("NevskyProspekt/NevaBridge") as Node3D
	var lift := bridge.get_node("Lift")
	var sky := current_scene.get_node("Lighting")
	var player := current_scene.get_node("PlayerSpawn/Player") as CharacterBody3D
	sky.set_process(false)
	player.respawn_at(bridge.to_global(Vector3(0,3.8,-66)))
	for i in 30: await physics_frame
	sky.hour = 2.1
	for i in 50: await physics_frame
	print("occupancy ",lift.progress," ",bridge.to_local(player.global_position)," grounded ",player.is_on_floor())
	check(lift.progress == 0 and player.is_on_floor(),"Occupied span must remain level")
	player.respawn_at(Vector3(-39,.2,-283))
	var car := current_scene.get_node("VehicleTrial/BenzVictoria")
	var original: Transform3D = car.global_transform
	car.reset_drive(bridge.global_transform.translated_local(Vector3(0,3.8,-65)))
	for i in 45: await physics_frame
	check(lift.progress == 0,"Occupied by car")
	car.reset_drive(original)
	for i in 405: await physics_frame
	check(lift.progress == 1 and lift.gates[0].visible and lift.gates[1].visible,"Night opening")
	check(current_scene.get_node("Capital1899/IslandBridge/Lift").progress == 1,"Second span raised")
	var pause := current_scene.get_node("PauseMenu")
	var radar := current_scene.find_child("Minimap",true,false)
	pause._pause()
	pause._page("Карта")
	await process_frame
	check(radar._plan._closed_spans.size()==2 and radar._plan._closed_spans == pause._map._plan._closed_spans,"Closure on both maps")
	pause._resume()
	sky.hour = 3
	for i in 380: await physics_frame
	check(lift.progress == 0 and not lift.gates[0].visible,"Morning closure")
	check(not radar._plan._closed_bridge.is_finite() and not pause._map._plan._closed_bridge.is_finite(),"Clear closure")
	var menu := pause
	var mini := current_scene.find_child("Minimap",true,false)
	for location in [Vector3(-39,.2,-293),Vector3(-39,.2,-286),Vector3(-245,.2,-271),Vector3(-49,.2,-456),Vector3(844,3.04,-46)]:
		player.respawn_at(location)
		for i in 8: await physics_frame
		mini.place_marker()
		menu._pause()
		menu._page("Карта")
		await process_frame
		var point: Vector2 = mini._plan.project(player.global_position)
		check(mini._plan.map_bounds==menu._map._plan.map_bounds and point.distance_to(mini._arrow.position-mini._plan.position)<.2 and point.distance_to(menu._map._marker_world)<.2,"Map position "+str(location))
		check(abs(angle_difference(mini._arrow.rotation,menu._map._marker.rotation))<.01,"Map heading")
		menu._resume()
	print("NEVA LIFT AND MAP: ",failures," failures")
	quit(int(failures>0))
