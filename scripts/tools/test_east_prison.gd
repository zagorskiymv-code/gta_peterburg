extends SceneTree
## Use the production scene, guard rigs, collision masks, and timed streaming.
## godot --headless --path . --fixed-fps 60 --script res://scripts/tools/test_east_prison.gd
const PRISON = preload("res://scenes/city/east_prison.tscn")
const GEOMETRY = preload("res://scripts/world/district_geometry.gd")
const OFFSET := Vector3(158,0,-191)
var stage := Node3D.new()
var observer := Node3D.new()
var landmark: Node3D
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	root.add_child(stage)
	observer.position = OFFSET + Vector3(160,0,0)
	observer.add_to_group(&"district_explorer")
	stage.add_child(observer)
	GEOMETRY.collider(stage, "StreetApproach", OFFSET + Vector3(0,-0.13,3.8), Vector3(6,0.19,7.6))
	landmark = PRISON.instantiate()
	landmark.position = OFFSET
	stage.add_child(landmark)
	await _frames(3)
	_expect(get_nodes_in_group(&"east_prison_landmark") == [landmark], "landmark group")
	_expect(get_nodes_in_group(&"east_prison_guards").is_empty(), "distant arrival allocates no soldiers")
	var dressing := landmark.get_node("GuardroomDressing") as Node3D
	var lamp := dressing.get_node("GuardroomLamp") as OmniLight3D
	_expect(not dressing.visible and not lamp.is_visible_in_tree() and not lamp.shadow_enabled, "interior and local light culled from afar")
	var barred := landmark.get_node("Grilles_2_0") as MultiMeshInstance3D
	_expect(landmark.get("window_count") == landmark.get("grille_count") and landmark.get("window_count") > 160, "all windows barred")
	_expect(barred.multimesh.instance_count >= 800 and barred.visibility_range_end <= 80 and landmark.get("detail_batches") < 28, "near grille rods share one draw batch")
	print("Prison geometry: %d windows, %d near grille bars, %d box batches" % [landmark.get("window_count"),barred.multimesh.instance_count,landmark.get("detail_batches")])
	observer.position = OFFSET+Vector3(10,0,-20)
	await _frames(22)
	var guards := get_nodes_in_group(&"east_prison_guards")
	_expect(guards.size() == 5 and get_nodes_in_group(&"east_prison_interior_guards").size() == 2 and get_nodes_in_group(&"east_prison_yard_guards").size() == 3, "three yard and two interior soldiers are active")
	_expect(dressing.visible and lamp.is_visible_in_tree(), "guardroom dressing and light stream in")
	var initial := {}
	for guard: Node3D in guards:
		initial[guard.name] = guard.global_position
	await _frames(390)
	var moving_yard := 0
	var moving_hall := 0
	for guard: Node3D in guards:
		var g := landmark.to_local(guard.global_position)
		var d := (initial[guard.name] as Vector3).distance_to(guard.global_position)
		print("%s travel=%.2fm feet=%.3f" % [guard.name, d, g.y])
		_expect(absf(g.y - 0.025) < 0.025 and _clear(g), "soldier feet supported; body clear of masonry: %s"%guard.name)
		if d > 0.8:
			if guard.is_in_group(&"east_prison_interior_guards"):
				moving_hall += 1
			else:
				moving_yard += 1
	_expect(moving_yard == 2 and moving_hall == 1, "two yard and one interior soldier actually moved; two stay posted")
	for legs: Array in [[Vector3(0,0,3.5),Vector3(0,0,-10)], [Vector3(0,0,-10),Vector3(11.9,0,-10)], [Vector3(11.9,0,-10),Vector3(11.9,0,-24.4)]]:
		var traversable := true
		for i in 81:
			var p := (legs[0] as Vector3).lerp(legs[1], i/80.0)
			var ground := _hit(p+Vector3.UP*0.5,p-Vector3.UP*0.5)
			if ground.is_empty() or absf((ground.position as Vector3).y) > 0.07 or not _clear(p):
				traversable = false
				break
		_expect(traversable, "continuous supported capsule route %s → %s"%legs)
	_expect(not _clear(Vector3(4,0,-1.05)) and not _clear(Vector3(9.2,0,-18.62)), "gate wall and guardroom jamb block a body")
	var grille := _hit(Vector3(14.55,1.79,-22),Vector3(16,1.79,-22))
	var grille_ok := false
	if not grille.is_empty():
		var body := grille.collider as StaticBody3D
		var owner := body.shape_find_owner(grille.shape)
		grille_ok = str(body.shape_owner_get_owner(owner).name).begins_with("HallWindowGrille")
	_expect(grille_ok, "real collision across open barred window")
	_expect(_hit(Vector3(11.9,1.8,-22),Vector3(11.9,8,-22)).size() > 0 and _hit(Vector3(0,1.8,-11),Vector3(0,20,-11)).is_empty(), "roof over room; yard open to the sky")
	var roof := _hit(Vector3(10.3,25,-20),Vector3(10.3,0,-20))
	_expect(not roof.is_empty() and (roof.position as Vector3).y > 11.15 and (roof.normal as Vector3).y > 0.65, "rain intersects sloping roof above guardroom")
	var notch := _hit(Vector3(18,20,-22),Vector3(18,-1,-22))
	var arm := _hit(Vector3(18,20,-29),Vector3(18,-1,-29))
	_expect(not notch.is_empty() and (notch.position as Vector3).y < 0.1 and not arm.is_empty() and (arm.position as Vector3).y > 11, "cross-shaped silhouette has solid arm and open corner")
	observer.position = OFFSET + Vector3(140,0,0)
	await _frames(24)
	var garrison := landmark.get_node("Garrison") as Node3D
	_expect(not garrison.visible and not garrison.can_process() and not lamp.is_visible_in_tree(), "soldier AI, rigs and room lamp suspend when leaving")
	observer.position = OFFSET + Vector3(0,0,-6)
	await _frames(24)
	_expect(garrison.visible and garrison.can_process() and get_nodes_in_group(&"east_prison_guards") == guards, "re-entry wakes the same five soldiers")
	stage.free()
	await physics_frame
	print("EAST PRISON: %d failures"%failures)
	quit(int(failures > 0))

func _hit(a: Vector3,b: Vector3) -> Dictionary:
	return stage.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(OFFSET+a,OFFSET+b,1))

func _clear(feet: Vector3) -> bool:
	var cap := CapsuleShape3D.new()
	cap.radius = 0.32
	cap.height = 1.76
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = cap
	q.collision_mask = 1
	q.transform.origin = OFFSET + Vector3(feet.x,0.95,feet.z)
	return stage.get_world_3d().direct_space_state.intersect_shape(q,1).is_empty()

func _frames(n: int) -> void:
	for i in n:
		await physics_frame

func _expect(condition: bool,label:String) -> void:
	if not condition:
		failures += 1
		push_error(label)
	else:
		print("PASS: ",label)
