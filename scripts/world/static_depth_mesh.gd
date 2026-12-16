@tool
extends RefCounted

## Only for the immutable, single-surface, non-LOD building kits below.
## The colour surface stays untouched. For eligible depth/shadow passes the
## renderer only needs position, not the separate normal/UV at each seam.
static func unit_box() -> BoxMesh:
	var box := BoxMesh.new()
	var depth := _weld(box)
	if depth != null:
		# PrimitiveMesh has no shadow_mesh property. Keep the resource alive
		# with the original BoxMesh; several world tools rely on its type.
		box.set_meta(&"_static_depth_mesh", depth)
		RenderingServer.mesh_set_shadow_mesh(box.get_rid(), depth.get_rid())
	return box


static func architectural_part(source: ArrayMesh) -> ArrayMesh:
	source.shadow_mesh = _weld(source)
	return source


static func _weld(source: Mesh) -> ArrayMesh:
	var arrays := source.surface_get_arrays(0)
	var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var lookup: Dictionary[Vector3, int] = {}
	var unique := PackedVector3Array()
	var remap := PackedInt32Array()
	for p in positions:
		# Exact position equality only. Never merge nearby mouldings.
		if not lookup.has(p):
			lookup[p] = unique.size()
			unique.append(p)
		remap.append(lookup[p])
	if unique.size() == positions.size():
		return null
	var indices := PackedInt32Array()
	if arrays[Mesh.ARRAY_INDEX] == null:
		indices = remap
	else:
		for i: int in arrays[Mesh.ARRAY_INDEX]:
			indices.append(remap[i])
	var welded := []
	welded.resize(Mesh.ARRAY_MAX)
	welded[Mesh.ARRAY_VERTEX] = unique
	welded[Mesh.ARRAY_INDEX] = indices
	var depth := ArrayMesh.new()
	depth.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, welded)
	return depth
