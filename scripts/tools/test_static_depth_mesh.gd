extends SceneTree

## Compare the actual triangle stream, not just triangle counts or bounds.
const Facades = preload("res://scripts/world/district_facades.gd")
const Island = preload("res://scripts/world/capital1899/island_residential.gd")
const East = preload("res://scripts/world/east_birmingham.gd")

var checked := {}
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(source: Mesh, depth: ArrayMesh) -> void:
	if depth == null or depth.get_surface_count() != 1 or source.get_surface_count() != 1:
		printerr("Missing depth surface: ", source)
		failures += 1
		return
	if checked.has(source):
		return
	var before := source.surface_get_arrays(0)
	var after := depth.surface_get_arrays(0)
	var original: PackedVector3Array = before[Mesh.ARRAY_VERTEX]
	var compact: PackedVector3Array = after[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = after[Mesh.ARRAY_INDEX]
	var count: int = original.size() if before[Mesh.ARRAY_INDEX] == null else before[Mesh.ARRAY_INDEX].size()
	if compact.size() >= original.size() or count != indices.size() or depth.get_aabb() != source.get_aabb():
		printerr("Mismatched bounds or topology for ", source)
		failures += 1
		return
	for i in count:
		var old: int = i if before[Mesh.ARRAY_INDEX] == null else before[Mesh.ARRAY_INDEX][i]
		if original[old] != compact[indices[i]]:
			printerr("Triangle corner mismatch at ", i)
			failures += 1
			return
	checked[source] = Vector2i(original.size(), compact.size())
	if source is BoxMesh:
		var canonical := BoxMesh.new().surface_get_arrays(0)
		if before != canonical or compact.size() != 8:
			printerr("The original box or its eight unique corners changed")
			failures += 1


func _run() -> void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/world_scene"))
	await scene_changed
	var districts := 0
	var pieces := 0
	var source_vertices := 0
	var depth_vertices := 0
	var islands := 0
	_check(Facades.unit_box, Facades.unit_box.get_meta(&"_static_depth_mesh", null))
	for node in current_scene.get_children():
		if not node is East:
			continue
		districts += 1
		var box: BoxMesh = node.shapes.box
		_check(box, box.get_meta(&"_static_depth_mesh", null))
		if node.shapes.has(Island.ROOF):
			for key in [Island.ROOF, Island.SURROUND, Island.FLAT_SURROUND, Island.LINTEL]:
				var part: ArrayMesh = node.shapes[key]
				_check(part, part.shadow_mesh)
				islands += 1
	for node: MultiMeshInstance3D in current_scene.find_children("*", "MultiMeshInstance3D", true, false):
		if not node.multimesh or not checked.has(node.multimesh.mesh) or node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			continue
		var counts: Vector2i = checked[node.multimesh.mesh]
		var n := node.multimesh.instance_count
		pieces += n
		source_vertices += n * counts.x
		depth_vertices += n * counts.y
	if districts < 4 or islands != 4 or pieces < 1000 or depth_vertices >= source_vertices:
		failures += 1
	print("STATIC DEPTH: %d districts, %d welded sources, %d shadow-enabled instances; %d -> %d position records (inventory, not visible GPU work); %d failures" % [districts,checked.size(),pieces,source_vertices,depth_vertices,failures])
	quit(int(failures > 0))
