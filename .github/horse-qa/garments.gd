extends SceneTree

## Identical reviewer entry point on both revisions. No prerecorded poses.
## --fixed-fps 60 --script res://scripts/tools/capture_human_realism.gd -- --out=/absolute/dir
## --probe=1 permits headless layout/physics checks only; it never generates screenshots or FPS.

const LINEUP := "res://scenes/npc/citizen_lineup.tscn"
const PREVIEW := "res://scenes/player/historical_character_preview.tscn"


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
	light.set_process(false)
	light.get_node("DirectionalLight3D").light_energy = 0.59
	stage.get_node("PortraitFill").light_energy = 0.45
	stage.get_node("Stage").material_override.albedo_color = Color(0.25, 0.25, 0.25)
	var lineup := stage.get_node("Lineup")
	var coach := load("res://scenes/npc/citizen_npc.tscn").instantiate() as Node3D
	coach.name = "Coachman"
	coach.set("outfit", load("res://scripts/npc/citizen_wardrobe.gd").Outfit.COACHMAN)
	coach.position = Vector3(0.0,0.0,-3.9)
	stage.add_child(coach)
	coach.set_physics_process(false)
	await _frame(5)
	var subjects := lineup.get_children()
	subjects.append(coach)
	for actor:Node3D in subjects:
		var base := actor.global_position
		for other:Node3D in subjects: other.visible = actor == other
		for side:String in ["front","rear","detail"]:
			if side=="detail" and not str(actor.name) in ["LadyInCape","Overcoat","Worker","LadyInDress","Merchant","Clerk"]: continue
			var detail := side=="detail"
			var aim := base + Vector3.UP*(1.19 if detail else 0.99)
			var angle := 0.42 if side!="rear" else 2.61
			var dist := 1.87 if detail else 3.12
			_look(aim + Vector3(sin(angle)*dist, 0.24, -cos(angle)*dist), aim, 28.0 if detail else 38.5)
			await _frame(3)
			_snap(str(actor.name)+"_"+side,actor)
	stage.queue_free()
	await _frame(2)

func _player() -> void:
	await _frame(1)
