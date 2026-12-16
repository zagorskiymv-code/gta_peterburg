extends RefCounted

## Consolidate the opaque ironwork on procedural street fixtures without
## touching the original prop scene, its mantle marker, or the post body.
const FIXTURE = preload("res://scenes/world/props/gas_lamp.tscn")
const Depth = preload("res://scripts/world/static_depth_mesh.gd")
static var _prepared := false
static var _assembly := {}


static func instantiate() -> Node3D:
	var lamp := FIXTURE.instantiate() as Node3D
	if not _prepared:
		_assembly = _bake(lamp)
		_prepared = true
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


static func _can_bake(part: MeshInstance3D, material: StandardMaterial3D) -> bool:
	# This is a fixed, opaque untextured kit, not a generic mesh merger.
	# Leave future authored visibility, materials and non-default meshes alone.
	return (material != null and not material.resource_local_to_scene
			and material.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED
			and material.billboard_mode == BaseMaterial3D.BILLBOARD_DISABLED
			and not material.uv1_triplanar and not material.uv2_triplanar
			and material.albedo_texture == null and not material.normal_enabled
			and not material.detail_enabled and not material.vertex_color_use_as_albedo
			and not material.anisotropy_enabled and not material.heightmap_enabled
			and part.get_script() == null and part.skin == null and part.basis.determinant() > 0.0
			and part.visible and part.layers == 1 and part.material_overlay == null
			and part.transparency == 0.0 and part.sorting_offset == 0.0
			and part.custom_aabb == AABB() and part.extra_cull_margin == 0.0
			and not part.ignore_occlusion_culling and part.lod_bias == 1.0
			and part.gi_mode == GeometryInstance3D.GI_MODE_STATIC and part.gi_lightmap_texel_scale == 1.0
			and part.visibility_range_begin == 0.0 and part.visibility_range_end == 0.0
			and part.visibility_parent.is_empty() and part.mesh is PrimitiveMesh
			and not part.mesh.resource_local_to_scene and part.mesh.get_surface_count() == 1)


static func _bake(lamp: Node3D) -> Dictionary:
	var groups := {}
	var names := PackedStringArray()
	var iron: StandardMaterial3D
	for child in lamp.get_children():
		var part := child as MeshInstance3D
		if part == null or part.is_in_group(&"district_lamp"):
			continue
		var material := part.material_override as StandardMaterial3D
		if not _can_bake(part, material) or (iron != null and material != iron):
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
			if arrays[Mesh.ARRAY_TEX_UV2] != null or arrays[Mesh.ARRAY_INDEX] == null:
				return {}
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
