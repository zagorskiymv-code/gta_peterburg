extends SceneTree
const LAB := "res://scenes/tools/character_realism_lab.tscn"
var lab
var records: Array[Dictionary] = []
var out: String
var rendered: bool
var failed := false

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	out = OS.get_cmdline_user_args()[0].trim_prefix("--out=")
	rendered = DisplayServer.get_name() != "headless"
	seed(1899)
	lab = load(LAB).instantiate()
	root.add_child(lab)
	current_scene = lab
	lab.get_node("HUD").hide()
	lab._view.select(3)
	await process_frame
	for role in 15:
		lab._role.select(role)
		lab._identity.set_value_no_signal(1899 + 137 * role)
		lab._spawn()
		await _shot("portrait_%02d" % role, 4)
	lab._view.select(2)
	lab._move.select(1)
	for role in [0, 3, 4, 5, 7, 8, 10, 13, 14]:
		lab._role.select(role)
		lab._identity.set_value_no_signal(1899 + 137 * role)
		lab._spawn()
		await _shot("wardrobe_%02d" % role, 18)
	lab._role.select(9)
	lab._identity.set_value_no_signal(228)
	lab._view.select(3)
	lab._move.select(0)
	lab._spawn()
	await _shot("student_face", 4)
	lab._view.select(2)
	lab._move.select(1)
	lab._spawn()
	await _shot("student_frock", 18)
	lab._role.select(7)
	lab._identity.set_value_no_signal(1899 + 137 * 7)
	lab._surface.select(1)
	lab._build()
	lab._view.select(1)
	lab._spawn()
	lab.get_node("HUD").show()
	lab.overlay.debug = true
	await _shot("debug", 89)
	var d := {"engine":Engine.get_version_info().string, "rendered":rendered, "method":RenderingServer.get_current_rendering_method(),
			"adapter":RenderingServer.get_video_adapter_name() if rendered else "HEADLESS", "display":DisplayServer.get_name(),
			"viewport":[root.size.x, root.size.y], "captures":records,"valid":not failed}
	var f := FileAccess.open(out.path_join("captures.json"), FileAccess.WRITE)
	if not f:
		quit(3)
		return
	f.store_string(JSON.stringify(d, "  ")+"\n")
	f.close()
	print("HR5_CAPTURE ", JSON.stringify([records.size(), rendered, d.adapter, d.method, not failed]))
	quit(int(failed))

func _shot(label: String, ticks: int) -> void:
	lab.get_node("HUD").visible = label == "debug"
	for i in ticks:
		await process_frame
		if rendered:
			await RenderingServer.frame_post_draw
	var face: Vector3 = lab.visual.call("head_hit_center")
	var pixel: Vector2 = lab.camera.unproject_position(face)
	var r := {"shot":label,"role":lab._role.selected,"tick":lab._ticks,"seed":lab._identity.value,
			"eye":str(lab.camera.global_position), "center":str(face),"pixel":str(pixel),"fov":lab.camera.fov}
	if rendered:
		var img := root.get_texture().get_image()
		if not img or img.is_empty() or img.save_png(out.path_join(label+".png")) != OK:
			push_error("Failed to render " + label)
			failed = true
		if not Rect2(Vector2.ZERO, Vector2(root.size)).has_point(pixel):
			push_error("Character outside frame " + label)
			failed = true
	records.append(r)

