extends RefCounted

# Sections run along local Z. Each stores Z, centre Y and the two radii.
static func build(sections: Array[Vector4], sides := 16, pleats := 0, depth := 0.0) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var length := sections[-1].x - sections[0].x
	for row in sections.size():
		var section := sections[row]
		var along := (section.x - sections[0].x) / length
		for side in range(sides + 1):
			var angle := TAU * float(side % sides) / sides
			var fold := 1.0 + depth * along * cos(angle * pleats)
			surface.set_uv(Vector2(float(side) / sides, along))
			surface.add_vertex(Vector3(cos(angle) * section.z * fold,
					section.y + sin(angle) * section.w * fold, section.x))
	for row in sections.size() - 1:
		for side in sides:
			var a := row * (sides + 1) + side
			var b := a + sides + 1
			for index in [a, b, a + 1, a + 1, b, b + 1]:
				surface.add_index(index)
	surface.generate_normals()
	# Average the two normals at the UV seam while retaining separate UVs.
	var arrays := surface.commit().surface_get_arrays(0)
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	for row in sections.size():
		var first := row * (sides + 1)
		var last := first + sides
		var common := (normals[first] + normals[last]).normalized()
		normals[first] = common
		normals[last] = common
	arrays[Mesh.ARRAY_NORMAL] = normals
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
