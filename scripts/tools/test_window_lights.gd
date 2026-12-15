extends SceneTree

## Requires a renderer. Sample the centres of individual panes in one MultiMesh.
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
	var east := East.new()
	east._palette()
	windows.material_override = east.finishes["glass"]
	var east_ok := await _check(camera, panes)
	east.solid.free()
	east.free()
	quit(int(not district_ok or not east_ok))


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
