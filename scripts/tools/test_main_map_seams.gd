extends SceneTree

## godot --headless --fixed-fps 60 --script res://scripts/tools/test_main_map_seams.gd
## Verify real map search, sign orientation and Jolt approaches together instead
## of inferring walkability from the offline lot outlines.
var failures := 0
var checks := 0
var samples := 0
var omit: Array[RID] = []
var shape := PhysicsShapeQueryParameters3D.new()
var space: PhysicsDirectSpaceState3D


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ",label)


func _run() -> void:
	change_scene_to_file("res://scenes/world/petersburg_district.tscn")
	await scene_changed
	for tick in 8:
		await physics_frame
	var city := current_scene.get_node("Capital1899")
	var hud := current_scene.get_node("DistrictHUD")
	var menu := current_scene.get_node("PauseMenu")
	var book: Dictionary = city.map_directory()
	menu._pause()
	menu._page("Карта")
	await process_frame
	for entry in [["Думская улица","Думская улица"],["Михайловская улица","Михайловская улица"],
			["Невский 85","Николаевский вокзал"],["Невский 35","Гостиный двор"]]:
		var match_name: String = menu._map.search(entry[0],book)
		_check(entry[1] in match_name,"%s -> %s" % [entry[0], match_name])
	_check(book.get("Николаевский вокзал · современный адрес: Невский проспект 85")==book["Николаевский вокзал"],
			"The station address and its marker must agree")
	menu._resume()
	await physics_frame
	for name in ["Думская улица","Михайловская улица","Знаменская площадь",
			"Знаменская улица","Владимирский проспект","Верхний Лебяжий мост",
			"Дворцовый мост","Троицкий мост","Николаевский вокзал"]:
		var at: Vector2 = book[name]
		_check(hud._area_at(Vector3(at.x,0,at.y))==name,"Map/HUD disagreement at "+name)
	for item in [[14,-436,"Невский проспект"],[55.65,-407,"Садовая улица"],[18.9,-489,"Михайловская площадь"],
			[166,-367,"Николаевский вокзал"],[166,-376,"Знаменская площадь"]]:
		_check(hud._area_at(Vector3(item[0],0,item[1]))==item[2],"Intersection "+str(item))

	space = city.get_world_3d().direct_space_state
	omit.append(current_scene.get_node("PlayerSpawn/Player").get_rid())
	for npc in get_nodes_in_group(&"street_citizens"):
		omit.append(npc.get_rid())
	for body in current_scene.find_children("*","AnimatableBody3D",true,false):
		omit.append(body.get_rid())
	var capsule := CapsuleShape3D.new()
	capsule.height = 1.8
	capsule.radius = .34
	shape.shape = capsule
	shape.collision_mask = 1
	shape.exclude = omit

	_check(book["Наплавной Дворцовый мост"]==book["Дворцовый мост"],"Palace Bridge search")
	for name in ["Дворцовый мост","Троицкий мост","Верхний Лебяжий мост"]:
		for row in city.survey.street_names:
			if row[0]!=name:
				continue
			for i in range(1,row[2].size()):
				var start: Array = row[2][i-1]
				var end: Array = row[2][i]
				var a := Vector3(start[0],0,start[1])
				var b := Vector3(end[0],0,end[1])
				var side := a.direction_to(b).cross(Vector3.UP)
				for offset in [-2.,0.,2.]:
					_walk(a+side*offset,b+side*offset)

	# Walk from north of Nevsky into the Sukhonnaya gallery from both
	# directions. Sweep through every bay, not just between two piers.
	var crossing := Vector3(14,0,-436)
	var west := Vector3(9.4,0,-418)
	_walk(Vector3(21.85,0,-460),crossing)
	_walk(crossing,west)
	_walk(west,Vector3(7,0,-410))
	var center: Vector2 = book["Гостиный двор · Невский проспект 35"]
	var gallery := Transform3D(Basis(Vector3.UP,PI-atan(3.0/13)),Vector3(center.x,0,center.y))
	_walk(west,gallery*Vector3(16,0,12.58))
	_walk(gallery*Vector3(16,0,12.58),gallery*Vector3(-16,0,12.58))
	var east := Vector3(55.65,0,-407)
	_walk(gallery*Vector3(-16,0,12.58),east)
	_walk(east,Vector3(61.45,0,-424.88))
	for i in range(-7,7):
		var x := (i+.5)*2.4
		_walk(gallery*Vector3(x,0,16.3),gallery*Vector3(x,0,12.58))

	# Forecourt -> doors. Station entrance and tower face north, not the
	# tracks or the present-day annex. Probe actual solids over the bays.
	var station: Vector2 = book["Николаевский вокзал"]
	var square: Vector2 = book["Знаменская площадь"]
	var doors := 0
	for door: Transform3D in city.front_doors:
		var at := Vector2(door.origin.x,door.origin.z)
		# Sweep the same body through every street and courtyard approach.
		var entry := Vector3(at.x,0,at.y)
		_walk(entry+door.basis.z*.48,entry+door.basis.z*1.25)
		if absf(at.x-station.x)>2 or absf(at.y-(station.y-6.5))>.01:
			continue
		doors += 1
		_check(door.basis.z.dot(Vector3.FORWARD)>.999,"Wrong side of station")
		_walk(Vector3(square.x,0,square.y),door*Vector3(0,0,.62))
	_check(doors==3,"Three entry bays under the clock")
	_check(_roof(166,-364)>14.,"Two-stage station clock tower")
	for side in [-1,1]:
		var wing := _roof(166+side*7,-364)
		var end := _roof(166+side*12.5,-364)
		_check(wing>7. and wing<7.5 and end>8. and end<8.5,"Pavilion over two-storey wing")
	print("MAIN MAP SEAMS: ",checks," checks, ",samples," capsule samples, ",failures," failures")
	quit(1 if failures else 0)


func _roof(x: float, z: float) -> float:
	var query := PhysicsRayQueryParameters3D.create(Vector3(x,23,z),Vector3(x,-1,z),1,omit)
	return space.intersect_ray(query).get("position",Vector3.ZERO).y


func _walk(a: Vector3, b: Vector3) -> void:
	var n := ceili(a.distance_to(b)*5)
	for i in n+1:
		var p := a.lerp(b,float(i)/n)
		shape.transform = Transform3D(Basis.IDENTITY,p+Vector3.UP*1.14)
		var ray := PhysicsRayQueryParameters3D.create(p+Vector3.UP,p-Vector3.UP,1,omit)
		var hit := space.intersect_ray(ray)
		samples += 1
		if hit.is_empty() or absf(hit.position.y)>.22 or not space.intersect_shape(shape,1).is_empty():
			_check(false,"Blocked or ungrounded approach at "+str(p))
			return
	_check(true,"Open approach")
