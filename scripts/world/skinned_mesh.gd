extends RefCounted


static func bind(mesh: Mesh, rest: Transform3D, weight_at: Callable) -> ArrayMesh:
	var arrays := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	for i in vertices.size():
		var blend: Vector3 = weight_at.call(vertices[i])
		bones.append_array(PackedInt32Array([int(blend.x), int(blend.y), 0, 0]))
		weights.append_array(PackedFloat32Array([1.0 - blend.z, blend.z, 0.0, 0.0]))
		vertices[i] = rest * vertices[i]
		normals[i] = rest.basis * normals[i]
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_BONES] = bones
	arrays[Mesh.ARRAY_WEIGHTS] = weights
	var weighted := ArrayMesh.new()
	weighted.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return weighted
