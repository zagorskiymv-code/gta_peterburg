extends SceneTree

## godot --headless --fixed-fps 60 --script res://scripts/tools/test_center_1899.gd
## Append -- menu to start at the title screen and choose «Свободная игра».
const DISTRICT := "res://scenes/world/petersburg_district.tscn"
var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL ",message)


func _free_play() -> bool:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	for tick in 3600:
		await process_frame
		if not current_scene._intro or not current_scene._intro.is_running():
			break
	for button: Button in current_scene.find_children("*","Button",true,false):
		if button.text != "Свободная игра" or not button.is_visible_in_tree() or button.disabled:
			continue
		button.pressed.emit()
		# Fixed-FPS headless can run all 9,000 polls before the threaded loader
		# gets CPU time. Yield here only; preserve the frame cap and every check.
		var headless := DisplayServer.get_name() == "headless"
		for tick in 9000:
			if headless:
				OS.delay_msec(3)
			await process_frame
			if is_instance_valid(current_scene) and current_scene.scene_file_path == DISTRICT:
				return true
		break
	return false


func _run() -> void:
	if "menu" in OS.get_cmdline_user_args():
		if not await _free_play():
			printerr("Free play did not load from the main menu")
			quit(1)
			return
	else:
		change_scene_to_file(DISTRICT)
		await scene_changed
	for tick in 36:
		await physics_frame
	var city := current_scene.get_node("Capital1899")
	var hud := current_scene.get_node("DistrictHUD")
	var menu := current_scene.get_node("PauseMenu")
	for target in ["1067948","270634","1084724","16774540","1502547","3798383"]:
		var path: String = "CentralFrontages/Site"+target
		_check(city.has_node(path+"/Masonry"), "Missing OSM shell "+target)
	var fronts: Dictionary = city.AddressBook.data.nevsky
	var levels := {"102305449":4,"1268114":4,"7034614":4,"2873195":5,"60203061":3,"16655507":5}
	for key in levels:
		_check(fronts.has(key) and fronts[key].levels == levels[key],"Period storeys: "+key)
	_check(fronts["419768"].center[0] < -98 and fronts["1028087"].center[0] > -98,"Houses either side of the Moika")
	_check(fronts["60203061"].center[0] < 67 and fronts["16655507"].center[0] > 67,"Sadovaya corner order")
	var text := []
	for sign_node: Label3D in city.find_children("*","Label3D",true,false):
		text.append(sign_node.text)
	_check("НИКОЛАЕВСКІЙ ВОКЗАЛЪ" in text and "МОСКОВСКИЙ ВОКЗАЛ" not in text,"Station sign")
	for sample in [[-45.4,-636,"Эрмитажный мост"],[-45.4,-587.22,"Зимний мост"],
			[-88.58,-459.44,"Полицейский мост"],[-12,-441.77,"Казанский мост"],
			[18.9,-491,"Михайловская площадь"],[69,-457,"Садовая улица"],[165,-378,"Знаменская площадь"]]:
		_check(hud._area_at(Vector3(sample[0],0,sample[1])) == sample[2],sample[2])
	_check("Екатерининского" in city.address_at(Vector2(13.3,-538.2)),"Period canal name")
	_check("Ново-Исакиевская" in city.address_at(Vector2(-315,-380)),"Period street name")
	var book: Dictionary = city.map_directory()
	menu._pause()
	menu._page("Карта")
	await process_frame
	var credited := false
	for label: Label in menu.find_children("*","Label",true,false):
		if label.is_visible_in_tree() and "© OpenStreetMap contributors" in label.text and "openstreetmap.org/copyright" in label.text:
			credited = true
	_check(credited, "Visible map attribution")
	_check(menu._map._plan._site_names.count("Городская дума") == 1, "Single Duma marker")
	_check(menu._map._plan._site_names.count("Александровский сад") == 1, "Single garden marker")
	for entry in [["Городская дума","Думская улица"],["Спас на Крови","Екатерининского канала"],
			["Спас Грибоедова","современный адрес: набережная канала Грибоедова"],
			["Невский 13","Чаплиных"],["Невский 17","Строгановский"],
			["Невский 28","Жуковской"],["Дом Зингера","Жуковской"],["Невский 30","Энгельгардта"],
			["Невский 39","Аничков дворец"],["Невский 41","Белосельских"],["Невский 48","Пассаж"],
			["Невский 56","Елисеева"],["Большая Морская 39","князя Львова"],
			["Малая Морская 24","Англия"],["Русский музей","Михайловский дворец"],
			["Спас на Крови","строится"],["Дворцовая 32","Эрмитажный театр"]]:
		var label: String = menu._map.search(entry[0],book)
		_check(entry[1] in label,"%s returned %s" % [entry[0],label])
	for pair in [["Знаменская площадь","Площадь Восстания"],["Николаевский вокзал","Московский вокзал"],
			["Екатерининский канал","Канал Грибоедова"]]:
		_check(book.has(pair[0]) and book.has(pair[1]) and book[pair[0]] == book[pair[1]],str(pair))
	menu._resume()
	await physics_frame
	var space: PhysicsDirectSpaceState3D = current_scene.get_world_3d().direct_space_state
	# Two traversable bridges, no hidden ground or third bridge at the mouth.
	for pair in [[-45.4,-636,true],[-45.4,-627,false],[-45.4,-607,false],[-45.4,-587.22,true],
			[-40.44,-580.74,false],[-34.24,-577.29,false]]:
		var v := Vector3(pair[0],0,pair[1])
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(v+Vector3.UP,v-Vector3.UP,1))
		_check(hit.is_empty() != pair[2],"Deck/water at "+str(v))
	# Existing doors, traffic and court arches are covered in test_capital1899.
	# Here sweep a full-width walking capsule down both banks and the axis
	# from the square through the central museum portico.
	var capsule := CapsuleShape3D.new()
	capsule.height = 1.8
	capsule.radius = .34
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = capsule
	query.collision_mask = 1
	var exclude: Array[RID] = []
	for npc in get_nodes_in_group(&"street_citizens"):
		exclude.append(npc.get_rid())
	for agent in current_scene.find_children("*","AnimatableBody3D",true,false):
		exclude.append(agent.get_rid())
	query.exclude = exclude
	for path in [[-48.4,-629,-596.3],[-42.25,-629,-596.3],[18.9,-475.7,-501.6]]:
		var n := ceili(absf(path[2]-path[1])*5)
		for index in n+1:
			var p := Vector3(path[0],1.18,lerpf(path[1],path[2],float(index)/n))
			query.transform = Transform3D(Basis.IDENTITY,p)
			var clear := space.intersect_shape(query,1).is_empty()
			var floor_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p,p-Vector3.UP*1.6,1,exclude))
			_check(clear and floor_hit and absf(floor_hit.position.y)<.2,"Passage at "+str(p))
			if not clear:
				break
	print("CENTER 1899: ",checks," checks, ",failures," failures")
	quit(int(failures > 0))
