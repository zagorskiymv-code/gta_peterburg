extends SceneTree
## Four per-tyre witnesses on moving, independently spawned production traffic rigs.
const Traffic = preload("res://scripts/systems/district_traffic.gd")
const Agent = preload("res://scripts/systems/traffic_agent.gd")
const Driven = preload("res://scripts/vehicles/traffic_victoria.gd")
var failures := 0

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/world_scene"))
	await scene_changed
	for actor in get_nodes_in_group(&"traffic_road_agents"): actor.queue_free()
	await process_frame
	await physics_frame
	var traffic := current_scene.get_node("DistrictTraffic") as Traffic
	var camera := Camera3D.new()
	current_scene.add_child(camera)
	camera.make_current()
	for south in [false, true]:
		var z := 66.37 if south else -26.0
		camera.global_position = Vector3(55, 6, z+8)
		camera.look_at(Vector3(55,1,z))
		for rev in [false, true]:
			var road := traffic._build_path("QADeckTyres", PackedVector3Array([
				Vector3(70 if rev else 40, 0, z), Vector3(40 if rev else 70, 0, z)]))
			var car := Agent.new()
			traffic.add_child(car)
			car.setup(road, Agent.Profile.AUTOMOBILE)
			var routes: Array[Path3D] = [road]
			car.enable_roaming(routes, 1.0)
			var drawn := Driven.new()
			car.add_child(drawn)
			var worst := 0.0
			var missing := 0
			var count := 0
			var q := PhysicsRayQueryParameters3D.new()
			q.collision_mask = 1
			q.exclude = [car.get_rid()]
			for tick in 1200:
				await physics_frame
				var x := car.global_position.x
				if tick % 4 == 0 and x > (45 if south else 50) and x < (66 if south else 60):
					for i in 4:
						var pivot := drawn._model._pivots[i]
						var hub := pivot.global_position
						q.from = hub + Vector3.UP*0.12
						q.to = hub - Vector3.UP*1.35
						var hit := car.get_world_3d().direct_space_state.intersect_ray(q)
						if hit.is_empty():
							missing += 1; continue
						var n: Vector3 = hit.normal
						var axial := n.dot(pivot.global_basis.x.normalized())
						var gap := n.dot(hub - (hit.position as Vector3)) - drawn._model._radii[i] * sqrt(maxf(0, 1-axial*axial))
						worst = maxf(worst, absf(gap))
						count += 1
				if car.at_terminal: break
			var ok := car.at_terminal and count >= 40 and missing == 0 and worst <= 0.018
			print("NPC BRIDGE southern=%s reverse-lane=%s hubSamples=%d misses=%d maxGap=%.4f travel=%.2f %s" %
					[south, rev, count, missing, worst, car.distance_driven, "PASS" if ok else "FAIL"])
			if not ok: failures += 1
			car.free()
			road.free()
			await physics_frame
	print("NPC BRIDGE TYRES: %d failures" % failures)
	quit(int(failures != 0))
