extends "res://scripts/tools/test_center_1899.gd"

## Test the assembled Jolt world, not just generated dimensions.
var space: PhysicsDirectSpaceState3D
var omit: Array[RID] = []
var passages := 0


func _ray(a: Vector3,b: Vector3) -> Dictionary:
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(a,b,1,omit))


func _point(p: Array) -> Vector3:
	return Vector3(p[0],0,p[1])


func _vault(name: String, pose: Transform3D, width: float, depth: float, spring: float, rise: float) -> void:
	passages += 1
	for fraction in [-.82,-.5,0.,.5,.82]:
		var x: float = width*.5*fraction
		var expected := spring+rise*sqrt(1.-fraction*fraction)
		for dz in [-.42,0.,.42]:
			var p := pose*Vector3(x,.66,depth*dz)
			var ceiling := _ray(p,p+Vector3.UP*6)
			_check(not ceiling.is_empty() and absf(ceiling.position.y-expected)<.025,
					"%s vault at %s expected %.3f, got %s" % [name,p,expected,ceiling.get("position")])
		var start := pose*Vector3(x,1.82,-depth*.5-.17)
		var end := pose*Vector3(x,1.82,depth*.5+.17)
		_check(_ray(start,end).is_empty(),name+" blocked at "+str(start))
	for side in [-1,1]:
		var center := pose*Vector3(0,1.2,0)
		var hit := _ray(center,pose*Vector3(side*(width*.5+.6),1.2,0))
		_check(not hit.is_empty() and absf(center.distance_to(hit.position)-width*.5)<.24,
				name+" missing jamb "+str(side))


func _run() -> void:
	change_scene_to_file(DISTRICT)
	await scene_changed
	for tick in 9:
		await physics_frame
	var city := current_scene.get_node("Capital1899")
	space = city.get_world_3d().direct_space_state
	omit.append(current_scene.get_node("PlayerSpawn/Player").get_rid())
	for group in [&"street_citizens",&"capital_residents",&"traffic_road_agents"]:
		for npc in get_nodes_in_group(group):
			omit.append(npc.get_rid())
	var plan: Dictionary = city.survey
	_check_shells(city)
	_vault("Galernaya",Transform3D(Basis(Vector3.UP,PI/2),Vector3(-312,0,-420)),11.4,6.,3.2,3.15)
	var terrace := _ray(Vector3(-74,8,-614),Vector3(-74,0,-614))
	_check(not terrace.is_empty() and absf(terrace.position.y-4.28)<.03,"Small Hermitage terrace")
	for lot in plan.courts+[plan.palaces[2]]:
		var yard := Transform3D(Basis(Vector3.UP,lot[4]),_point(lot))
		var special: bool = lot.size()>10 and lot[10]=="maslennikov"
		var depth := 3.85 if special else 4.1
		var gate := yard.translated_local(Vector3(0,0,(lot[3]-depth)*.5))
		if special:
			_vault("Maslennikov",gate,3.84,depth,2.04,1.53)
		else:
			_vault("Court "+str(yard.origin),gate,4.4,depth,1.98,1.38)
			var side_levels := int(lot[8]) if lot.size()>8 else int(lot[5])
			var back_levels := int(lot[9]) if lot.size()>9 else int(lot[5])
			for side in [-1,1]:
				_height(gate*Vector3(side*(lot[2]+4.4)*.25,0,0),lot[5])
				_height(yard*Vector3(side*(lot[2]-depth)*.5,0,0),side_levels)
			_height(yard*Vector3(0,0,-(lot[3]-depth)*.5),back_levels)
		_check(_ray(yard.origin+Vector3.UP*1.9,yard.origin+Vector3.UP*24).is_empty(),
				"Roof across court "+str(yard.origin))
	for p in plan.gates:
		_vault("Fort "+str(p),Transform3D(Basis(Vector3.UP,p[2]),_point(p)),5.,3.8,2.93,1.82)
	var book: Dictionary = city.map_directory()
	for spec in plan.fort_buildings:
		var name: String = spec[2]
		_check(book.has(name),name+" missing from atlas")
		var roof := city.get_node("FortRoof"+str(int(spec[1]))) as MeshInstance3D
		var surfaces := roof.mesh.surface_get_arrays(0)
		var normals: PackedVector3Array = surfaces[Mesh.ARRAY_NORMAL]
		for normal in normals:
			_check(normal.is_finite() and normal.y>.3,name+" inverted roof")
		var edge := int(spec[5])
		if edge<0:
			continue
		var next: int = (edge+1)%spec[3].size()
		var a := _point(spec[3][edge])
		var b := _point(spec[3][next])
		var outward := Vector3.UP.cross(a.direction_to(b))
		var mid := (a+b)*.5
		var depth := (mid-_point(spec[4][edge])).dot(outward)
		var pose := Transform3D(Basis.looking_at(-outward),mid-outward*depth*.5)
		_vault(name,pose,3.2,depth,2.13,1.18)
		var lot: Array = plan.fort_houses[spec[0]]
		var center := _point(lot)+Vector3.UP
		_check(_ray(center,center+Vector3.UP*18).is_empty(),name+" filled yard")
		_check(_ray(pose*Vector3(0,1.,depth*.5+.4),pose*Vector3(0,1.,-depth*.5-1.)).is_empty(),name+" closed")
	_check(passages==plan.courts.size()+9,"Missing passage")
	print("VAULTS: ",passages," passages, ",checks," checks, ",failures," failures")
	quit(int(failures>0))


func _check_shells(city) -> void:
	var walls := 0
	var sites: Dictionary = city.AddressBook.data.sites
	for key in sites:
		var record: Dictionary = sites[key]
		var parent: Node = city.get_node("CentralFrontages/Site"+key)
		var count := 0
		for child in parent.get_children():
			if child is StaticBody3D:
				count += 1
		var expected := 0
		for raw in record.walls:
			var ring := PackedVector3Array()
			for i in range(0,raw.size(),2):
				ring.append(Vector3(raw[i],1.2,raw[i+1]))
			for i in ring.size():
				var a := ring[i-1]
				var b := ring[i]
				if a.distance_to(b)<.01:
					continue
				expected += 1
				var mid := (a+b)*.5
				# Exterior and courtyard rings have opposite winding.
				var outward := Vector3.UP.cross(a.direction_to(b))
				var hit := _ray(mid+outward*.18,mid-outward*.22)
				_check(not hit.is_empty(),"%s missing wall at %s" % [key,mid])
		_check(count==expected,"%s has %s colliders for %s walls" % [key,count,expected])
		walls += count
	var ordinary := 0
	for lot in city.survey.lots:
		if lot.slice(0,2)==city.survey.replaced_island_house:
			continue
		_height(_point(lot),lot[5])
		ordinary += 1
	print("Surveyed ",walls," wall segments on ",sites.size()," sites and ",ordinary," ordinary heights")


func _height(center: Vector3,levels: int) -> void:
	var high := levels*3.23+.565
	var roof := _ray(center+Vector3.UP*(high+1),center+Vector3.UP*(high-1))
	_check(not roof.is_empty() and absf(roof.position.y-high)<.015,
			"Storey count at %s expected cornice %.2f got %s" % [center,high,roof.get("position")])
