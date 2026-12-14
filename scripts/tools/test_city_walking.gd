extends SceneTree

## For the cache regression: python3 scripts/tools/test_humans_cold_start.py
## For a normal run with the current project's imported assets:
## godot --headless --fixed-fps 60 --script res://scripts/tools/test_city_walking.gd
## Test the actual startup path, not just controllers on an artificial floor.

var _failures := 0
var _player: CharacterBody3D
var _citizens: Array[Node]
var _starts := {}
var _swing := {}


func _initialize() -> void:
	_run.call_deferred()


func _expect(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		_failures += 1


func _key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _check_rig(actor: Node3D) -> void:
	var visual := actor.get_node_or_null("CharacterVisual")
	var rig := visual.get("_hero_rig") as Skeleton3D if visual else null
	var suit := rig.get_node_or_null("TailoredCostume") as MeshInstance3D if rig else null
	_expect(visual != null and visual.get("appearance") != null and visual.get("_hero_motion") != null
			and suit != null and suit.mesh != null and suit.skin != null
			and suit.skin.get_bind_count() == rig.get_bone_count()
			and rig.find_bone("LeftFoot") >= 0 and rig.find_bone("RightFoot") >= 0,
			"Character setup failed at %s" % actor.get_path())


func _sample(actor: Node3D) -> void:
	var visual = actor.get_node("CharacterVisual")
	var rig: Skeleton3D = visual._hero_rig
	var left := rig.get_bone_global_pose(rig.find_bone("LeftFoot")).origin
	var right := rig.get_bone_global_pose(rig.find_bone("RightFoot")).origin
	var span: Vector2 = _swing.get(actor, Vector2(INF, -INF))
	_swing[actor] = Vector2(minf(span.x, left.z - right.z), maxf(span.y, left.z - right.z))
	_expect(rig.to_global(left).distance_to(visual.ankles[0].global_position) < 0.001
			and rig.to_global(right).distance_to(visual.ankles[1].global_position) < 0.001,
			"Stale skeleton pose: %s" % actor.name)


func _walk(key: Key, direction: Vector3, sprint := false) -> void:
	var start := _player.global_position
	var label := OS.get_keycode_string(key) + (" + Shift" if sprint else "")
	_swing.erase(_player)
	if sprint:
		_key(KEY_SHIFT, true)
	_key(key, true)
	for tick in 90:
		await physics_frame
		_sample(_player)
		if tick % 4 == 0:
			for resident: Node3D in _citizens:
				if resident.is_visible_in_tree() and resident.global_position.distance_to(_starts[resident]) > 0.35:
					_sample(resident)
	_key(key, false)
	if sprint:
		_key(KEY_SHIFT, false)
	var distance := (_player.global_position - start).dot(direction)
	var span: Vector2 = _swing[_player]
	var speed := _player.velocity.dot(direction)
	print("CITY WALK ", label, " travel=", distance, " terminal=", speed, " ankle sweep=", span)
	_expect(distance > (3.0 if sprint else 1.25) and absf(speed - (4.05 if sprint else 1.28)) < 0.03,
			"Incorrect camera-relative movement: " + label)
	_expect(span.x < -0.20 and span.y > 0.20, "Feet did not alternate: " + label)
	for tick in 60:
		await physics_frame
	_expect(_player.velocity.length() < 0.01 and _player.is_on_floor(), "Did not stop: " + label)


func _run() -> void:
	seed(1899)
	var scene := load(ProjectSettings.get_setting("application/run/world_scene")) as PackedScene
	if scene == null:
		push_error("Cannot load gameplay scene")
		quit(1)
		return
	# Use the production world, but don't load or overwrite a personal city save.
	var world := scene.instantiate()
	world.set_meta(&"performance_benchmark", true)
	root.add_child(world)
	current_scene = world
	_player = current_scene.get_node("PlayerSpawn/Player")
	_citizens = get_nodes_in_group(&"street_citizens")
	_check_rig(_player)
	_expect(_citizens.size() >= 96, "Street population did not initialize")
	for resident: Node3D in _citizens:
		_check_rig(resident)
		_starts[resident] = resident.global_position
	if _failures == 0:
		for tick in 20:
			await physics_frame
		var camera := root.get_camera_3d()
		_expect(camera == _player.get_game_camera()
				and _player.character_visual._hero_rig.get_node("TailoredCostume").is_visible_in_tree(),
				"Playable camera or costume is inactive")
		var forward := -camera.global_basis.z.slide(Vector3.UP).normalized()
		var right := camera.global_basis.x.slide(Vector3.UP).normalized()
		# Run out of the spawn lane before testing the four turns on open pavement.
		await _walk(KEY_W, forward, true)
		await _walk(KEY_W, forward)
		await _walk(KEY_A, -right)
		await _walk(KEY_S, -forward)
		await _walk(KEY_D, right)
		var walkers := 0
		for resident in _citizens:
			var span: Vector2 = _swing.get(resident, Vector2.ZERO)
			if span.x < -0.10 and span.y > 0.10:
				walkers += 1
		print("CITY RESIDENTS initialized=", _citizens.size(), " walking=", walkers)
		_expect(walkers >= 2, "No moving crowd with alternating feet")
	print("CITY WALKING: %d failures" % _failures)
	quit(int(_failures > 0))
