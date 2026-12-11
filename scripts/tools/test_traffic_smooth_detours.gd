extends SceneTree

## Default: independent road/collision controls. Add -- --city for a pass on the
## real Nevsky road surface and a stock NPC Victoria model/steering rig.
const Agent = preload("res://scripts/systems/traffic_agent.gd")
const Traffic = preload("res://scripts/systems/district_traffic.gd")
const Car = preload("res://scripts/vehicles/traffic_victoria.gd")
const G = preload("res://scripts/world/district_geometry.gd")

var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var city := "--city" in OS.get_cmdline_user_args()
	var traffic: Traffic
	if city:
		change_scene_to_file("res://scenes/world/petersburg_district.tscn")
		await scene_changed
		traffic = current_scene.get_node("DistrictTraffic")
		# Isolate this maneuver from random convoy arrival, not from road colliders.
		traffic._fleet.queue_free()
		traffic._carriages.queue_free()
		await physics_frame
	else:
		traffic = Traffic.new()
		root.add_child(traffic)
	var records: Array[Dictionary] = []
	var cases := ["crate"] if city else ["crate", "vehicle", "other_side", "oncoming", "wall", "narrow", "person", "clear"]
	for i in cases.size():
		var label: String = cases[i]
		var x := -2.2 if city else 300.0 + i * 40.0
		var z := -56.0 if city else 0.0
		var road := traffic._build_path("Smooth"+label, PackedVector3Array([Vector3(x,0,z),Vector3(x,0,z-36.0)]))
		if not city:
			G.collider(traffic, "NevskyRoad"+label, Vector3(x + (1.7 if label == "oncoming" else (-1.7 if label == "other_side" else 0.0)),-0.05,z-18), Vector3(3.0 if label == "narrow" else 9.0,0.10,42.0))
		var agent := Agent.new()
		traffic.add_child(agent)
		agent.setup(road, Agent.Profile.AUTOMOBILE, 1.0)
		agent.enable_roaming([road], 1.0)
		if city:
			agent.add_child(Car.new())
		var obstacle: PhysicsBody3D
		if label == "vehicle":
			var lead := Agent.new()
			traffic.add_child(lead)
			lead.setup(road, Agent.Profile.AUTOMOBILE, 18.0)
			lead.set_physics_process(false)
			obstacle = lead
		elif label != "clear":
			obstacle = G.collider(traffic, "Obstacle"+label, Vector3(x,0.7,z-18), Vector3(12.0 if label == "wall" else 1.1,1.4,1.2))
			if label == "person":
				obstacle.collision_layer = 2
		var opposing: Agent
		if label == "oncoming":
			var reverse := traffic._build_path("OpposingFixture", PackedVector3Array([Vector3(x+2.36,0,z-34),Vector3(x+2.36,0,z+4)]))
			opposing = Agent.new()
			traffic.add_child(opposing)
			opposing.setup(reverse, Agent.Profile.AUTOMOBILE, 1.0)
			opposing.enable_roaming([reverse], 0.73)
		records.append({"opposing":opposing,"early_shift":false,"label":label,"agent":agent,"obstacle":obstacle,"prev":agent.global_position,"prev_yaw":agent.global_rotation.y,"x":x,"slip":0.0,"yaw_step":0.0,"peak_side":0.0,"left_min":0.0,"touches":0,"side_reversals":0,"prev_sign":0})
	for tick in 1020:
		await physics_frame
		for row: Dictionary in records:
			var agent: Agent = row.agent
			var motion := agent.global_position - Vector3(row.prev)
			var dx := motion.x
			if motion.length() > 0.005:
				var yaw_delta := absf(rad_to_deg(angle_difference(float(row.prev_yaw), agent.global_rotation.y)))
				row.yaw_step = maxf(row.yaw_step,yaw_delta)
				row.slip = maxf(row.slip, rad_to_deg((-agent.global_basis.z).angle_to(motion.normalized())))
			if absf(dx) > 0.001:
				var side_sign := int(signf(dx))
				if int(row.prev_sign) != 0 and int(row.prev_sign) != side_sign:
					row.side_reversals += 1
				row.prev_sign = side_sign
			var opposing: Agent = row.opposing
			if is_instance_valid(opposing) and opposing.global_position.z < agent.global_position.z - 1.0 and absf(agent.global_position.x-float(row.x)) > 0.35:
				row.early_shift = true
			row.prev = agent.global_position
			row.prev_yaw = agent.global_rotation.y
			row.left_min = minf(row.left_min, agent.global_position.x-float(row.x))
			row.peak_side = maxf(row.peak_side, absf(agent.global_position.x-float(row.x)))
			if row.obstacle != null and agent.progress > 13 and agent.progress < 23:
				var query := PhysicsShapeQueryParameters3D.new()
				query.shape = agent._shape
				query.transform = agent.global_transform.translated(Vector3.UP*(agent._height*0.5+0.10))
				query.exclude = [agent.get_rid()]
				for hit in agent.get_world_3d().direct_space_state.intersect_shape(query, 4):
					if hit.collider == row.obstacle: row.touches += 1
	for row in records:
		var agent: Agent = row.agent
		print("DETOUR %s progress=%.2f lateral_peak=%.2f lateral_final=%.2f max_slip_deg=%.2f max_tick_yaw_deg=%.2f reversals=%d overlaps=%d" % [row.label,agent.progress,row.peak_side,agent.global_position.x-float(row.x),row.slip,row.yaw_step,row.side_reversals,row.touches])
		_check(row.touches == 0,"%s never overlaps the obstacle" % row.label)
		if row.label == "oncoming":
			_check(not row.early_shift, "waits for the oncoming pass corridor to clear")
		if row.label == "other_side":
			_check(row.left_min < -1.6,"uses paved alternative when right side too narrow")
		match row.label:
			"crate", "vehicle", "other_side", "oncoming":
				_check(agent.progress > 32 and row.peak_side > 1.6 and absf(agent.global_position.x-float(row.x)) < 0.11,"%s passes, then rejoins" % row.label)
				_check(row.slip < 4 and row.yaw_step < 3 and row.side_reversals == 1,"%s follows one smooth out-and-back arc without sliding" % row.label)
			"wall", "narrow", "person":
				_check(agent.progress > 11 and agent.progress < 16.7 and agent.stationary() and row.peak_side < 0.1,"%s stays on road and yields" % row.label)
			"clear":
				_check(agent.progress > 34 and row.peak_side < 0.01,"empty lane stays unchanged")
	print("TRAFFIC SMOOTH DETOURS: %d failures" % failures)
	quit(int(failures != 0))

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)
