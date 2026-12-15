extends SceneTree

## Requires a renderer. Test lighting and animated shadows in a single MultiMesh.
const East := preload("res://scripts/world/east_birmingham.gd")
const G := preload("res://scripts/world/district_geometry.gd")
const Surfaces := preload("res://scripts/world/district_surfaces.gd")

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var scene := Node3D.new()
	root.add_child(scene)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 10.0
	camera.position.z = 8.0
	camera.environment = Environment.new()
	camera.environment.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	scene.add_child(camera)
	var panes: Array[Transform3D] = []
	for y in 8:
		for x in 8:
			panes.append(G.box_transform(Vector3(x - 3.5, y - 3.5, 0), Vector3(0.7, 0.8, 0.1)))
	G.batch(scene, "Windows", BoxMesh.new(), Surfaces.glazing(), panes)
	var windows := scene.get_node("Windows") as MultiMeshInstance3D
	var district_ok := await _check(camera, panes)
	var district_visits := await _visits(camera, windows, panes)
	var east := East.new()
	east._palette()
	windows.material_override = east.finishes["glass"]
	var east_ok := await _check(camera, panes)
	var east_visits := await _visits(camera, windows, panes)
	east.solid.free()
	east.free()
	quit(int(not district_ok or not east_ok or not district_visits or not east_visits))


func _check(camera: Camera3D, panes: Array[Transform3D]) -> bool:
	RenderingServer.global_shader_parameter_set(&"district_lamplight", 1.0)
	var first := await _sample(camera, panes, 1200)
	var later := await _sample(camera, panes, 1248)
	var restored := await _sample(camera, panes, 1200)
	RenderingServer.global_shader_parameter_set(&"district_lamplight", 0.0)
	var day := await _sample(camera, panes, 720)
	var on := 0
	var off := 0
	for i in first.size():
		on += int(later[i] and not first[i])
		off += int(first[i] and not later[i])
	print("WINDOWS: on=", on, " off=", off, " restored=", first == restored, " daylight=", day.count(true))
	return on > 0 and off > 0 and first == restored and not day.has(true)


func _sample(camera: Camera3D, panes: Array[Transform3D], minute: int) -> Array[bool]:
	RenderingServer.global_shader_parameter_set(&"district_minutes", minute)
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var lit: Array[bool] = []
	for pane in panes:
		var uv := camera.unproject_position(pane.origin) / root.get_visible_rect().size
		var pixel := Vector2i(uv * Vector2(image.get_size()))
		lit.append(image.get_pixelv(pixel).r > 0.08)
	return lit


# Watch both halves of a full-size window just below the transom. A
# bright -> asymmetric -> bright sequence distinguishes a visit from a
# room switching off. Compare with the same pixels outside the effect range.
func _visits(camera: Camera3D, windows: MultiMeshInstance3D, panes: Array[Transform3D]) -> bool:
	var points: Array[Vector2i] = []
	var scale := Vector2(root.get_texture().get_image().get_size()) / root.get_visible_rect().size
	for i in panes.size():
		var at := panes[i].origin
		at.y *= 1.2
		windows.multimesh.set_instance_transform(i, G.box_transform(at, Vector3(0.71, 1.15, 0.02)))
		for x in [-0.19, 0.19]:
			var screen := camera.unproject_position(at + Vector3(x, -0.21, 0))
			points.append(Vector2i(screen * scale))
		points.append(Vector2i(camera.unproject_position(at + Vector3.UP * 0.39) * scale))
	RenderingServer.global_shader_parameter_set(&"district_lamplight", 1.0)
	var stages := PackedByteArray()
	stages.resize(panes.size())
	for tick in 36:
		RenderingServer.global_shader_parameter_set(&"district_minutes", 1200.0 + tick)
		camera.position.z = 75
		await RenderingServer.frame_post_draw
		var far := root.get_texture().get_image()
		camera.position.z = 8
		await RenderingServer.frame_post_draw
		var near := root.get_texture().get_image()
		for i in panes.size():
			var a := points[i * 3]
			var b := points[i * 3 + 1]
			var above := points[i * 3 + 2]
			if absf(near.get_pixelv(above).r - far.get_pixelv(above).r) > 0.025:
				printerr("Unexpected shadow above head height")
				return false
			var left := far.get_pixelv(a).r
			var right := far.get_pixelv(b).r
			if minf(left, right) < 0.08:
				stages[i] = 0 if stages[i] < 3 else 3
				continue
			var left_ratio := near.get_pixelv(a).r / left
			var right_ratio := near.get_pixelv(b).r / right
			if stages[i] == 1 and absf(left_ratio - right_ratio) > 0.45:
				stages[i] = 2
			elif minf(left_ratio, right_ratio) > 0.98 and stages[i] in [0, 2]:
				stages[i] += 1
	for i in panes.size():
		windows.multimesh.set_instance_transform(i, panes[i])
	var complete := stages.count(3)
	print("Complete window visits: ", complete, " of ", panes.size())
	return complete > 0 and complete < panes.size()
