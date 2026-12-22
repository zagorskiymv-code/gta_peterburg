extends SceneTree

## godot --headless --path . --fixed-fps 60 --script res://scripts/tools/test_capital1899.gd
const Victoria = preload("res://scenes/vehicles/benz_victoria.tscn")
var failures := 0
var city: Node3D
var player: CharacterBody3D


func _initialize() -> void:
	_run.call_deferred()


func _expect(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL ",label)


func _run() -> void:
	change_scene_to_file("res://scenes/world/petersburg_district.tscn")
	await scene_changed
	for tick in 10:
		await physics_frame
	city = current_scene.get_node("Capital1899")
	player = current_scene.get_node("PlayerSpawn/Player")
	var marks := current_scene.get_node("Landmarks")
	var column: Vector3 = marks.get_node("PalaceSquare/AlexanderColumn").global_position
	var isaac: Vector3 = marks.get_node("SaintIsaacsCathedral").global_position
	_expect(isaac.x < column.x and isaac.z > column.z,"Isaac southwest")
	_expect(marks.get_node("Admiralty").position.x < marks.get_node("WinterPalace").position.x,"Admiralty west")
	_expect(city.get_node("Peter").position.z < isaac.z,"Peter on river side")
	_expect(city.DESTINATIONS["Казанский собор"].y > -449,"Kazan south of Nevsky")
	var hud := current_scene.get_node("DistrictHUD")
	for sample in [[-159,-761,"Заячий остров"],[-151,-829,"Кронверк"],[-236,-584,"Дворцовый мост"],
			[-28,-693,"Троицкий мост"],[-65,-793,"Иоанновский мост"],[-49,-408,"Казанский собор"]]:
		var district: String = hud._area_at(Vector3(sample[0],0,sample[1]))
		_expect(district.begins_with(sample[2]),"Area "+district+" at "+str(sample))
	var directory: Dictionary = city.map_directory()
	for title in ["Кирилловская улица","Новгородская улица","10-я Рождественская улица"]:
		_expect(directory.has(title),"Missing destination "+title)
	var east: Node3D = city.get_node("CentralFrontages/EastPeski")
	_expect(east.get_child_count() >= 99,"East Peski housing")
	for key in city.AddressBook.data.peski:
		var house: Node3D = east.get_node("Peski"+key)
		var walls := house.find_children("*","StaticBody3D",false,false)
		_expect(walls.size() >= 3,"Missing collision walls "+key)
		var center: Array = city.AddressBook.data.peski[key].center
		for wall in walls:
			_expect(wall.global_position.distance_to(Vector3(center[0],0,center[1])) < 80,"Misplaced wall "+key)
	for title in ["Полтавская улица","Гончарная улица","1-я Рождественская улица","2-я Рождественская улица",
			"8-я линия В.О.","9-я линия В.О.","10-я линия В.О.","11-я линия В.О.","Большой проспект В.О."]:
		var p: Vector2 = directory[title]
		_expect(hud._area_at(Vector3(p.x,0,p.y)) == title,"Street name at "+title)
	var basin: MeshInstance3D = city.get_node("NevaBasin")
	_expect(absf(basin.position.x-basin.mesh.size.x*.5-city.survey.basin_west) < .001,"Western water edge")
	_expect(absf(basin.position.x+basin.mesh.size.x*.5-353) < .001,"Existing east seam")
	for span in city.survey.north_links:
		var center := Vector3((span[1]+span[3])*.5,0,(span[2]+span[4])*.5)
		_expect(hud._area_at(center) == span[0],"Bridge area "+span[0])
		_expect(directory.has(span[0]),"Bridge search "+span[0])
	for sample in [[-483,-827,"Петровский остров"],[-346,-745,"Ватный остров"],
			[-404,-759,"Тучков буян"],[-26,-804,"Троицкая площадь"],
			[86,-819,"Выборгская сторона"],[-362,-474.5,"Николаевский мост"]]:
		_expect(hud._area_at(Vector3(sample[0],0,sample[1])) == sample[2],"Delta area "+sample[2])
	for address in ["Исаакиевская площадь 6","Сенатская площадь 1","Почтамтская улица 2/9",
			"Большая Морская улица 39","Невский проспект 28","Невский проспект 48",
			"Университетская набережная 3 литБ","набережная канала Грибоедова 2б литА"]:
		_expect(directory.keys().any(func(label): return label.ends_with(address)),address)
	_expect(city.address_at(Vector2(-269,-319))=="Исаакиевская площадь 6","Palace frontage")
	var income_name := "Доходный дом князя П. С. Оболенского · Мытнинская набережная 3"
	_expect(directory.has(income_name), "1899 income house on the Mytninskaya quay")
	_expect(hud._area_at(Vector3(-269,0,-333)).begins_with("Синий мост"),"Blue Bridge")
	_expect(city.get_node("Peter").position.z < -450,"Senate Square")
	_expect(isaac.z < city.POSITIONS.SaintIsaacGarden.y and city.POSITIONS.SaintIsaacGarden.y < -333,"Garden north of Blue Bridge")
	var menu := current_scene.get_node("PauseMenu")
	menu._pause()
	menu._page("Карта")
	await process_frame
	for pair in [["Матисов остров","Матисов остров"],["Типография Академии наук","Типография Академии наук"],
			["Полтавская улица","Полтавская улица"],["11-я линия В.О.","11-я линия В.О."],
			["Невский 28","Дом Зингера"],["Исаакиевская площадь 6","Мариинский дворец"],
			["Сенатская площадь 3","Синод"],["Кунсткамера","Университетская набережная"],
			["Академия художеств","Университетская набережная 17"],
			["Ватный остров","Ватный остров"],["Таможня","Тучкова набережная 4"],
			["Макарова 4","Портовая таможня"],["Литейный мост","Литейный мост"],
			["Александровский мост","Александровский мост"],["Спасский остров","Спасский остров"]]:
		var match_name: String = menu._map.search(pair[0],directory)
		_expect(pair[1] in match_name, "Main map search %s produced %s" % [pair[0],match_name])
	for label in ["1-й Адмиралтейский остров", "2-й Адмиралтейский остров", "Казанский остров",
			"Спасский остров", "остров Летний Сад", "Васильевский остров", "Артиллерийский остров",
			"Заячий остров", "Тучков буян", "Петровский остров", "Петербургский остров"]:
		_expect(menu._map.search(label, directory) == label, "Island search: " + label)
	menu._resume()
	var interior := current_scene.get_node("DistrictInteriors")
	for path in ["WinterPalace","SaintIsaacsCathedral"]:
		var door: Node3D = marks.get_node(path+"/InteriorDoor")
		player.respawn_at(door.global_position)
		await _use()
		_expect(interior._inside,"Enter "+path)
		await _use()
		_expect(not interior._inside and player.global_position.distance_to(door.global_position)<4,"Leave "+path)
	# Sample the lanes against permanent geometry without counting passing vehicles.
	var omit: Array[RID] = [player.get_rid()]
	for agent in current_scene.find_children("*","AnimatableBody3D",true,false):
		omit.append(agent.get_rid())
	for npc in get_nodes_in_group(&"street_citizens"):
		omit.append(npc.get_rid())
	# Walk both timber footways over the Pryazhka.
	_scan([[-391,-326.2],[-415,-326.2]],omit,[-3.8,3.8])
	# North gate, Lower Swan Bridge, castle arch and the two pavements
	# of the embankment across the Swan Canal and Fontanka.
	_scan([[29,-644],[29,-592],[9,-592]],omit,[-.48,0.,.48])
	_scan([[49,-540],[49,-519]],omit,[-.7,0.,.7])
	for side in [-1,1]:
		var dz: float = side*5.0
		_scan([[12,-643+dz],[19,-644+dz],[61,-647+dz],[78,-645+dz]],omit,[0.])
	# Inspect the actual door poses, including secondary court wings and
	# manually placed houses at the junctions with the campaign district.
	_expect(city.front_doors.size() >= city.survey.lots.size()+5*city.survey.courts.size(),"Door inventory")
	for door: Transform3D in city.front_doors:
		var a := door*Vector3(0,0,.4)
		var b := door*Vector3(0,0,1.25)
		_scan([[a.x,a.z],[b.x,b.z]],omit,[-.26,0.,.26])
	print("Checked ",city.front_doors.size()," facades")
	_expect(city.survey.columns.size()==96,"Kazan colonnade")
	_expect(city.survey.gates.size()==5,"Fortress passages")
	for lane in city.survey.fort_lanes + city.survey.moat_walks:
		_scan(lane,omit,[-.85,0.,.85])
	# Local axes of the two arcades and both cathedral entrances.
	var pose: Array = city.survey.kazan
	for line in [[[0,-28],[0,-9.6]], [[-21,0],[-17.35,0]],
			[[-16.85,-28],[-16.85,-24],[-16.33,-22]], [[16.85,-28],[16.85,-24],[16.33,-22]]]:
		var points := []
		for pt in line:
			var p := Vector2(pose[0],pose[1])+Vector2(pt[0],pt[1]).rotated(-pose[2])
			points.append([p.x,p.y])
		_scan(points,omit,[-.32,0.,.32])
	for side in [-1,1]:
		var aisle := []
		for i in 28:
			var angle: float = side*(1.34-.036*i)
			var p := Vector2(pose[0],pose[1])+Vector2(17.25*sin(angle),17.25*cos(angle)-27.4).rotated(-pose[2])
			aisle.append([p.x,p.y])
		_scan(aisle,omit,[-.3,0.,.3])
	var residents := get_nodes_in_group(&"capital_residents")
	_expect(residents.size()>=190,"Original resident count")
	# The centreline ray can skim a kerb post or pass above a bench. Also
	# test the production capsule across each route, allowing for the
	# shallow 12 cm pavement lip between adjacent collision sheets.
	var capsule := PhysicsShapeQueryParameters3D.new()
	capsule.collision_mask = 1
	capsule.exclude = omit
	var probes := 0
	var space := city.get_world_3d().direct_space_state
	for npc in residents:
		var path := []
		for pt in npc.route.curve.point_count:
			var p: Vector3 = npc.route.curve.get_point_position(pt)
			path.append([p.x,p.z])
		_scan(path,omit,[0.])
		var body := npc.get_node("CollisionShape3D") as CollisionShape3D
		capsule.shape = body.shape
		for i in range(1, path.size()):
			var a := Vector3(path[i-1][0],.16,path[i-1][1])
			var b := Vector3(path[i][0],.16,path[i][1])
			var steps := maxi(1,ceili(a.distance_to(b)/.32))
			for j in steps+1:
				var pos := a.lerp(b,float(j)/steps)
				capsule.transform = Transform3D(Basis.IDENTITY,pos+body.position)
				probes += 1
				if not space.intersect_shape(capsule,1).is_empty():
					_expect(false,"Blocked pedestrian route %s at %s" % [npc.name,pos])
					break
	print("Checked ",probes," capsule positions on ",residents.size()," itineraries")
	for lot in city.survey.courts:
		var gate: Vector2 = Vector2(lot[0],lot[1])+Vector2(sin(lot[4]),cos(lot[4]))*(lot[3]*.5+.5)
		_scan([[lot[0],lot[1]],[gate.x,gate.y]],omit,[-.6,0.,.6])
	for stair in city.survey.stairs:
		var last_height := 0.
		for i in 15:
			var site := Vector3(stair[0],0,stair[1])+Vector3(sin(stair[2]),0,cos(stair[2]))*(.18+i*.36)
			var floor_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(site+Vector3.UP,site-Vector3.UP*2.6,1,omit))
			_expect(not floor_hit.is_empty() and absf(floor_hit.position.y-last_height)<.19,"Quay stair at "+str(site))
			if floor_hit:
				last_height = floor_hit.position.y
	var routes: Array = city.survey.paths.duplicate()
	routes.append_array([[[-72,-299],[-72,-251]],[[68,-313],[68,-251]],[[-39,-281],[-39,-300]],[[20,-179],[20,-342]],[[197,-251],[197,-303]],[[-39,-283],[20,-283]]])
	routes.append_array([[[97,-186],[97,-126],[193,-126],[193,-188],[254,-188]],
			[[125.5,-186],[125.5,-126]],[[125,-151],[193,-151]],[[97,-126],[97,-65]],
			[[149,-126],[149,-65]],[[193,-126],[193,-65]],[[97,-87],[193,-87]]])
	for line in routes:
		_scan(line,omit)
	print("Sampled ",routes.size()," streets and connections")
	await _exchange_steps()
	for node in current_scene.find_children("*","Node",true,false):
		node.set_physics_process(false)
		node.set_process(false)
	var lines := [[-336,-420,-302,-420],[-269,-344,-269,-323],[-16,-639,-39,-784],[-249,-589,-194,-566],[84,-420,66,-378],[-208,-487,104,-415],[-208,-487,-39,-300],[-208,-487,-163,-299],
			[197,-349,197,-254],[20,-342,20,-193],[-39,-282,-39,-299],[97,-186,97,-126],
			[-90,-215,-245,-271.36],[-245,-271.36,-280,-278],[-72,-299,-72,-252],[68,-313,68,-252],[-304,-443,-420,-506],[193,-188,254,-188],[149,-126,149,-65]]
	# Exercise the new or re-decked bridges with the stock car, not just rays.
	lines.append_array([[-466.7,-661,-456.85,-689],[-456.85,-689,-428,-811],[-428,-811,-477,-823],[-302,-639,-308,-758],
			[-2,-839.273,58,-834.909],[136,-638,122,-781]])
	# Winter Canal: Embankment and Millionnaya; Sadovaya between the two arches.
	lines.append_array([[-60,-634.24,-31,-637.82],[-53.5,-584.2,-39,-589.6],[74.29,-480.45,61.45,-424.88]])
	# Compressed city: approach the castle, cross both rivers from the
	# Summer Garden and continue from First Line to the Tuchkov approach.
	lines.append_array([[60,-517.82,74.29,-480.45],[61.45,-424.88,50.5,-383],
			[-32,-339,-69,-332.8],[-367,-522,-430,-673.8],[-438,-681.7,-458.35,-684.732],
			[46.5,-558.45,46.5,-588],[46.5,-588,85,-579.35],[85,-579.35,93.4,-559]])
	# Every straight section added beyond the frozen street survey must
	# also pass with an actual car. Test outgoing and return journeys.
	var old_drives := lines.size()
	for i in range(int(city.survey.core_paths),city.survey.paths.size()):
		var path: Array = city.survey.paths[i]
		for k in range(1,path.size()):
			var a: Array = path[k-1]
			var b: Array = path[k]
			lines.append([a[0],a[1],b[0],b[1]])
	_expect(lines.size()>old_drives,"No new streets to drive")
	print("Driving ",lines.size()-old_drives," new straights both ways")
	# Also traverse the aligned intersections without stopping.
	lines.append_array([[-372,-326.2,-425,-326.2],[-420,-346,-496,-346],[-467,-362,-467,-305]])
	for reverse in [false,true]:
		await _drive(lines,reverse)
	print("CAPITAL: ",failures," failures")
	quit(int(failures>0))


func _exchange_steps() -> void:
	# Approach the eastern platform on foot with the stock CharacterBody
	# step code; a decorative but unclimbable staircase is not sufficient.
	player.respawn_at(Vector3(-279.37,.17,-597))
	player.camera_yaw = PI*.5
	for tick in 17:
		await physics_frame
	Input.action_press(&"move_forward")
	for tick in 152:
		await physics_frame
	Input.action_release(&"move_forward")
	# The top of the granite platform is 0.995 m, not a metre marker.
	_expect(player.is_on_floor() and player.global_position.x < -281.62
			and absf(player.global_position.y-.995)<.030, "Exchange stair " + str(player.global_position))


func _use() -> void:
	for tick in 10:
		await physics_frame
	var event := InputEventKey.new()
	event.physical_keycode = KEY_F
	event.pressed = true
	root.push_input(event)
	for tick in 24:
		await physics_frame


func _scan(line: Array, omit: Array[RID], offsets: Array = [-1.25,0.,1.25]) -> void:
	var space := city.get_world_3d().direct_space_state
	for i in range(1,line.size()):
		var a := Vector2(line[i-1][0],line[i-1][1])
		var b := Vector2(line[i][0],line[i][1])
		for offset: float in offsets:
			for j in range(ceili(a.distance_to(b)*2)+1):
				var p := a.move_toward(b,j*.5)+a.direction_to(b).orthogonal()*offset
				var pos := Vector3(p.x+.009,0,p.y+.007)
				if line == city.survey.bridge:
					var d := minf(a.distance_to(p),b.distance_to(p))
					pos.y = .045+3.6*sin(PI*.5*minf(1.,d/50.))
				elif p.y>=-76 and absf(p.x-149)<2:
					pos.y = preload("res://scripts/world/street_relief.gd").rise(p.y,[Vector3(-76,-36,.39)])
				var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(pos+Vector3.UP*2,pos-Vector3.UP*.6,1,omit))
				var front := pos+Vector3.UP*1.1
				var wall := space.intersect_ray(PhysicsRayQueryParameters3D.create(front,front+Vector3(b.x-a.x,0,b.y-a.y).normalized()*.51,1,omit))
				if hit.is_empty() or absf(hit.position.y-pos.y)>.22 or wall:
					_expect(false,"Street at %s, %s" % [p,wall.get("collider",hit.get("collider"))])
					return


func _drive(lines: Array, reverse: bool) -> void:
	var cars := {}
	for line in lines:
		var a := Vector3(line[0],.17,line[1])
		var b := Vector3(line[2],.17,line[3])
		var begin := b if reverse else a
		var goal := a if reverse else b
		var car := Victoria.instantiate()
		root.add_child(car)
		for body in city.find_children("*","AnimatableBody3D",true,false):
			car.add_collision_exception_with(body)
		for other in cars:
			car.add_collision_exception_with(other)
		for group in [&"street_citizens",&"traffic_road_agents"]:
			for body in get_nodes_in_group(group):
				car.add_collision_exception_with(body)
		car.add_collision_exception_with(player)
		car.reset_drive(Transform3D(Basis.looking_at(begin.direction_to(goal)),begin))
		cars[car] = [begin,goal]
	for tick in 20:
		await physics_frame
	for car in cars:
		car.set_drive_input(1,0,false)
	for tick in 4800:
		await physics_frame
		for car in cars.keys():
			var a: Vector3 = cars[car][0]
			var b: Vector3 = cars[car][1]
			if (car.global_position-a).dot(a.direction_to(b))>=a.distance_to(b)-.4 and car.is_on_floor():
				cars.erase(car)
				car.free()
		if cars.is_empty():
			break
	for car in cars:
		_expect(false,"Drive %s blocked at %s" % [cars[car],car.global_position])
		car.free()
