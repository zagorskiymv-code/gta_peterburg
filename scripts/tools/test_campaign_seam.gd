extends "res://scripts/tools/test_center_1899.gd"

## Compare the built district, not just the input plan. Reuse this same
## script and Godot version on the baseline and the candidate.
## ... --script res://scripts/tools/test_campaign_seam.gd -- menu --write=/tmp/base.json
## ... --script res://scripts/tools/test_campaign_seam.gd -- menu --compare=/tmp/base.json

const Opening = preload("res://scripts/world/new_holland_opening.gd")
const ANCHORS := {
	"MissionPoints/StreetCheckpoint": Vector3(0,.045,-17),
	"MissionPoints/OpeningRideCheckpoint": Vector3(2,.045,68),
	"MissionPoints/NevskyWorkshopParking": Vector3(-28,.045,-27),
	"PalaceStables": Vector3(-62.85,.09,-273.4),
	"Landmarks/SingerHouse": Vector3(18.75,-.05,-94),
	"Landmarks/NewHolland/QuayCargo": Vector3(22.6,.025,112),
	"NevskyProspekt/NevaBridge": Vector3(-90,0,-215),
}
const STREET_X := [-72,-39,20,68,197]
const LANDING := Vector3(-214,0,-260.09)


var _details := PackedStringArray()


func _observe(node: Node) -> void:
	if node.name == &"Capital1899":
		node_added.disconnect(_observe)
		node.child_entered_tree.connect(_capture_batches.bind(node))


func _capture_batches(child: Node, city: Node3D) -> void:
	# The dummy renderer returns identity for get_instance_transform(). At
	# _flush the compound is reactivated and the real transform arrays are
	# still live until the last batch is added. No replacement of game code.
	if not _details.is_empty() or child is not MultiMeshInstance3D:
		return
	if city.solid.process_mode != Node.PROCESS_MODE_INHERIT:
		return
	for key in city.batches:
		for pose: Transform3D in city.batches[key]:
			var xf := city.global_transform*pose
			if _inside(xf.origin):
				_details.append(str([key[1],key[2],key[3],xf]))


func _run() -> void:
	node_added.connect(_observe)
	var args := OS.get_cmdline_user_args()
	if "menu" in args:
		if not await _free_play():
			printerr("Campaign check: free play failed to load from title")
			quit(1)
			return
	else:
		change_scene_to_file(DISTRICT)
		await scene_changed
	for tick in 12:
		await physics_frame
	for path in ANCHORS:
		var marker := current_scene.get_node_or_null(path) as Node3D
		_check(marker != null and marker.global_position.is_equal_approx(ANCHORS[path]),path)
	var player := current_scene.get_node("PlayerSpawn/Player") as CharacterBody3D
	_check(player.is_inside_tree() and player.is_on_floor(),"Player spawn on ground")
	_clearance(player)
	var snapshot := _snapshot(current_scene.get_node("Capital1899"))
	if "menu" in args and DisplayServer.get_name()=="headless":
		await _cross_seam(player)
	for arg in args:
		if arg.begins_with("--write="):
			var output := FileAccess.open(arg.trim_prefix("--write="),FileAccess.WRITE)
			_check(output != null,"Cannot open " + arg)
			if output:
				output.store_line(JSON.stringify(snapshot,"  "))
				output.close()
		elif arg.begins_with("--compare="):
			var base: Variant = JSON.parse_string(FileAccess.get_file_as_string(arg.trim_prefix("--compare=")))
			_check(base is Dictionary and base.size()==snapshot.size(),"Invalid campaign snapshot")
			if base is Dictionary:
				for key in snapshot:
					_check(base.get(key) == snapshot[key],"Legacy snapshot changed: "+key)
	print("CAMPAIGN SEAM ", checks, " checks; ", failures, " failures; ", JSON.stringify(snapshot))
	quit(int(failures>0))


func _cross_seam(player: CharacterBody3D) -> void:
	# Start just before each junction, then cross it on foot under normal
	# input. The ramp is oblique; the other five mouths are north/south.
	var mouths: Array[Vector3] = [LANDING]
	for street_x in STREET_X:
		mouths.append(Vector3(street_x,0,-290))
	for mouth: Vector3 in mouths:
		for direction: float in [1.0,-1.0]:
			var axis := (Vector3(-33,0,-12).normalized() if mouth == LANDING else Vector3.FORWARD) * direction
			var start := mouth - axis * .95
			var query := PhysicsRayQueryParameters3D.create(start + Vector3.UP*2.,start - Vector3.UP*.2,1,[player.get_rid()])
			var road := player.get_world_3d().direct_space_state.intersect_ray(query)
			_check(not road.is_empty(),"Start has a real floor "+str(start))
			if road.is_empty():
				continue
			start.y = road.position.y + .10
			player.respawn_at(start)
			player.camera_yaw = atan2(-axis.x,-axis.z)
			for i in 16:
				await physics_frame
			_check(player.is_on_floor() and (player.global_position-mouth).dot(axis) < -.65,"Before seam "+str(mouth))
			Input.action_press(&"move_forward")
			for i in 120:
				await physics_frame
			Input.action_release(&"move_forward")
			var position := player.global_position
			var crossed := player.is_on_floor() and (position-mouth).dot(axis) > .65
			_check(crossed,"Cross under input "+str(mouth)+" direction "+str(direction)+": "+str(position))


func _clearance(player: CharacterBody3D) -> void:
	# Dynamic traffic can pass here. Probe static walkability with the stock
	# collision capsule, including its local offset and a curb-sized margin.
	var space := player.get_world_3d().direct_space_state
	var omit: Array[RID] = [player.get_rid()]
	for agent in current_scene.find_children("*","AnimatableBody3D",true,false):
		omit.append(agent.get_rid())
	for npc in get_nodes_in_group(&"street_citizens"):
		omit.append(npc.get_rid())
	var capsule := player.get_node("CollisionShape3D") as CollisionShape3D
	var shape := PhysicsShapeQueryParameters3D.new()
	shape.shape = capsule.shape
	shape.collision_mask = 1
	shape.exclude = omit
	var samples: Array[Vector3] = [ANCHORS["Landmarks/NewHolland/QuayCargo"] + Opening.SEAT_OFFSET]
	var mouths := [LANDING]
	var bridge := preload("res://scripts/world/nevsky_avenue.gd").new()
	for x in STREET_X:
		mouths.append(Vector3(x,0,-290))
	for mouth: Vector3 in mouths:
		var axis := Vector3(-33,0,-12).normalized() if mouth==LANDING else Vector3.FORWARD
		for i in range(-10,11):
			for side in [-1,0,1]:
				var point: Vector3 = mouth + axis*(i*.5) + axis.cross(Vector3.UP)*(side*1.1)
				if mouth==LANDING and i<0:
					point.y = bridge._deck_height(bridge.BRIDGE_LENGTH+i*.5)
				samples.append(point)
	for pos in samples:
		var ray := PhysicsRayQueryParameters3D.create(pos+Vector3.UP*1.25,pos-Vector3.UP*.5,1,omit)
		var floor_hit := space.intersect_ray(ray)
		_check(not floor_hit.is_empty() and absf(floor_hit.position.y-pos.y)<.22,"Missing surface "+str(pos))
		if floor_hit.is_empty():
			continue
		shape.transform = capsule.transform.translated(floor_hit.position+Vector3.UP*.12)
		_check(space.intersect_shape(shape,1).is_empty(),"Blocked capsule "+str(pos))


func _inside(p: Vector3) -> bool:
	if p.z >= -290 and p.z <= 140 and p.x >= -214 and p.x <= 265:
		return true
	for x in STREET_X:
		if Vector2(p.x-x,p.z+290).length_squared() <= 64:
			return true
	return Vector2(p.x-LANDING.x,p.z-LANDING.z).length_squared() <= 64


func _fingerprint(rows: PackedStringArray) -> String:
	rows.sort()
	return str(rows.size()) + ":" + "\n".join(rows).sha256_text()


func _snapshot(city: Node3D) -> Dictionary:
	var record_rows := PackedStringArray()
	var registry := current_scene.get_node("CityBuildingRegistry")
	for id in registry.building_ids():
		var record = registry.find_building(id)
		if _inside(record.frontage_transform.origin):
			record_rows.append(str([id,record.title,record.architectural_style,record.finishes,
				record.floors,record.dimensions,record.footprint,record.frontage_transform,
				record.has_main_entrance,record.main_entrance,record.entrance_outward]))
	var doors := PackedStringArray()
	for door: Transform3D in city.front_doors:
		if _inside(door.origin):
			doors.append(str(door))
	var walkers := PackedStringArray()
	for npc in get_nodes_in_group(&"capital_residents"):
		var points := PackedVector3Array()
		for i in npc.route.curve.point_count:
			points.append(npc.route.to_global(npc.route.curve.get_point_position(i)))
		if _inside(points[0]) or _inside(points[-1]):
			walkers.append(str([npc.name,points,npc.variation_seed,npc.outfit,npc.walk_speed,npc.wait_time]))
	var signs := PackedStringArray()
	for sign_node: Label3D in city.find_children("*","Label3D",true,false):
		if _inside(sign_node.global_position):
			signs.append(str([sign_node.global_transform,sign_node.text]))
	var boxes := PackedStringArray()
	for node: CollisionShape3D in city.solid.get_children():
		if node.shape is BoxShape3D and _inside(node.global_position):
			boxes.append(str([node.global_transform,node.shape.size,node.disabled]))
	for rows in [record_rows,doors,walkers,signs,boxes,city.southern_roads,_details]:
		_check(not rows.is_empty(),"Missing campaign inventory")
	var summary := {"registry":_fingerprint(record_rows),"doors":_fingerprint(doors),
		"walkers":_fingerprint(walkers),"signs":_fingerprint(signs),
		"collisions":_fingerprint(boxes),"roads":_fingerprint(PackedStringArray(city.southern_roads.map(str)))}
	summary["details"] = _fingerprint(_details)
	return summary
