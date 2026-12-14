extends SceneTree

## Verify the production district with its real hero, vehicle, static world and city graph.
const Quarter := preload("res://scripts/world/palace_east_quarter.gd")
const Victoria := preload("res://scripts/vehicles/benz_victoria.gd")
var failures := 0
var checks := 0
var samples := 0
var space: PhysicsDirectSpaceState3D
var omit: Array[RID] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/world_scene"))
	await scene_changed
	for i in 8:
		await physics_frame
	var world := current_scene as Node3D
	var district := world.get_node("PalaceEastQuarter") as Node3D
	space = world.get_world_3d().direct_space_state
	for obj: CollisionObject3D in world.find_children("*","CollisionObject3D",true,false):
		if not obj is StaticBody3D or obj is AnimatableBody3D:
			omit.append(obj.get_rid())
	for lot: Array in Quarter.COURTS:
		var block := district.get_node(NodePath(lot[0])) as Node3D
		_expect(block.is_in_group(&"perimeter_courtyards") and block.has_meta(&"court_gate_outer"), "open perimeter court: "+str(block.name))
	# Probe four tyre offsets at each sampled metre; a hole/collision under a
	# single wheel is a failure even if the lane centre is perfectly supported.
	var circuit := [Vector2(68,-251.4),Vector2(193,-251.4),Vector2(193,-186),
			Vector2(97,-186),Vector2(97,-251.4),Vector2(126,-251.4),Vector2(126,-186)]
	for j in circuit.size()-1:
		var a: Vector2 = circuit[j]
		var b: Vector2 = circuit[j+1]
		var side := (b-a).normalized().orthogonal()
		for i in ceili(a.distance_to(b))+1:
			var middle := a.move_toward(b,float(i))
			for k: float in [-1.12,-0.65,0.65,1.12]:
				var p := middle + side*k
				var at := Vector3(p.x,0,p.y)
				var hit := _ray(at+Vector3.UP*0.35,at-Vector3.UP*0.24)
				_expect(not hit.is_empty() and absf(hit.position.y-Quarter.GRADE)<0.065
						and hit.normal.y>0.97, "Unsupported road at %s" % p)
				_expect(_ray(at+Vector3.UP*0.24, at+Vector3.UP*1.6).is_empty(),"Road obstruction at %s" % p)
				samples += 1
	# All perimeter streets and entry share just three render surfaces/physics meshes.
	for label: String in ["MillionnayaCarriageway","GraniteKerb","QuarterFootway"]:
		var mesh := district.get_node(label) as MeshInstance3D
		_expect(mesh.mesh.get_surface_count()==1 and district.has_node(label+"Collision"),
				"Batched street layer "+label)
	var city := world.get_node("CitySimulation")
	var path: PackedVector3Array = city.pathways.route(Vector3(49,0.06,-255),
			Vector3(158,0.06,-190.15),space)
	_expect(path.size()>=4,"Public footpath connects court / gate to the old square graph")
	var car := world.get_node("VehicleTrial/BenzVictoria") as Victoria
	car.global_position = Vector3(80,0.13,-251.4)
	car.rotation.y = -PI/2
	car.velocity = Vector3.ZERO
	car.set_driver_occupied(true)
	for tick in 780:
		car.set_drive_input(0.90,0.0,false)
		await physics_frame
		if car.global_position.x >= 115:
			break
	_expect(car.is_on_floor() and car.global_position.x>=115 and absf(car.global_position.z+251.4)<2,
			"Production Victoria drives through Millionnaya: %s"%car.global_position)
	car.set_drive_input(0,0,true)
	car.set_driver_occupied(false)
	var new_lamps := district.find_children("GasLamp*","Node3D",false,false).size()
	print("PALACE EAST QUARTER: ",Quarter.COURTS.size()," courts, ",new_lamps," street lamps, ",
			samples," tyre samples, graph ",path.size()," waypoints; car x=",snappedf(car.global_position.x,0.1),
			"; ", checks," checks, ",failures," failures")
	quit(int(failures>0))


func _ray(a: Vector3,b: Vector3) -> Dictionary:
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(a,b,1,omit))


func _expect(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		if failures < 12:
			printerr(message)
		failures += 1
