extends SceneTree

const DISTRICT := preload("res://scenes/world/petersburg_district.tscn")
const Registry = preload("res://scripts/world/city_building_registry.gd")
const Record = preload("res://scripts/world/city_building_record.gd")
const Preferences = preload("res://scripts/ui/game_preferences.gd")

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	change_scene_to_packed(DISTRICT)
	await scene_changed
	var registry := current_scene.get_node("CityBuildingRegistry") as Registry
	var ids := registry.building_ids()
	var catalog := _signature(registry)
	var draper: Record
	var styles := {}
	for id in ids:
		var record := registry.find_building(id)
		styles[record.architectural_style] = true
		_expect(record.dimensions.x > 0.0 and record.dimensions.y > 0.0 and record.dimensions.z > 0.0
				and record.floors > 0 and record.footprint.size() >= 4, "Valid envelope: " + String(id))
		if record.title == "Мануфактурная лавка":
			draper = record
	_expect(ids.size() == get_nodes_in_group(Registry.GROUP).size(), "All generated identities are unique")
	_expect(styles.size() >= 5, "District uses at least five frontage styles")
	_expect(registry.find_building(&"Landmarks/NevskySewingShowroom").construction_year == 0,
			"The fictional sewing shop has no asserted date")
	var settings := Preferences.new()
	settings.city_detail = 3
	settings.apply(root)
	_expect(current_scene.get_node("CityRenderChunks").profile == 3 and _signature(registry) == catalog,
			"Ultra retains building identities and world-space entrance positions")
	_expect(draper != null and draper.has_main_entrance, "Draper is registered with a usable entrance")
	if draper:
		await _visit_shop(draper)
	_check_loading_props()
	change_scene_to_packed(DISTRICT)
	await scene_changed
	registry = current_scene.get_node("CityBuildingRegistry") as Registry
	_expect(_signature(registry) == catalog, "Reload regenerates the same building identities, styles and entrances")
	print("AUTHENTIC CITY: %d buildings, %d styles, %d failures" % [ids.size(), styles.size(), _failures])
	quit(int(_failures > 0))


func _signature(registry: Registry) -> Array:
	var entries := []
	for id in registry.building_ids():
		var record := registry.find_building(id)
		entries.append([id, record.architectural_style, record.footprint, record.main_entrance])
	return entries


func _visit_shop(draper: Record) -> void:
	var player: CharacterBody3D = current_scene.get_node("PlayerSpawn/Player")
	player.respawn_at(draper.main_entrance)
	for frame in 8:
		await physics_frame
	var space := player.get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(draper.main_entrance + Vector3.UP, draper.main_entrance - Vector3.UP, 1)
	_expect(not space.intersect_ray(ray).is_empty(), "Draper entrance is supported by a walking surface")
	_press_use()
	for frame in 8:
		await physics_frame
	_expect(player.interior_location == "Мануфактурная лавка"
			and root.get_camera_3d().is_in_group(&"interior_camera"), "Enter through the real district interior system")
	var room := current_scene.get_node("DistrictInteriors/DraperShop") as Node3D
	player.respawn_at(room.to_global(Vector3(0, 0.08, 4.65)))
	for frame in 8:
		await physics_frame
	_press_use()
	for frame in 8:
		await physics_frame
	_expect(player.interior_location.is_empty() and player.global_position.distance_to(draper.main_entrance) < 0.35,
			"Exit returns the player to the registered storefront")


func _check_loading_props() -> void:
	var world := current_scene as Node3D
	var space := world.get_world_3d().direct_space_state
	for label in ["TimberStackCollision", "WorkbenchCollision"]:
		var loads := world.find_children(label + "*", "StaticBody3D", true, false)
		_expect(loads.size() == 2, "Two authored loading props of type " + label)
		for load_body: StaticBody3D in loads:
			var shape := load_body.get_child(0) as CollisionShape3D
			var box := shape.shape as BoxShape3D
			for corner in [Vector2(-1, -1), Vector2(-1, 1), Vector2(1, -1), Vector2(1, 1)]:
				var at := shape.to_global(box.size * Vector3(corner.x * 0.44, -0.5, corner.y * 0.44))
				var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.04, at - Vector3.UP * 0.08,
						1, [load_body.get_rid()])
				_expect(not space.intersect_ray(ray).is_empty(), "%s sits on its loading court" % load_body.get_path())


func _press_use() -> void:
	var event := InputEventKey.new()
	event.physical_keycode = KEY_F
	event.pressed = true
	Input.parse_input_event(event)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)
