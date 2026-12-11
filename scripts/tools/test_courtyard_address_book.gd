extends SceneTree

const DISTRICT := preload("res://scenes/world/petersburg_district.tscn")
const Plan := preload("res://scripts/world/residential_court_plan.gd")
const Registry := preload("res://scripts/world/city_building_registry.gd")

var failures := 0
var checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	change_scene_to_packed(DISTRICT)
	await scene_changed
	await physics_frame
	await physics_frame
	var registry := current_scene.get_node("CityBuildingRegistry") as Registry
	var space := (current_scene as Node3D).get_world_3d().direct_space_state
	var seen := {}
	var legacy_count := 0
	var door_count := 0
	var test_capsule := CapsuleShape3D.new()
	test_capsule.radius = 0.30
	test_capsule.height = 1.65
	for court: Node3D in current_scene.get_node("ResidentialCourts").get_children():
		var old: Dictionary = Plan.PREDECESSORS.get(String(court.name), {})
		for wing: Node in court.get_children():
			if not wing.has_meta(&"city_building"):
				continue
			var record = wing.get_meta(&"city_building")
			_expect(not seen.has(record.id), "No duplicate address: " + String(record.id))
			seen[record.id] = true
			_expect(registry.find_building(record.id) == record, "Registry resolves actual wing")
			var door := wing.get_node_or_null("CourtDoor") as MeshInstance3D
			if old.has(String(wing.name)):
				legacy_count += 1
				_expect(old[String(wing.name)] == record.id and door != null, "Old address has real successor door")
			if not door:
				_expect(not record.has_main_entrance, "No phantom opening on narrow frontage")
				continue
			door_count += 1
			_expect(record.has_main_entrance, "Physical door has address")
			var station: Vector3 = record.main_entrance
			var door_foot := door.global_position - Vector3.UP * 1.17
			var to_station := station - door_foot
			_expect(absf(to_station.length() - 0.41) < 0.001 and to_station.dot(record.entrance_outward) > 0.40, "On door-facing side: " + String(record.id))
			var floor := space.intersect_ray(PhysicsRayQueryParameters3D.create(station + Vector3.UP, station - Vector3.UP, 1))
			_expect(not floor.is_empty() and absf(floor.position.y - station.y) < 0.26, "Supported landing: " + String(record.id))
			if floor.is_empty():
				continue
			var body := PhysicsShapeQueryParameters3D.new()
			body.shape = test_capsule
			body.collision_mask = 1
			body.transform.origin = floor.position + Vector3.UP * 0.89
			_expect(space.intersect_shape(body, 1).is_empty(), "Clear landing: " + String(record.id))
	_expect(legacy_count == 18, "18 predecessor house addresses")
	_expect(door_count >= 45, "Each block has multiple physical residential doors")
	print("COURTYARD ADDRESSES: %d old IDs, %d doors, %d tests, %d failures" % [legacy_count, door_count, checks, failures])
	quit(int(failures > 0))


func _expect(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(label)
