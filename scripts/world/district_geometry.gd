@tool
extends RefCounted

const SHARED_BOX_LIMIT := 1024
static var _box_meshes: Dictionary[Vector3, BoxMesh] = {}
static var _box_shapes: Dictionary[Vector3, BoxShape3D] = {}

static func solid_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.88
	return material


static func group(parent: Node3D, label: String, center := Vector3.ZERO) -> Node3D:
	var child := Node3D.new()
	child.name = label
	child.position = center
	parent.add_child(child, true)
	return child


static func box(parent: Node3D, label: String, center: Vector3, size: Vector3,
		material: Material, solid := false) -> MeshInstance3D:
	var mesh := _box_meshes.get(size) as BoxMesh
	if mesh == null:
		mesh = BoxMesh.new()
		mesh.size = size
		if _box_meshes.size() < SHARED_BOX_LIMIT:
			_box_meshes[size] = mesh
	var part := mesh_part(parent, label, center, mesh, material)
	if solid:
		collider(parent, label + "Collision", center, size)
	return part


static func mesh_part(parent: Node3D, label: String, center: Vector3,
		mesh: Mesh, material: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = label
	part.position = center
	part.mesh = mesh
	part.material_override = material
	parent.add_child(part, true)
	return part


static func graded_surface(parent: Node3D, label: String, bounds: Rect2,
		segments: Vector2i, elevation: Callable, material: Material,
		fascia: Material = null, fascia_base := 0.0) -> MeshInstance3D:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stride := segments.x + 1
	for z in range(segments.y + 1):
		for x in range(stride):
			var point := bounds.position + bounds.size * Vector2(
					float(x) / segments.x, float(z) / segments.y)
			surface.add_vertex(Vector3(point.x, elevation.call(point), point.y))
	for z in range(segments.y):
		for x in range(segments.x):
			var corner := z * stride + x
			for index: int in [corner, corner + 1, corner + stride + 1,
					corner, corner + stride + 1, corner + stride]:
				surface.add_index(index)
	surface.generate_normals()
	var mesh := surface.commit()
	var road := mesh_part(parent, label, Vector3.ZERO, mesh, material)
	var body := StaticBody3D.new()
	body.name = label + "Collision"
	body.collision_mask = 0
	var collision := CollisionShape3D.new()
	collision.shape = mesh.create_trimesh_shape()
	body.add_child(collision)
	parent.add_child(body, true)
	if fascia == null:
		return road
	var sides := SurfaceTool.new()
	sides.begin(Mesh.PRIMITIVE_TRIANGLES)
	for z: float in [bounds.position.y, bounds.end.y]:
		for x in range(segments.x):
			var left := bounds.position.x + bounds.size.x * x / segments.x
			var right := bounds.position.x + bounds.size.x * (x + 1) / segments.x
			var a := Vector3(left, elevation.call(Vector2(left, z)), z)
			var b := Vector3(right, elevation.call(Vector2(right, z)), z)
			var c := Vector3(right, fascia_base, z)
			var d := Vector3(left, fascia_base, z)
			var face := PackedVector3Array([a, b, c, a, c, d])
			if z == bounds.position.y:
				face.reverse()
			for point in face:
				sides.add_vertex(point)
	sides.generate_normals()
	mesh_part(parent, label + "Fascia", Vector3.ZERO, sides.commit(), fascia)
	return road


static func collider(parent: Node3D, label: String, center: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = label
	body.position = center
	body.collision_mask = 0
	var shape := _box_shapes.get(size) as BoxShape3D
	if shape == null:
		shape = BoxShape3D.new()
		shape.size = size
		if _box_shapes.size() < SHARED_BOX_LIMIT:
			_box_shapes[size] = shape
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	parent.add_child(body, true)
	return body


static func batch(parent: Node3D, label: String, mesh: Mesh, material: Material,
		transforms: Array[Transform3D]) -> void:
	if transforms.is_empty():
		return
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = mesh
	multi.instance_count = transforms.size()
	for index in transforms.size():
		multi.set_instance_transform(index, transforms[index])
	var instances := MultiMeshInstance3D.new()
	instances.name = label
	instances.multimesh = multi
	instances.material_override = material
	parent.add_child(instances, true)


static func box_transform(center: Vector3, size: Vector3) -> Transform3D:
	return Transform3D(Basis.from_scale(size), center)


static func beveled_panel(parent: Node3D, title: String, center: Vector3, size: Vector3,
		bevel: float, material: Material) -> MeshInstance3D:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_smooth_group(-1)
	var rings: Array[PackedVector3Array] = []
	for index in 4:
		var edge := index == 0 or index == 3
		var half_x := size.x * 0.5 - (bevel * 0.65 if edge else 0.0)
		var half_z := size.z * 0.5 - (bevel * 0.65 if edge else 0.0)
		var y := [-size.y * 0.5, -size.y * 0.5 + bevel, size.y * 0.5 - bevel, size.y * 0.5][index] as float
		rings.append(PackedVector3Array([
			Vector3(-half_x + bevel, y, -half_z), Vector3(half_x - bevel, y, -half_z),
			Vector3(half_x, y, -half_z + bevel), Vector3(half_x, y, half_z - bevel),
			Vector3(half_x - bevel, y, half_z), Vector3(-half_x + bevel, y, half_z),
			Vector3(-half_x, y, half_z - bevel), Vector3(-half_x, y, -half_z + bevel),
		]))
	for level in 3:
		var lower := rings[level]
		var upper := rings[level + 1]
		for index in 8:
			var next := (index + 1) % 8
			for point in [lower[index], lower[next], upper[next], lower[index], upper[next], upper[index]]:
				surface.add_vertex(point)
	for index in range(1, 7):
		for point in [rings[3][0], rings[3][index], rings[3][index + 1],
				rings[0][0], rings[0][index + 1], rings[0][index]]:
			surface.add_vertex(point)
	surface.generate_normals()
	return mesh_part(parent, title, center, surface.commit(), material)
