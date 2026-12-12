extends SceneTree
## Capture a comparable Godot/physics snapshot, not an FPS benchmark. Run this same
## script and its AP4 protection dependencies on both checkouts. Example: godot --headless --path . --script /path/to/this.gd -- /tmp/city.json

const ProtectedEnsembles := preload("res://scripts/tools/protection/ensemble_fingerprint.gd")
const DISTRICT := "res://scenes/world/petersburg_district.tscn"
const ANCHORS := ["Landmarks/PalaceSquare/AlexanderColumn", "Landmarks/SaintIsaacGarden/NicholasIMonument",
	"PalaceStables", "Square", "Landmarks/PalaceSquare", "Landmarks/WinterPalace", "Landmarks/SaintIsaacsCathedral"]

func _initialize() -> void:
	_capture.call_deferred()

func _capture() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		printerr("Pass an output JSON file after --")
		quit(2)
		return
	change_scene_to_file(DISTRICT)
	await scene_changed
	for frame in 2:
		await physics_frame
	var world := current_scene as Node3D
	var snapshot := {"landmarks": {}, "mission_points": {}, "doors": {}, "registered": [], "scene": {}}
	for sub: Node in world.get_node("Landmarks").get_children():
		if sub is Node3D:
			snapshot.landmarks[str(sub.name)] = var_to_str(sub.global_transform)
	for label in ANCHORS:
		var sub := world.get_node(label) as Node3D
		snapshot.landmarks[label] = [var_to_str(sub.global_transform), sub.get_child_count(),
				sub.find_children("*", "MeshInstance3D", true, false).size(),
				sub.find_children("*", "CollisionShape3D", true, false).size()]
	for marker: Node3D in world.get_node("MissionPoints").get_children():
		snapshot.mission_points[str(marker.name)] = var_to_str(marker.global_transform)
	var registry = world.get_node("CityBuildingRegistry")
	for id in registry.building_ids():
		var record = registry.find_building(id)
		snapshot.registered.append(str(id))
		if record.has_main_entrance:
			snapshot.doors[str(id)] = [var_to_str(record.main_entrance), var_to_str(record.entrance_outward), str(record.title)]
	for cls in ["GeometryInstance3D", "MeshInstance3D", "MultiMeshInstance3D", "CollisionShape3D", "StaticBody3D"]:
		snapshot.scene[cls] = world.find_children("*", cls, true, false).size()
	snapshot.scene["registry"] = snapshot.registered.size()
	snapshot.scene["HLOD chunks"] = world.get_node("CityRenderChunks").chunk_count()
	var samples := []
	var space := world.get_world_3d().direct_space_state
	# Full 106 x 73 m Palace Square, 1 m cells. Capture static surface identity
	# and height, ignoring whichever vehicle, horse or pedestrian happens to pass.
	for z in range(-258, -185):
		for x in range(-36, 70):
			var p := Vector3(x + 0.5, 65, z + 0.5)
			var q := PhysicsRayQueryParameters3D.create(p, Vector3(p.x, -2, p.z), 1)
			var hit := space.intersect_ray(q)
			var excluded: Array[RID] = []
			while not hit.is_empty() and not (hit.collider is StaticBody3D):
				excluded.append(hit.collider.get_rid())
				q.exclude = excluded
				hit = space.intersect_ray(q)
			samples.append(["", 0] if hit.is_empty() else [str(world.get_path_to(hit.collider)), roundi(hit.position.y * 1000)])
	snapshot["palace_grid_1m"] = samples
	# Independent source/physics proof also covers Saint Isaac, General Staff,
	# the eastern prison and the full measured ensemble/view polygons.
	snapshot["protected_ensembles_v4"] = ProtectedEnsembles.new().snapshot(world)
	var file := FileAccess.open(args[0], FileAccess.WRITE)
	if file == null:
		printerr("Cannot write: ", args[0])
		quit(2)
		return
	file.store_string(JSON.stringify(snapshot, "\t", true))
	file.close()
	print("COURTYARD INVARIANTS: ", snapshot.scene, "; ", snapshot.doors.size(), " entrances, ", samples.size(), " Palace Square samples")
	quit()
