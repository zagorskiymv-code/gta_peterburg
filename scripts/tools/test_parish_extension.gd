extends "res://scripts/tools/test_center_1899.gd"

## Campaign entry + ordinary input and Jolt. Not the 1:1 Isaac walk.
## godot --headless --fixed-fps 60 --script res://scripts/tools/test_parish_extension.gd -- menu
const SLON := "Слоновая улица"
const CHURCH := "Храм Рождества Христова на Песках"


func _run() -> void:
	if "menu" in OS.get_cmdline_user_args():
		if not await _parish_free_play():
			_check(false,"Свободная игра did not open")
			quit(1)
			return
	else:
		change_scene_to_file(DISTRICT)
		await scene_changed
	for tick in 17:
		await physics_frame
	var city := current_scene.get_node("Capital1899")
	var hud := current_scene.get_node("DistrictHUD")
	var menu := current_scene.get_node("PauseMenu")
	var hero := current_scene.get_node("PlayerSpawn/Player") as CharacterBody3D
	var book: Dictionary = city.map_directory()
	for title in ["5-я Рождественская улица","6-я Рождественская улица","7-я Рождественская улица",
			"Рождественский переулок","Дегтярная улица","8-я Рождественская улица",
			"9-я Рождественская улица","Мытнинская улица"]:
		_check(book.has(title),"Missing atlas pin "+title)
		if book.has(title):
			var pin: Vector2 = book[title]
			_check(hud._area_at(Vector3(pin.x,0,pin.y))==title,"Wrong historical HUD "+title)
	menu._pause()
	menu._page("Карта")
	await process_frame
	_check(CHURCH in menu._map.search("Храм Рождества Христова",book),"Church atlas search")
	_check(CHURCH in menu._map.search("6-я Советская, 19А",book),"Modern atlas alias")
	for n in [8,9]:
		var alias := "%d-я Советская улица" % n
		_check(book.get(alias)==book["%d-я Рождественская улица" % n],"Modern atlas alias "+alias)
	menu._resume()
	await physics_frame

	var parts: Array = []
	var sixth: Array = []
	for row in city.survey.street_names:
		if row[0]==SLON:
			parts.append(row[2])
		if row[0]=="6-я Рождественская улица" and row[2][0][0]>350:
			sixth.append(row[2])
	_check(parts.size()==3 and sixth.size()==2,"Slonovaya and Sixth must keep their older sections")
	if parts.size()!=3 or sixth.size()!=2:
		quit(1)
		return
	var east: Array = sixth[0]
	for pair in [[parts[1],parts[2]],sixth]:
		_check(pair[0][-1]==pair[1][0],"Disconnected extension "+str(pair))
	var join := Vector3(parts[0][-1][0],0,parts[0][-1][1])
	_check(join.distance_to(Vector3(parts[1][0][0],0,parts[1][0][1]))<.002,"Disconnected R2 end")
	var axis := (Vector3(parts[1][1][0],0,parts[1][1][1])-join).normalized()
	var exit := await _walk(hero,join-axis*3.1,axis,429,true)
	var travelled := (exit-join).dot(axis)
	_check(travelled>20.0 and travelled<32.,"Stock hero blocked at R2→R3: "+str(exit))
	print("Slonovaya, R2→R3: ",snappedf(travelled,.01)," m beyond R2 endpoint")

	var pose: Array = city.survey.peski_church
	var yard := Transform3D(Basis(Vector3.UP,pose[2]),Vector3(pose[0],0,pose[1]))
	var space := hero.get_world_3d().direct_space_state
	var omit: Array[RID] = [hero.get_rid()]
	for npc in get_nodes_in_group(&"capital_residents"):
		omit.append(npc.get_rid())
	for x in [0.,4.7]:
		var a := yard*Vector3(x,.91,18.3)
		var b := yard*Vector3(x,.91,14.5)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(a,b,1,omit))
		_check(hit.is_empty()==is_zero_approx(x),"West approach fence / real gate at "+str(x))
	for side in [-1,1]:
		for z in [-3.84,-5.57]:
			var a := yard*Vector3(side*8.60,.91,z)
			var b := yard*Vector3(side*11.08,.91,z)
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(a,b,1,omit))
			_check(hit.is_empty()==is_equal_approx(z,-3.84),"Side entrance gate / fence at %s %s" % [side,z])
	var columns := 0
	for hit in city.solid.get_children():
		if hit.shape is CylinderShape3D:
			var local: Vector3 = yard.affine_inverse()*hit.position
			if absf(local.z-12.38)<.014 and absf(local.x)<3.20:
				columns += 1
	_check(columns==4,"The historic porch has four physical Ionic shafts")
	var inside := await _walk(hero,yard*Vector3(0,0,20.5),-yard.basis.z,492,false)
	var at_door := yard.affine_inverse()*inside
	_check(at_door.z>=11.87 and at_door.z<13.36 and absf(at_door.x)<.45 and
			at_door.y>.22 and at_door.y<.56,"West porch is not accessible by the actual steps: "+str(at_door))
	print("Parish gate and steps, local reached: ",at_door)

	# The expansion is on dry ground beyond the old artificial x=353
	# cutoff, while the actual old Fontanka channel must remain water.
	var far := Vector3((east[0][0]+east[1][0])*.5,0,(east[0][1]+east[1][1])*.5)
	var dry := space.intersect_ray(PhysicsRayQueryParameters3D.create(far+Vector3.UP,far-Vector3.UP,1,omit))
	_check(far.x>353 and not dry.is_empty() and absf(dry.position.y)<.22,"Missing eastern mainland road")
	var canal := Vector3(76,0,-559)
	_check(space.intersect_ray(PhysicsRayQueryParameters3D.create(canal+Vector3.UP,canal-Vector3.UP*2.35,1,omit)).is_empty(),
		"Existing Fontanka channel was accidentally filled")
	var basin := city.get_node("NevaBasin") as MeshInstance3D
	var water := basin.mesh as PlaneMesh
	_check(absf(basin.position.x+water.size.x*.5-353.)<.001,"The preexisting water boundary must not move")
	print("NATIVITY PARISH: ",checks," checks, ",failures," failures")
	quit(int(failures>0))


func _parish_free_play() -> bool:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	for tick in 3600:
		await process_frame
		if not current_scene._intro or not current_scene._intro.is_running():
			break
	for button: Button in current_scene.find_children("*","Button",true,false):
		if button.text!="Свободная игра" or not button.is_visible_in_tree() or button.disabled:
			continue
		button.pressed.emit()
		# Slow shared CI hosts can otherwise end the test while the
		# background loader is still importing the actual campaign scene.
		var deadline := Time.get_ticks_msec()+180000
		while Time.get_ticks_msec()<deadline:
			if DisplayServer.get_name()=="headless":
				OS.delay_msec(8)
			await process_frame
			if is_instance_valid(current_scene) and current_scene.scene_file_path==DISTRICT:
				return true
		return false
	return false


func _walk(hero: CharacterBody3D, source: Vector3, direction: Vector3, frames: int, run: bool) -> Vector3:
	hero.respawn_at(source+Vector3.UP*.18)
	hero.camera_yaw = atan2(-direction.x,-direction.z)
	for tick in 16:
		await physics_frame
	if run:
		Input.action_press(&"sprint")
	Input.action_press(&"move_forward")
	var bottom := INF
	for tick in frames:
		await physics_frame
		bottom = minf(bottom,hero.global_position.y)
	Input.action_release(&"move_forward")
	Input.action_release(&"sprint")
	_check(bottom>-.13 and hero.is_on_floor(),"Lost physical ground "+str(hero.global_position))
	return hero.global_position
