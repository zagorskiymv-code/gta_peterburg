extends SceneTree

## godot --headless --path . --fixed-fps 60 --script res://scripts/tools/test_vehicle_road_seams.gd
## Runs production cars on bounded low seams, then drives both repaired city junctions.
const CAR = preload("res://scripts/vehicles/benz_victoria.gd")
const VICTORIA = preload("res://scenes/vehicles/benz_victoria.tscn")
const RACER = preload("res://scenes/vehicles/racer_1899.tscn")
const G = preload("res://scripts/world/district_geometry.gd")
const AGENT = preload("res://scripts/systems/traffic_agent.gd")
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await _fixture(VICTORIA, 0.24, 0.0, false, true)
	await _fixture(RACER, 0.29, 0.0, true, true)
	await _fixture(VICTORIA, 0.04, 0.12, false, true)
	await _fixture(VICTORIA, 0.065, 0.13, true, true)
	await _fixture(RACER, 0.08, 0.17, false, true)
	await _fixture(RACER, 0.08, 0.17, true, true)
	await _fixture(VICTORIA, 0.065, 0.025, false, false) # roof really is too low
	await _fixture(VICTORIA, 0.19, 0.29, false, false) # not a small seam under a roof
	await _fixture(VICTORIA, 0.42, 0.0, false, false) # ordinary solid wall
	await _npc_seam()
	await _city_run()
	print("VEHICLE ROAD SEAMS: %d failures" % failures)
	quit(int(failures > 0))


func _fixture(scene: PackedScene, height: float, headroom: float, reverse: bool, passable: bool) -> void:
	var track := Node3D.new()
	root.add_child(track)
	G.collider(track, "Road", Vector3(0, -0.2, 0), Vector3(10, 0.4, 70))
	var sign_z := 1.0 if reverse else -1.0
	G.collider(track, "RoadEdge", Vector3(0, height * 0.5, sign_z * 13.0), Vector3(9, height, 16))
	var body_height := 1.60 if scene == VICTORIA else 1.29
	if headroom > 0.0:
		G.collider(track, "ArchCeiling", Vector3(0, body_height + headroom + 0.2, sign_z * 6.0), Vector3(9, 0.40, 15))
	var car := scene.instantiate() as CAR
	track.add_child(car)
	car.reset_drive(Transform3D(Basis.IDENTITY, Vector3(0, 0.012, 0)))
	await _frames(20)
	car.set_drive_input(-1 if reverse else 1, 0, false)
	var peak := 0.0
	for tick in 780:
		await physics_frame
		peak = maxf(peak, car.global_position.y)
		if car.global_position.z * sign_z > 10.0:
			break
	var advance := car.global_position.z * sign_z
	var description := "%s %s %.1f cm lip / %.1f cm headroom (travel %.2f m, peak %.3f m)" % [
		car.display_name, "reverse" if reverse else "forward", height * 100, headroom * 100, advance, peak]
	if passable:
		_expect(advance > 10.0 and car.is_on_floor() and peak <= height + 0.025, description)
	else:
		_expect(advance < 4.0 and peak <= 0.025, description)
	track.free()
	await physics_frame


func _npc_seam() -> void:
	var track := Node3D.new()
	root.add_child(track)
	G.collider(track, "NevskyRoad", Vector3(0, -0.2, 0), Vector3(10, 0.4, 60))
	G.collider(track, "Carriageway", Vector3(0, 0.04, -8), Vector3(9, 0.08, 2))
	var path := Path3D.new()
	path.curve = Curve3D.new()
	path.curve.add_point(Vector3(0, 0.025, 0))
	path.curve.add_point(Vector3(0, 0.025, -20))
	track.add_child(path)
	var agent := AGENT.new()
	track.add_child(agent)
	agent.setup(path, AGENT.Profile.AUTOMOBILE)
	await _frames(420)
	_expect(agent.progress > 13.0, "NPC automobile traversed 8 cm road seam: %.2f m" % agent.progress)
	track.free()
	await physics_frame


func _city_run() -> void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/world_scene"))
	await scene_changed
	# This is a static junction fixture, not a right-of-way test. Keep all city
	# geometry live and suspend the moving fleet so a passing NPC cannot
	# legitimately block the sampled line; test_city_driving covers yielding.
	current_scene.get_node("DistrictTraffic").process_mode = Node.PROCESS_MODE_DISABLED
	var car := VICTORIA.instantiate() as CAR
	current_scene.add_child(car)
	# Pedestrians can also cross the fixed test line while the car approaches.
	for pedestrian in get_nodes_in_group(&"street_citizens"):
		if pedestrian is CharacterBody3D:
			car.add_collision_exception_with(pedestrian)
	# City collision remains live; use an unoccupied car with the stock input path so
	# mounting animations/player camera cannot affect the repeatable driving line.
	for route: Array in [[Vector3(0, 0.11, -35), Vector3.FORWARD, 57.0],
			[Vector3(98, 0.11, -41.0), Vector3.BACK, 24.0],
			[Vector3(-10, 0.15, 68), Vector3.RIGHT, 19.0]]:
		var start: Vector3 = route[0]
		var direction: Vector3 = route[1]
		var length: float = route[2]
		car.reset_drive(Transform3D(Basis.looking_at(direction), start))
		await _frames(20)
		car.set_drive_input(1, 0, false)
		var crest := car.global_position.y
		for tick in 840:
			await physics_frame
			crest = maxf(crest, car.global_position.y)
			if (car.global_position - start).dot(direction) >= length:
				break
		var travel := (car.global_position - start).dot(direction)
		if direction == Vector3.FORWARD:
			_expect(crest > 0.86 and car.global_position.y < 0.15,
					"Nevsky ascent and descent: peak %.3f m, finish %.3f m" % [crest, car.global_position.y])
		if travel < length:
			print("City contact at %s, forward speed %.3f, engine %s" % [car.global_position, car.drive_speed, car.engine.running])
			for index in car.get_slide_collision_count():
				var hit := car.get_slide_collision(index)
				print("  %s at %s, normal %s" % [hit.get_collider().get_path(), hit.get_position(), hit.get_normal()])
			var front_hit := KinematicCollision3D.new()
			if car.test_move(car.global_transform, direction * 0.55, front_hit):
				print("  Ahead: %s %s, normal %s" % [front_hit.get_collider().get_path(), front_hit.get_position(), front_hit.get_normal()])
		_expect(travel >= length and car.is_on_floor(), "Main city from %s in %s: %.2f m" % [start, direction, travel])


func _frames(count: int) -> void:
	for tick in count:
		await physics_frame


func _expect(condition: bool, reason: String) -> void:
	print("%s: %s" % ["PASS" if condition else "FAIL", reason])
	if not condition:
		failures += 1
