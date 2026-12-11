extends SceneTree
## Inspect the generated street, park and cathedral in the real physics scene.

var checks := 0
var failures := 0
var space: PhysicsDirectSpaceState3D

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures <= 12:
			printerr(message)

func _floor_at(x: float, z: float, prefix: String, height: float) -> void:
	var query := PhysicsRayQueryParameters3D.create(Vector3(x, 2.9, z), Vector3(x, -0.5, z), 1)
	var hit := space.intersect_ray(query)
	var label := "no ground" if hit.is_empty() else str(hit.collider.name)
	_check(not hit.is_empty() and label.begins_with(prefix) and absf(hit.position.y - height) < 0.003,
			"Expected %s at (%s, %s), got %s" % [prefix, x, z, label])

func _run() -> void:
	change_scene_to_file("res://scenes/world/petersburg_district.tscn")
	await scene_changed
	await physics_frame
	space = current_scene.get_world_3d().direct_space_state
	# All seven tracks cross the narrow curb opening, slope and park in both
	# directions; the high ray origin also detects misplaced trunks and lamps.
	for x: float in [-60.42, -60.05, -59, -57.25, -55.5, -54.45, -54.08]:
		_floor_at(x, -98.55, "BypassRoad", 0.037)
		for j in 17:
			var z := lerpf(-98.43, -96.37, j / 16.0)
			_floor_at(x, z, "WestStreetMouth", 0.037 * inverse_lerp(-96.35, -98.45, z))
		for j in 34:
			_floor_at(x, -96.25 + 0.5 * j, "WestStreet", 0.0)
	# Lawn, pedestrian controls on both roadway shoulders, and the eastern
	# garden entrance survive: the right fix is not to delete the park.
	_floor_at(-66, -94.8, "Lawn", 0.067)
	_floor_at(-37, -94.8, "Lawn", 0.067)
	_floor_at(-48, -90.3, "GardenCourt", 0.028)
	_floor_at(-69, -91, "GardenCourt", 0.028)
	_floor_at(-21.7, -95.5, "GardenCourt", 0.028)
	_floor_at(-21.3, -95.5, "IsaacCrossStreet", 0.010)
	_floor_at(-61.1, -97.8, "BypassSidewalks", 0.078)
	_floor_at(-53.5, -97.8, "BypassSidewalks", 0.078)
	# Matching geometry (not just depth order): neither park stone nor a bed
	# may lie inside the corridor. The decorative tree count stays unchanged.
	var garden := current_scene.get_node("Landmarks/SaintIsaacGarden")
	var driveway := Rect2(-60.5, -98.45, 6.5, 18.45).grow(-0.002)
	for m: MeshInstance3D in garden.find_children("*","MeshInstance3D",true,false):
		if not (str(m.name).begins_with("GardenCourt") or str(m.name).begins_with("Lawn")):
			continue
		var b := m.global_transform * m.get_aabb()
		_check(not Rect2(b.position.x, b.position.z, b.size.x, b.size.z).intersects(driveway),
				"Park slab over carriageway: " + str(m.get_path()))
	_check(garden.find_children("TrunkCollision*", "StaticBody3D", true, false).size() == 9,
			"Lost original linden trees")
	_check(not current_scene.has_node("Infill/SideStreets/WestGardenLane"),
			"Ghost carriageway under the cathedral stairs")
	_check(current_scene.has_node("Infill/UrbanBlocks/IsaacWestGarden/GravelWalk"),
			"Cathedral west garden removed")
	print("ISAAC GARDEN FRONTAGE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
