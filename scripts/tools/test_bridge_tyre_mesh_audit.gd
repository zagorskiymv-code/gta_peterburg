extends SceneTree

## The measurement uses visible torus vertices, not suspension values or hull
## bounds. Compare to the tangent plane of the production deck hit below each
## wheel centre. Only moving wheels on grounded, inclined parts of the fixed
## southern bridge/arched crossing are measured (not intentional jump frames).
const VICTORIA := preload("res://scenes/vehicles/benz_victoria.tscn")
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/world_scene"))
	await scene_changed
	var world := current_scene
	world.get_node("DistrictTraffic").process_mode = Node.PROCESS_MODE_DISABLED
	for road_user in get_nodes_in_group(&"traffic_road_agents"):
		road_user.queue_free()
	await process_frame
	await physics_frame
	var car = VICTORIA.instantiate()
	world.add_child(car)
	# Isolate wheel/deck contact from random pedestrians crossing the test line.
	for walker in world.find_children("*","CharacterBody3D",true,false):
		if walker != car:
			car.add_collision_exception_with(walker)
	var baseline := "baseline" in OS.get_cmdline_user_args()
	await _measure(car,Vector3(40,0.12,66.37),71.0,1.0,"southern_east",baseline)
	await _measure(car,Vector3(71,0.12,69.63),40.0,-1.0,"southern_west",baseline)
	await _measure(car,Vector3(43,0.13,-27),66.0,1.0,"arched_east",baseline)
	print("BRIDGE TYRE MESH AUDIT: ",failed," failures")
	quit(int(failed>0))

func _measure(car, start: Vector3, end_x: float, sign_x: float, tag: String, baseline: bool) -> void:
	car.reset_drive(Transform3D(Basis.looking_at(Vector3.RIGHT*sign_x),start))
	for i in 18: await physics_frame
	car.set_drive_input(1,0,false)
	var rims: Array[MeshInstance3D] = []
	var tyre_vertices: Array[PackedVector3Array] = []
	for n in car.model.find_children("SolidRubberTyre*","MeshInstance3D",true,false):
		var tyre := n as MeshInstance3D
		rims.append(tyre)
		tyre_vertices.append(tyre.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX])
	var dist := PackedFloat32Array()
	var by_wheel := [0,0,0,0]
	var frames := 0
	var max_pitch: float = 0.0
	for tick in 780:
		await physics_frame
		if sign_x*(float(car.global_position.x)-end_x)>=0: break
		if tick%4 or not car.is_on_floor() or absf(car.drive_speed)<0.25: continue
		var used := false
		for i in rims.size():
			var rim := rims[i]
			var center := rim.global_position
			var q := PhysicsRayQueryParameters3D.create(center+Vector3.UP*0.04,center-Vector3.UP*1.6,1,[car.get_rid()])
			var hit: Dictionary = car.get_world_3d().direct_space_state.intersect_ray(q)
			if hit.is_empty() or not (str(hit.collider.get_path()).contains("SouthernCanalBridge") or str(hit.collider.get_path()).contains("StoneBridge")): continue
			var normal: Vector3 = hit.normal
			if normal.y < 0.7 or normal.y>0.9996: continue
			var plane_p: Vector3 = hit.position
			var local_n := rim.global_basis.transposed()*normal
			var minimum := INF
			for v in tyre_vertices[i]:
				minimum=minf(minimum,local_n.dot(v))
			var signed_gap := normal.dot(center-plane_p)+minimum
			max_pitch=maxf(max_pitch,rad_to_deg(acos(clampf(normal.y,-1,1))))
			dist.append(absf(signed_gap))
			by_wheel[i]+=1
			used=true
		if used: frames+=1
	car.set_drive_input(0,0,true)
	var reached := sign_x*(float(car.global_position.x)-end_x)>=-0.18
	if sign_x*(float(car.global_position.x)-end_x)<-0.18:
		var obstacle := KinematicCollision3D.new()
		if car.test_move(car.global_transform,Vector3.RIGHT*sign_x*.55,obstacle):
			print("  STOP_BY ",obstacle.get_collider().get_path()," norm=",obstacle.get_normal())
		print("  engine=",car.damage.engine," forward_mps=",car.drive_speed)
	dist.sort()
	var p95 := dist[clampi(ceili(dist.size()*.95)-1,0,dist.size()-1)] if not dist.is_empty() else 9.0
	var worst := dist[-1] if not dist.is_empty() else 9.0
	print("WHEEL_AUDIT ",tag," reached=",reached," end=",car.global_position," moving_frames=",frames," tyre_samples=",by_wheel," deck_max_deg=",max_pitch," abs_gap_p95_mm=",p95*1000," abs_gap_max_mm=",worst*1000)
	if rims.size()!=4 or not reached or frames<20 or dist.size()<75 or by_wheel.min()<10 or (not baseline and p95>.025):
		failed+=1
		printerr("FAIL geometry/drive contact tolerance on ",tag)
