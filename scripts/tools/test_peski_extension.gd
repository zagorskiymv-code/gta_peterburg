extends "res://scripts/tools/test_center_1899.gd"

## Test the campaign map, not a stand-alone architecture preview.
## godot --headless --fixed-fps 60 --script res://scripts/tools/test_peski_extension.gd -- menu
const SLONOVAYA := "Слоновая улица"
const PESKI_STREETS := [SLONOVAYA,"Греческий проспект",
	"3-я Рождественская улица","4-я Рождественская улица",
	"Кирилловская улица","Новгородская улица","Старорусская улица",
	"Евгеньевская улица","10-я Рождественская улица"]


func _run() -> void:
	if "menu" in OS.get_cmdline_user_args():
		if not await _free_play():
			_check(false,"Свободная игра did not open")
			quit(1)
			return
	else:
		change_scene_to_file(DISTRICT)
		await scene_changed
	for tick in 16:
		await physics_frame
	var city := current_scene.get_node("Capital1899")
	var hud := current_scene.get_node("DistrictHUD")
	var menu := current_scene.get_node("PauseMenu")
	var hero := current_scene.get_node("PlayerSpawn/Player") as CharacterBody3D
	var book: Dictionary = city.map_directory()
	for title in PESKI_STREETS:
		_check(book.has(title),"Missing atlas pin "+title)
		if book.has(title):
			var pin: Vector2 = book[title]
			_check(hud._area_at(Vector3(pin.x,0,pin.y))==title,"HUD on "+title)
	_check(book.has("Суворовский проспект"),"Missing modern alias")
	menu._pause()
	menu._page("Карта")
	await process_frame
	_check("Дом Масленникова-Мерзлоухова" in menu._map.search("4-я Советская, 18/9",book),
		"Modern address does not find the earlier house")
	menu._resume()
	await physics_frame

	var axis: Array = []
	for row in city.survey.street_names:
		if row[0]==SLONOVAYA:
			axis = row[2]
			break
	_check(axis.size()==2,"Missing Slonovaya axis")
	if axis.size()!=2:
		quit(1)
		return
	var join := Vector3(axis[0][0],0,axis[0][1])
	var along := (Vector3(axis[1][0],0,axis[1][1])-join).normalized()
	var exit := await _walk(hero,join-along*2.15,along,383,true)
	var travelled := (exit-join).dot(along)
	_check(travelled>19.5 and travelled<28,"Blocked from R1 into Peski: %s"%exit)
	print("Slonovaya, R1→R2: ",snappedf(travelled,.01)," m beyond intersection")

	var house: Array = []
	for row in city.survey.courts:
		if row.size()>10 and str(row[10])=="maslennikov":
			house = row
			break
	_check(not house.is_empty() and int(house[5])==3,"Missing pre-1900 house")
	if house.is_empty():
		quit(1)
		return
	var yard := Transform3D(Basis(Vector3.UP,house[4]),Vector3(house[0],0,house[1]))
	var half := float(house[3])*.5
	var space := hero.get_world_3d().direct_space_state
	var omit: Array[RID] = [hero.get_rid()]
	for npc in get_nodes_in_group(&"capital_residents"):
		omit.append(npc.get_rid())
	for y in [1.7,2.85,4.31]:
		var a := yard*Vector3(0,y,half+.6)
		var b := yard*Vector3(0,y,half-4.1)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(a,b,1,omit))
		_check(hit.is_empty()==(y<3.),"Physical arch at "+str(y))
	for x in [-2.2,2.2]:
		var a := yard*Vector3(x,1.3,half+.6)
		var b := yard*Vector3(x,1.3,half-4.1)
		_check(not space.intersect_ray(PhysicsRayQueryParameters3D.create(a,b,1,omit)).is_empty(),
			"Missing masonry beside the real arch")
	var end := await _walk(hero,yard*Vector3(0,0,half+1.1),-yard.basis.z,365,false)
	var inside := yard.affine_inverse()*end
	_check(inside.z<half-4.0 and absf(inside.x)<.45,"Hero did not cross the complete gate: "+str(inside))
	print("Maslennikov gate, local reached: ",inside)
	print("PESKI: ",checks," checks, ",failures," failures")
	quit(int(failures>0))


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
