extends SceneTree

## Set XDG_DATA_HOME to a fresh scratch directory. Optionally run "seed" in the
## previous checkout (before the walk existed), then run "visit", "reload", and
## "complete" as separate processes in the new checkout with the same XDG_DATA_HOME:
## godot --headless --path . --fixed-fps 60 --script res://scripts/tools/test_petersburg_walk.gd -- visit

const SAVE_PATH := "user://missions.cfg"
const DATA_SECTION := "living_petersburg_v1"
const WALK_KEY := "petersburg_walk"
const MAIN_MENU := "res://scenes/ui/main_menu.tscn"
const CONTINUE_SCENE := "res://scenes/world/continue_game.tscn"
const LANDMARKS := {
	"isaac_cathedral": "Landmarks/SaintIsaacsCathedral",
	"winter_palace": "Landmarks/WinterPalace",
	"alexander_column": "Landmarks/PalaceSquare/AlexanderColumn",
}
const VISIT_ORDER := ["winter_palace", "isaac_cathedral", "alexander_column"]

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var scratch := OS.get_environment("XDG_DATA_HOME")
	if scratch.is_empty() or not OS.get_user_data_dir().begins_with(scratch.path_join("godot") + "/"):
		push_error("Run the walk test with an isolated XDG_DATA_HOME")
		quit(2)
		return
	var args := OS.get_cmdline_user_args()
	var phase := args[0] if not args.is_empty() else ""
	if phase not in ["seed", "visit", "reload", "complete"]:
		push_error("Specify seed, visit, reload, or complete after --")
		quit(2)
		return
	if phase == "seed":
		await _seed_old_save()
		_finish(phase)
		return

	var before := ConfigFile.new()
	var had_save := before.load(SAVE_PATH) == OK
	var campaign := String(before.get_value("campaign", "current_mission", ""))
	var expected_count := 0 if phase == "visit" else (2 if phase == "reload" else 3)
	_expect(had_save or expected_count == 0, "Previous test process must leave a readable save")
	if had_save and phase == "visit":
		var old_state: Dictionary = before.get_value(DATA_SECTION, "state", {})
		_expect(not old_state.has(WALK_KEY), "Pre-feature save really lacks the new field")

	if not campaign.is_empty():
		change_scene_to_file(MAIN_MENU)
		await scene_changed
		await _frames(3)
		if not _click(current_scene, "Продолжить сюжет"):
			_finish(phase)
			return
		await scene_changed
	else:
		change_scene_to_file(ProjectSettings.get_setting("application/run/world_scene"))
		await scene_changed
	await _frames(12)

	var world := current_scene
	var city = world.get_node_or_null("CitySimulation")
	var menu := world.get_node_or_null("PauseMenu")
	if not city or not menu:
		_expect(false, "Real city and pause menu are loaded")
		_finish(phase)
		return
	var walk = city.walk
	var player: CharacterBody3D = city.player
	var start := player.global_position
	if not campaign.is_empty():
		var mission = world.get_node("MissionManager")
		_expect(mission._mission.id == campaign, "Continue menu resumes the pre-existing campaign mission")
	_expect(walk.sites.size() == 3, "All three route entries are present")
	if walk.sites.size() != 3:
		_finish(phase)
		return
	for site: Dictionary in walk.sites:
		var landmark := world.get_node_or_null(LANDMARKS.get(site.id, "MissingLandmark")) as Node3D
		_expect(landmark != null and landmark.global_position.distance_to(site.position) < 38.0,
				"Visit position is at its real city landmark: " + site.id)
	_expect(walk.started() == (expected_count > 0) and walk.visited_count() == expected_count,
			"Expected walk state restored on actual game launch")

	if phase == "visit":
		await _map_stops(menu, walk, false)
		player.respawn_at(_site(walk, VISIT_ORDER[0]).position + Vector3.UP * 0.3)
		await _frames(40)
		_expect(not walk.started() and walk.visited_count() == 0, "Walking past a landmark does not opt in")
		player.respawn_at(start)
		await _frames(18)

	_open_paper(city)
	if phase == "visit":
		_expect(_click(city.panel.body, "Начать прогулку"), "Walk is started through the real F2 paper")
		_expect(walk.started(), "Opt-in starts the walk")
	_expect(_panel_contains(city, "Прогулка по Петербургу"), "F2 paper shows the route")
	_expect(walk.visited_count() == expected_count, "Opening paper does not unlock notes")
	_check_notes(city, walk, expected_count)
	await _close_paper(city)
	await _map_stops(menu, walk)

	var stop_after := 2 if phase == "visit" else 3
	for index in range(expected_count, stop_after):
		var site := _site(walk, VISIT_ORDER[index])
		player.respawn_at(site.position + Vector3.UP * 0.3)
		await _frames(40)
		_expect(player.is_on_floor(), "Visit point is reachable on foot: " + site.id)
		_expect(walk.visited(site.id) and walk.visited_count() == index + 1,
				"Proximity unlocks exactly one stop: " + site.id)
		_open_paper(city)
		_check_notes(city, walk, index + 1)
		await _close_paper(city)
		await _map_stops(menu, walk)

	if phase != "complete":
		await _frames(40)
		_expect(walk.visited_count() == stop_after, "Standing at a stop cannot count a repeat visit")
	var after := ConfigFile.new()
	_expect(after.load(SAVE_PATH) == OK, "Progress is on disk before quitting")
	if not campaign.is_empty():
		_expect(after.get_value("campaign", "current_mission", "") == campaign,
				"Saving the walk preserves the old campaign section")
	_finish(phase)


func _seed_old_save() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		_expect(false, "Seed needs a fresh scratch profile")
		return
	# Use the actual story scene. With no file, its resume path initializes
	# and writes the opening mission using the previous version's writer.
	change_scene_to_file(CONTINUE_SCENE)
	await scene_changed
	await _frames(20)
	var save := ConfigFile.new()
	_expect(save.load(SAVE_PATH) == OK, "Unmodified game produced a campaign save")
	_expect(not String(save.get_value("campaign", "current_mission", "")).is_empty(),
			"Unmodified game stored campaign state")
	_expect(not (save.get_value(DATA_SECTION, "state", {}) as Dictionary).has(WALK_KEY),
			"The old run did not create an itinerary field")


func _map_stops(menu: Node, walk, enabled := true) -> void:
	_press_key(KEY_ESCAPE)
	await _frames(3)
	_expect(paused, "Esc opens the real pause menu")
	if not _click(menu, "Карта"):
		return
	await _frames(4)
	var map = menu.get_node_or_null("MenuLayout").find_child("CityMap", true, false)
	_expect(map != null and map.is_visible_in_tree(), "Existing city map presents the route")
	if map:
		var stops: Array = map._plan._walk_stops
		_expect(stops.size() == (3 if enabled else 0), "Map shows three markers only after opt-in")
		for index in mini(stops.size(), walk.sites.size()):
			var stop: Dictionary = stops[index]
			var site: Dictionary = walk.sites[index]
			_expect(stop.number == index + 1 and stop.visited == walk.visited(site.id),
					"Map marker number and progress match: " + site.id)
			var at = stop.position
			_expect(at == site.position,
					"Marker position matches its real visit point: " + site.id)
	_press_key(KEY_ESCAPE)
	await _frames(3)
	_expect(not paused, "Esc returns from the map to the game")


func _open_paper(city: Node) -> void:
	_press_key(KEY_F2)
	_expect(city.panel.frame.visible and _panel_contains(city, "Петербургский вестник"),
			"Physical F2 brings up the newspaper")


func _close_paper(city: Node) -> void:
	_press_key(KEY_F2)
	await _frames(3)
	_expect(not city.panel.frame.visible, "F2 closes the paper normally")


func _check_notes(city: Node, walk, count: int) -> void:
	for index in VISIT_ORDER.size():
		var id: String = VISIT_ORDER[index]
		var site := _site(walk, id)
		_expect(_panel_contains(city, site.title), "Paper lists the stop: " + id)
		_expect(_panel_contains(city, site.note) == (index < count), "Note visibility matches the actual visit: " + id)


func _site(walk, id: String) -> Dictionary:
	for site: Dictionary in walk.sites:
		if String(site.id) == id:
			return site
	push_error("Missing walk stop " + id)
	return {}


func _panel_contains(city: Node, needle: String) -> bool:
	for label: Label in city.panel.body.find_children("*", "Label", true, false):
		if label.text.contains(needle):
			return true
	return false


func _click(branch: Node, text: String) -> bool:
	for button: Button in branch.find_children("*", "Button", true, false):
		if button.text == text and button.is_visible_in_tree() and not button.disabled:
			button.pressed.emit()
			return true
	_expect(false, "Visible button not found: " + text)
	return false


func _press_key(code: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		root.push_input(event)


func _frames(count: int) -> void:
	for frame in count:
		await process_frame


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)


func _finish(phase: String) -> void:
	print("PETERSBURG WALK (%s): %d failures" % [phase, failures])
	quit(0 if failures == 0 else 1)
