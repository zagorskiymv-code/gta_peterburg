extends RefCounted

## Consolidate the opaque ironwork on procedural street fixtures without
## touching the original prop scene, its mantle marker, or the post body.
const FIXTURE = preload("res://scenes/world/props/gas_lamp.tscn")
const Depth = preload("res://scripts/world/static_depth_mesh.gd")
static var _assembly := {}


static func instantiate() -> Node3D:
	var lamp := FIXTURE.instantiate() as Node3D
	if _assembly.is_empty():
		_assembly = _bake(lamp)
	if _assembly.is_empty():
		return lamp
	for name in _assembly.parts:
		# Keep authored node paths and transforms; the exact shared assembly
		# is now the sole render base for these static mesh parts.
		var part := lamp.get_node(NodePath(name)) as MeshInstance3D
		part.mesh = null
	for cast: int in _assembly.meshes:
		var mesh := MeshInstance3D.new()
		mesh.name = "Ironwork" if cast else "IronworkDetails"
		mesh.mesh = _assembly.meshes[cast]
		mesh.material_override = _assembly.material
		mesh.cast_shadow = cast as GeometryInstance3D.ShadowCastingSetting
		lamp.add_child(mesh, true)
	return lamp


static func _bake(lamp: Node3D) -> Dictionary:
	var groups := {}
	var names := PackedStringArray()
	var iron: StandardMaterial3D
	for child in lamp.get_children():
		var part := child as MeshInstance3D
		if part == null or part.is_in_group(&"district_lamp"):
			continue
		var material := part.material_override as StandardMaterial3D
		# Decline the entire bake on an authored feature the assembly
		# cannot encode. There is no material or layer approximation.
		if (material == null or material.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED
				or material.albedo_texture != null or material.normal_enabled
				or material.detail_enabled or material.vertex_color_use_as_albedo
				or part.material_overlay != null or not part.visible or part.layers != 1
				or part.visibility_range_begin != 0.0 or part.visibility_range_end != 0.0
				or not part.visibility_parent.is_empty() or part.mesh == null or part.mesh.get_surface_count() != 1
				or (iron != null and material != iron)):
			return {}
		iron = material
		var cast := int(part.cast_shadow)
		if not groups.has(cast):
			groups[cast] = []
		groups[cast].append(part)
		names.append(part.name)
	var meshes := {}
	for cast in groups:
		var positions := PackedVector3Array()
		var normals := PackedVector3Array()
		var texcoords := PackedVector2Array()
		var indices := PackedInt32Array()
		for part: MeshInstance3D in groups[cast]:
			var arrays := part.mesh.surface_get_arrays(0)
			var pos: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normal: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
			var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			var to_normal := part.basis.inverse().transposed()
			var base := positions.size()
			for i in pos.size():
				positions.append(part.transform * pos[i])
				normals.append((to_normal * normal[i]).normalized())
				texcoords.append(uv[i])
			for i in index:
				indices.append(base + i)
		var merged := []
		merged.resize(Mesh.ARRAY_MAX)
		merged[Mesh.ARRAY_VERTEX] = positions
		merged[Mesh.ARRAY_NORMAL] = normals
		merged[Mesh.ARRAY_TEX_UV] = texcoords
		merged[Mesh.ARRAY_INDEX] = indices
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, merged)
		meshes[cast] = Depth.architectural_part(mesh) if cast else mesh
	return {"parts":names,"material":iron,"meshes":meshes}
