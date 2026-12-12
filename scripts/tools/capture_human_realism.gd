extends SceneTree

## Identical reviewer entry point on both revisions. No prerecorded poses.
## --fixed-fps 60 --script res://scripts/tools/capture_human_realism.gd -- --out=/absolute/dir
## --probe=1 permits headless layout/physics checks only; it never generates screenshots or FPS.

const LINEUP := "res://scenes/npc/citizen_lineup.tscn"
const PREVIEW := "res://scenes/player/historical_character_preview.tscn"
const Wardrobe = preload("res://scripts/npc/citizen_wardrobe.gd")
const PLAYER := "res://scenes/player/player.tscn"
const FACE_NAMES := ["Worker", "LadyInCape", "Sentry", "Merchant", "Townswoman", "Elder"]
const WALK_FRAMES := [12, 20, 28, 36, 44, 52, 60, 68, 76, 84, 92, 100, 108, 116, 124, 132]
var out: String
var rendered: bool
var cam: Camera3D
var stage: Node3D
var records: Array[Dictionary] = []
var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _arg(key: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(key + "="):
			return a.trim_prefix(key + "=")
	return ""


func _run() -> void:
	out = _arg("--out")
	rendered = DisplayServer.get_name() != "headless"
	if not out.is_absolute_path() or (not rendered and _arg("--probe") != "1") \
			or DirAccess.make_dir_recursive_absolute(out) != OK:
		push_error("Need absolute --out directory and real renderer for captures")
		quit(2)
		return
	seed(1899)
	Engine.max_fps = 0
	if rendered:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	await _lineup()
	await _player()
	var report := {
		"engine":Engine.get_version_info().string, "rendered":rendered,
		"method":RenderingServer.get_current_rendering_method(), "display":DisplayServer.get_name(),
		"adapter":RenderingServer.get_video_adapter_name() if rendered else "HEADLESS",
		"viewport":[root.size.x, root.size.y], "ticks":Engine.physics_ticks_per_second,
		"seed":1899, "captures":records, "valid":not failed
	}
	var file := FileAccess.open(out.path_join("captures.json"), FileAccess.WRITE)
	if not file:
		quit(3)
		return
	file.store_string(JSON.stringify(report, "  ") + "\n")
	file.close()
	print("HR5_CAPTURE ", JSON.stringify([records.size(), rendered, report.adapter, report.method, not failed]))
	quit(int(failed))


func _frame(count: int = 1) -> void:
	for i in count:
		await process_frame
		if rendered:
			await RenderingServer.frame_post_draw


func _look(eye: Vector3, aim: Vector3, fov: float) -> void:
	cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	cam.fov = fov
	cam.global_position = eye
	cam.look_at(aim)
	cam.make_current()


func _snap(title: String, actor: Node3D) -> void:
	var visual := actor.get_node("CharacterVisual") as Node3D
	var row := {
		"shot":title, "actor":str(actor.name), "position":str(actor.global_position),
		"head":str(visual.head.to_global(Vector3(0.0, 0.17, -0.07))),
		"phase":visual.phase, "pose":int(visual.pose),
		"camera":str(cam.global_position), "direction":str(-cam.global_basis.z), "fov":cam.fov,
		"left_ankle":str(visual.ankles[0].global_position), "right_ankle":str(visual.ankles[1].global_position)
	}
	if rendered:
		var img := root.get_texture().get_image()
		if not img or img.is_empty() or img.save_png(out.path_join(title + ".png")) != OK:
			push_error("Invalid frame: " + title)
			failed = true
	records.append(row)


func _portrait(actor: Node3D) -> void:
	var visual := actor.get_node("CharacterVisual") as Node3D
	# Keep the same moment of the blink cycle in both review builds.
	visual.set("_blink_time", 0.0)
	var aim: Vector3 = visual.head.to_global(Vector3(0, 0.17, -0.07))
	var eye: Vector3 = visual.head.to_global(Vector3(0, 0.17, -0.12))
	_look(eye + visual.global_basis * Vector3(0.22, 0.001, -0.53), aim, 34.0)
	await _frame(3)
	_snap("face_" + str(actor.name), actor)


func _lineup() -> void:
	stage = load(LINEUP).instantiate() as Node3D
	root.add_child(stage)
	current_scene = stage
	cam = stage.get_node("Camera")
	stage.get_node("Instructions").hide()
	var light := stage.get_node("Lighting")
	light.set("day_duration", 1.0e12)
	light.call("restore_city_time", 780)
	light.set("weather", 0)
	light.call("_update_lighting")
	# Fixed reviewer-only exposure. Prevent clipped white shirts on stock GL daylight.
	light.set_process(false)
	light.get_node("DirectionalLight3D").light_energy = 0.42
	stage.get_node("PortraitFill").light_energy = 0.34
	stage.get_node("Stage").material_override.albedo_color = Color(0.21, 0.22, 0.23)
	await _frame(12)
	var lineup := stage.get_node("Lineup")
	for actor_name in FACE_NAMES:
		await _portrait(lineup.get_node(actor_name))
	for offset in [7.6, 2.3, -3.0, -7.8]:
		_look(Vector3(offset, 1.17, -3.8), Vector3(offset, 1.0, 0.0), 38.0)
		await _frame(3)
		var actor: Node3D = lineup.get_child([7.6, 2.3, -3.0, -7.8].find(offset) * 3 + 1)
		_snap("row_" + str(actor.name), actor)
	stage.set("walking", true)
	await _frame(14)
	for actor_name in ["LadyInCape", "Worker"]:
		var actor: Node3D = lineup.get_node(actor_name)
		var base := actor.global_position
		_look(base + Vector3(1.82, 1.18, -2.6), base + Vector3.UP * 1.0, 40.5)
		await _frame(4)
		_snap("stride_" + actor_name, actor)
	stage.set("walking", false)
	await _frame(14)
	await _portrait(lineup.get_node("Patrolman"))
	var baranov := load("res://scenes/npc/baranov.tscn").instantiate() as Node3D
	baranov.position = Vector3(0.0, 0.0, -4.0)
	stage.add_child(baranov)
	await _portrait(baranov)
	var coach := load("res://scenes/npc/citizen_npc.tscn").instantiate() as Node3D
	coach.name = "Coachman"
	coach.set("outfit", Wardrobe.Outfit.COACHMAN)
	coach.position = Vector3(-2.0, 0.0, -4.0)
	stage.add_child(coach)
	coach.set_physics_process(false)
	await _portrait(coach)
	# Evening wet material response under one warm point light; not a cost probe.
	light.call("restore_city_time", 1380)
	light.set("weather", 2)
	for key in ["_cloud_cover", "_surface_wetness", "_rain_strength"]:
		light.set(key, 1.0)
	light.call("_update_lighting")
	stage.get_node("PortraitFill").light_energy = 0.04
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.73, 0.40)
	lamp.light_energy = 1.35
	lamp.omni_range = 4.0
	lamp.position = Vector3(0.95, 2.33, -5.45)
	stage.add_child(lamp)
	_look(Vector3(0.30, 1.60, -5.35), Vector3(0, 1.49, -4.0), 37.0)
	await _frame(5)
	_snap("gaslight_Baranov", baranov)
	RenderingServer.global_shader_parameter_set(&"district_rain", 0.0)
	RenderingServer.global_shader_parameter_set(&"district_wetness", 0.0)
	RenderingServer.global_shader_parameter_set(&"district_lamplight", 0.0)
	stage.queue_free()
	await _frame(2)


func _tread(center: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	var surface := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.44, 0.43, 0.40)
	mat.roughness = 0.87
	mesh.size = size
	mesh.material = mat
	surface.mesh = mesh
	shape.size = size
	collision.shape = shape
	body.position = center
	body.add_child(collision)
	body.add_child(surface)
	stage.add_child(body)


func _player() -> void:
	stage = load(PREVIEW).instantiate() as Node3D
	# Preserve the actual preview lights and background, use the live player and Jolt.
	for child in ["Front", "Profile", "Back", "Floor"]:
		stage.get_node(child).free()
	root.add_child(stage)
	current_scene = stage
	cam = stage.get_node("Camera3D")
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-31.0, 164.0, 0.0)
	fill.light_energy = 0.32
	stage.get_node("KeyLight").light_energy = 0.43
	stage.get_node("Environment").environment.ambient_light_energy = 0.48
	fill.light_color = Color(0.94, 0.91, 0.87)
	stage.add_child(fill)
	_tread(Vector3(0, -0.5, 0), Vector3(30, 1, 100))
	# Same tread geometry as test_human_footwork, translated -5 metres in X.
	_tread(Vector3(0, 0.075, -3.5), Vector3(2, 0.15, 5))
	_tread(Vector3(0, 0.15, -3.7), Vector3(2, 0.30, 4.6))
	_tread(Vector3(0, 0.225, -3.9), Vector3(2, 0.45, 4.2))
	var hero := load(PLAYER).instantiate() as CharacterBody3D
	hero.position = Vector3(0, 0.01, 0.0)
	stage.add_child(hero)
	_look(Vector3(1.6, 1.24, -2.8), Vector3(0, 1, 0), 39.0)
	await _frame(18)
	_snap("hero_standing", hero)
	await _portrait(hero)
	# Non-violent balance response from the production visual, no equipment or injuries.
	_look(Vector3(1.6, 1.24, -2.8), Vector3(0, 1, 0), 39.0)
	hero.get_node("CharacterVisual").call("react_to_damage", Vector3(0.9, 0, 0.5))
	await _frame(5)
	_snap("hero_balance", hero)
	await _frame(24)
	_look(Vector3(4.2, 1.22, -1.45), Vector3(0, 1.15, -1.45), 38.0)
	Input.action_press("move_forward")
	for frame in range(1, WALK_FRAMES[-1] + 1):
		await _frame()
		if frame in WALK_FRAMES:
			_snap("tread_%03d" % frame, hero)
	Input.action_release("move_forward")
	await _frame(22)
	if hero.position.y < 0.42 or hero.position.z > -2.45:
		failed = true
		push_error("Live player failed the staircase: " + str(hero.position))
	_snap("hero_stopped", hero)
