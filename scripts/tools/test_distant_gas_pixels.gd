extends SceneTree
## Actual renderer diagnostic, with the same production mantle-building path.
## Compare against a hidden-batch capture under the same sky/exposure each time.
## The city benchmark exercises the same shader on the full real lamp inventory.
const LIGHTING := preload("res://scenes/world/district/evening_lighting.tscn")
const Atmosphere = preload("res://scripts/world/district_atmosphere.gd")
var failures := 0
var view: SubViewport
var light: Atmosphere
var cam: Camera3D

func _initialize() -> void:
	_run.call_deferred()

func _shot() -> Image:
	for frame in 2:
		await process_frame
		await RenderingServer.frame_post_draw
	return view.get_texture().get_image()

func _difference() -> int:
	# The artificial backdrop is static; search only around the projected glass.
	var batch := light._distant_mantles
	var visible := batch.visible
	batch.hide()
	var blank := await _shot()
	batch.visible = visible
	var actual := await _shot()
	var p := Vector2i(cam.unproject_position(Vector3(0, 0, -94.0)))
	var count := 0
	for y in range(p.y - 7, p.y + 8):
		for x in range(p.x - 7, p.x + 8):
			var a := actual.get_pixel(x, y)
			var b := blank.get_pixel(x, y)
			if a.r - b.r > 0.035 and a.r - b.r > a.b - b.b:
				count += 1
	return count

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("A real renderer is required for the optical test")
		quit(2)
		return
	view = SubViewport.new()
	view.size = Vector2i(640, 360)
	view.own_world_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	light = LIGHTING.instantiate() as Atmosphere
	view.add_child(light)
	light.set_process(false)
	cam = Camera3D.new()
	view.add_child(cam)
	cam.make_current()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.055, 0.065, 0.08)
	cam.environment = env
	light._build_distant_mantles(PackedVector3Array([Vector3(0, 0, -94.0)]))
	light.restore_city_time(23 * 60)
	var far_lit := await _difference()
	cam.position.z = 66.0
	var farther_lit := await _difference()
	cam.position.z = -89.0
	var near_addition := await _difference()
	cam.position.z = 0.0
	var wall := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(7, 7, 1)
	wall.mesh = box
	wall.position.z = -60.0
	view.add_child(wall)
	var hidden := await _difference()
	wall.hide()
	light.restore_city_time(12 * 60)
	var day := await _difference()
	if far_lit < 3 or farther_lit < 1 or near_addition != 0 or hidden != 0 or day != 0:
		failures += 1
		push_error("Far flames must be visible only at night, not through an opaque wall or on top of nearby real panes")
	print("DISTANT GAS PIXELS: ", JSON.stringify({"warm_px_94m":far_lit, "warm_px_160m":farther_lit,
			"close_extra":near_addition, "behind_wall":hidden, "midday":day,"failures":failures}))
	quit(int(failures > 0))
