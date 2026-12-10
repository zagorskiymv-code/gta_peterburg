extends SceneTree

const Preferences = preload("res://scripts/ui/game_preferences.gd")
const Atmosphere = preload("res://scripts/world/district_atmosphere.gd")
const Bed = preload("res://scripts/world/singer_sleep.gd")
const Adaptive = preload("res://scripts/ui/dynamic_resolution.gd")

var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	change_scene_to_file("res://scenes/world/petersburg_district.tscn")
	await scene_changed
	var district := current_scene
	var lighting := district.get_node("Lighting") as Atmosphere
	var player = district.get_node("PlayerSpawn/Player")
	var interiors = district.get_node("DistrictInteriors")
	_test_render_profiles(district)
	_test_weather(lighting)
	await _test_sleep(interiors, player, lighting)
	print("CITY RENDER AND SLEEP: %d failures" % _failures)
	quit(int(_failures > 0))


func _test_render_profiles(district: Node) -> void:
	var chunks = district.get_node("CityRenderChunks")
	_expect(chunks._proxies.size() > 10 and chunks._occluders.size() > 10
			and chunks._facade_details.size() > 100, "City generates merged block meshes and wall occluders")
	if chunks._proxies.is_empty():
		return
	var model: GeometryInstance3D = chunks._facade_details[0]
	var proxy := model.get_node_or_null(model.visibility_parent) as MeshInstance3D
	_expect(proxy != null and proxy.get_parent() == chunks, "Detailed facade has a native visibility dependency")
	var settings := Preferences.new()
	_expect(settings.city_detail == 1, "Medium is the default")
	var fps := district.get_node("Diagnostics/Fps") as Label
	_expect(not settings.show_fps and fps.anchor_left == 1.0 and fps.anchor_right == 1.0,
			"FPS is off by default and anchored at the right edge")
	settings.apply(root)
	_expect(not fps.visible, "Default preferences hide the FPS counter")
	var medium_start: float = proxy.visibility_range_begin
	var medium_end: float = proxy.visibility_range_end
	settings.city_detail = 0
	settings.apply(root)
	_expect(proxy.visibility_range_begin < medium_start and proxy.visibility_range_end < medium_end,
			"Low loads the simpler representation nearer and cuts the horizon")
	settings.city_detail = 2
	settings.show_fps = true
	settings.apply(root)
	_expect(fps.visible and fps.text.begins_with("FPS "), "Graphics preferences enable the live FPS counter")
	_expect(proxy.visibility_range_begin > medium_start and proxy.visibility_range_end > medium_end,
			"High extends both ranges")

	var path := OS.get_temp_dir().path_join("petersburg-graphics-test-%d.cfg" % OS.get_process_id())
	_expect(settings.save_values(path) == OK, "Save a graphics profile to an isolated file")
	var restored := Preferences.new()
	restored.load_values(path)
	_expect(restored.city_detail == 2 and restored.show_fps, "Graphics profile and FPS preference persist")
	settings.use_preset(4)
	settings.scaling_method = 3
	settings.resolution_target = 3
	settings.resolution_min = 0.64
	settings.npc_simulation_distance = 18.0
	settings.fps_limit = 3
	_expect(settings.save_values(path) == OK, "Save Balanced with FSR 2 and a dynamic resolution range")
	restored.load_values(path)
	_expect(restored.dynamic_resolution and restored.scaling_method == 3 and restored.fps_limit == 3
			and restored.resolution_target == 3 and is_equal_approx(restored.resolution_min, 0.64)
			and is_equal_approx(restored.npc_simulation_distance, 18.0),
			"Upscaler, frame cap, dynamic resolution and NPC range round-trip")
	_expect(Adaptive.scale_direction(0.0, 28.0, 16.67) == 0
			and Adaptive.scale_direction(17.0, 22.0, 16.67) == 0,
			"Missing GPU data and CPU pressure do not lower resolution")
	_expect(Adaptive.scale_direction(22.0, 9.0, 16.67) == -1
			and Adaptive.scale_direction(11.0, 21.0, 16.67) == 1,
			"Sustained GPU pressure lowers resolution, then spare GPU capacity can restore it")
	restored.apply_graphics(root)
	var lighting: Atmosphere = district.get_node("Lighting")
	_expect(lighting._rain.amount == 500 and is_equal_approx(lighting._sun.directional_shadow_max_distance, 55.0),
			"Balanced applies the medium rain and shadow budgets")
	DirAccess.remove_absolute(path)
	settings.use_preset(1)
	settings.city_detail = 1
	settings.show_fps = false
	settings.apply(root)
	_expect(not fps.visible, "Disabling FPS hides the counter")
	_expect(model.get_parent().get_children().any(func(node: Node) -> bool: return node is StaticBody3D),
			"Changing the render profile leaves original facade collisions in place")
	var pause_menu = district.get_node("PauseMenu")
	pause_menu._page("Настройки")
	_expect(pause_menu.find_child("CityDetail", true, false) != null, "Graphics selector exists in Settings")
	_expect(pause_menu.find_child("ShowFps", true, false) is CheckButton, "FPS checkbox exists in Settings")
	var overlay := district.get_node("PerformanceOverlay")
	var toggle := InputEventKey.new()
	toggle.keycode = KEY_F10
	toggle.pressed = true
	overlay._unhandled_key_input(toggle)
	_expect(overlay.visible and overlay.is_processing(), "F10 enables performance sampling and display")
	overlay._process(0.25)
	_expect(overlay._snapshot.has("bottleneck_hint") and overlay._snapshot.has("streaming"),
			"The overlay produces a diagnostic snapshot")
	overlay._unhandled_key_input(toggle)
	_expect(not overlay.visible and not overlay.is_processing(), "Hidden performance overlay stops sampling")


func _test_weather(lighting: Atmosphere) -> void:
	# Save data may restore rain or fog before the test starts.
	lighting.weather = Atmosphere.Weather.CLEAR
	lighting._weather_elapsed = 0.0
	lighting._fog_strength = 0.0
	lighting._cloud_cover = 0.0
	lighting._rain_strength = 0.0
	lighting._surface_wetness = 0.0
	lighting._update_lighting()
	var base := lighting._environment.fog_density
	_expect(lighting._environment.fog_enabled and base > 0.0015, "Clear city has a light haze")
	for state in 3:
		lighting._next_weather(true)
	_expect(lighting.weather == Atmosphere.Weather.FOG and is_zero_approx(lighting._fog_strength),
			"Heavy fog starts as a smooth weather transition")
	lighting._process(8.0)
	_expect(lighting._fog_strength > 0.0 and lighting._fog_strength < 1.0, "Fog builds gradually")
	lighting._process(8.0)
	_expect(lighting._environment.fog_density > 0.015 and lighting._environment.fog_density > base * 5.0,
			"Heavy fog substantially reduces distant visibility")
	lighting._next_weather(true)
	lighting._process(16.0)
	_expect(lighting.weather == Atmosphere.Weather.CLEAR and is_zero_approx(lighting._fog_strength),
			"Heavy fog clears gradually")


func _test_sleep(interiors: Node3D, player: CharacterBody3D, lighting: Atmosphere) -> void:
	var bed: Bed = interiors._singer_sleep
	_expect(interiors._singer_room.process_mode == Node.PROCESS_MODE_DISABLED, "Inactive room is suspended")
	player.respawn_at(interiors._portals[0].marker.global_position)
	await _frames(8)
	_key(KEY_F)
	await _frames(13)
	_expect(interiors._current_room == interiors._singer_room, "F opens the existing Singer House entrance")
	_expect(interiors._singer_room.visible and interiors._singer_room.process_mode == Node.PROCESS_MODE_INHERIT,
			"Entering wakes the room before the player arrives")
	_expect(not bed._prompt.visible and not bed.sleeping, "The bed only offers interaction at close range")
	player.respawn_at(bed.to_global(Bed.INTERACTION_POINT) + Vector3.UP * 0.025)
	player.health.apply_damage(2)
	lighting._set_hour(22.0)
	await _frames(11)
	_expect(bed._prompt.visible, "F prompt appears by the bed")
	var day := lighting.day_index
	var expected_feet := player.global_position
	_key(KEY_F)
	await _frames(45)
	_expect(bed.sleeping and not player.is_physics_processing() and not bed._hud.visible,
			"Sleeping suspends normal player controls and hides the HUD")
	_expect(absf(player.character_visual.global_basis.y.normalized().y) < 0.10
			and get_root().get_camera_3d() == bed._view and bed._view.is_in_group(&"interior_camera"),
			"The hero lies down and the cinematic uses the interior camera")
	var near_distance := bed._view.global_position.distance_to(bed.global_position)
	Input.action_press("move_forward")
	await _frames(48)
	Input.action_release("move_forward")
	_expect(bed._view.global_position.distance_to(bed.global_position) > near_distance + 0.25
			and bed._fade.modulate.a > 0.65, "Camera pulls away and the screen darkens")
	_expect(player.global_position.distance_to(expected_feet) < 0.04, "Movement cannot interrupt the sleep sequence")
	await _frames(110)
	_expect(not bed.sleeping and player.is_physics_processing() and player._camera.is_current()
			and player.equipment.selection_enabled() and not bed._fade.visible and bed._hud.visible,
			"Wake restores the HUD, camera, and controls")
	_expect(lighting.day_index == day + 1 and lighting.minute_of_day() in range(420, 424),
			"Wake advances to 07:00 of the next day")
	_expect(player.health.get_current_health() == 8 and interiors._inside and not player._camera.environment.fog_enabled,
			"Sleeping preserves health and the room stays free of outdoor fog")

	player.respawn_at(interiors._portals[1].marker.global_position)
	await _frames(8)
	_key(KEY_F)
	await _frames(8)
	_expect(not interiors._inside and not player._camera.is_in_group(&"interior_camera"),
			"The original Singer House exit still works")


func _key(key: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	event.pressed = true
	root.push_input(event, true)


func _frames(count: int) -> void:
	for frame in count:
		await physics_frame


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)
