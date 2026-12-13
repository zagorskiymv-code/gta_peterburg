extends SceneTree

## Tool only. Rebuild from the repo's sam.zip-derived hero meshes.
## godot --headless --path . --script res://scripts/tools/bake_human_anatomy.gd
## ImporterMesh simplification is deliberately NOT called from the game.
const OUTPUT := "res://resources/characters/anatomy/"
const INPUT := "res://resources/characters/hero/"


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT))
	# Budget in triangles. Keep seam positions, all source UV islands and
	# the original surface normals. Both eyes live on the same atlas.
	var atlas := ArrayMesh.new()
	for key: String in ["face", "neck", "eyes", "eyebrows", "hair"]:
		var budget: int = {"face":4100, "neck":550, "eyes":1100, "eyebrows":225, "hair":1800}[key]
		var tiers := _reduce(key, budget)
		var surface := atlas.get_surface_count()
		atlas.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, tiers.base)
		atlas.surface_set_name(surface, key)
		atlas.set_meta(key + "_indices", tiers.lods)
	if not _save(atlas, "portrait"):
		return
	for side: String in ["left", "right"]:
		var hand := ArrayMesh.new()
		var arm := load(INPUT + side + "_arm.res") as ArrayMesh
		hand.set_meta("phalanges", arm.get_meta("phalanges"))
		var tiers := _reduce(side + "_arm", 900, true)
		hand.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, tiers.base, [], tiers.lods)
		if not _save(hand, side + "_hand"):
			return
	quit()


func _save(mesh: ArrayMesh, label: String) -> bool:
	if ResourceSaver.save(mesh, OUTPUT + label + ".res", ResourceSaver.FLAG_COMPRESS) == OK:
		return true
	push_error("Could not save " + label)
	quit(1)
	return false


func _reduce(label: String, budget: int, wrist := false) -> Dictionary:
	var data := (load(INPUT + label + ".res") as ArrayMesh).surface_get_arrays(0)
	var points: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var old: PackedInt32Array = data[Mesh.ARRAY_INDEX]
	if label == "eyes":
		# The export contains a transparent outer hull and a pigmented
		# recess under each cornea. Transfer optical curvature to the iris
		# itself: one opaque layer, no concave sky hotspot or cutout mip.
		var map := Image.new()
		var error := map.load_png_from_buffer(FileAccess.get_file_as_bytes(INPUT + "eyes_albedo.png"))
		assert(error == OK)
		var uv: PackedVector2Array = data[Mesh.ARRAY_TEX_UV]
		var normals: PackedVector3Array = data[Mesh.ARRAY_NORMAL]
		var opaque := PackedInt32Array()
		for tri in range(0, old.size(), 3):
			var alpha := map.get_pixelv(Vector2i(uv[old[tri]] * Vector2(map.get_size()))).a
			if alpha > .5:
				opaque.append_array(old.slice(tri, tri+3))
		assert(opaque.size() == 1060 * 3)
		for i in points.size():
			var p := points[i]
			var centre := Vector3(signf(p.x) * .0315, .184, -.112)
			var r := Vector2(p.x - centre.x, p.y - centre.y).length()
			var influence := (1. - smoothstep(.0045, .009, r)) * smoothstep(.116, .122, -p.z)
			p.z = lerpf(p.z, centre.z - sqrt(maxf(0., .0152 * .0152 - r * r)), influence)
			normals[i] = normals[i].lerp((p - centre).normalized(), influence).normalized()
			points[i] = p
		data[Mesh.ARRAY_INDEX] = opaque
		data[Mesh.ARRAY_VERTEX] = points
		data[Mesh.ARRAY_NORMAL] = normals
	if wrist:
		# The cuff conceals the proximal cut. Retain the complete wrist down
		# through the knuckles and distal phalanges, including blend weights.
		var cut := PackedInt32Array()
		for tri in range(0, old.size(), 3):
			if minf(points[old[tri]].y, minf(points[old[tri+1]].y, points[old[tri+2]].y)) < -.195:
				cut.append_array(old.slice(tri, tri+3))
		data[Mesh.ARRAY_INDEX] = cut
	var tool := SurfaceTool.new()
	tool.create_from_arrays(data)
	tool.deindex()
	tool.index()
	var source := tool.commit_to_arrays()
	# Positions plus UV must survive simplification. Skin and rigid-bind
	# slots are copied from the original vertices, not re-projected.
	var merger := ImporterMesh.new()
	var static_surface := source.duplicate()
	static_surface[Mesh.ARRAY_BONES] = null
	static_surface[Mesh.ARRAY_WEIGHTS] = null
	merger.add_surface(Mesh.PRIMITIVE_TRIANGLES, static_surface)
	merger.generate_lods(35.0, 60.0, [])
	var levels: Array[PackedInt32Array] = [source[Mesh.ARRAY_INDEX]]
	for i in merger.get_surface_lod_count(0):
		levels.append(merger.get_surface_lod_indices(0, i))
	var start := 0
	while start + 1 < levels.size() and levels[start].size() > budget * 3:
		start += 1
	var map := {}
	var index_sets: Array[PackedInt32Array] = []
	for i in range(start, levels.size()):
		var optimized := PackedInt32Array()
		for index in levels[i]:
			assert(index < source[Mesh.ARRAY_VERTEX].size())
			if not map.has(index):
				map[index] = map.size()
			optimized.append(map[index])
		index_sets.append(optimized)
	var reduced := []
	reduced.resize(Mesh.ARRAY_MAX)
	for channel in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS]:
		if source[channel] == null:
			continue
		var result = source[channel].slice(0, 0)
		var stride := 4 if channel in [Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS] else 1
		for index: int in map:
			for offset in stride:
				result.append(source[channel][index * stride + offset])
		reduced[channel] = result
	reduced[Mesh.ARRAY_INDEX] = index_sets[0]
	var lods := {}
	var counts := PackedInt32Array([index_sets[0].size()/3])
	for level in range(1, mini(index_sets.size(), 5)):
		lods[[.003, .007, .016, .034][level-1]] = index_sets[level]
		counts.append(index_sets[level].size()/3)
	print(label, " vertices=", map.size(), " triangle levels=", counts)
	return {"base": reduced, "lods": lods}
