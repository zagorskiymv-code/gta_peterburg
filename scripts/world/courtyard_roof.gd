@tool
extends RefCounted

const Geometry = preload("res://scripts/world/district_geometry.gd")

const ROOF_SHADER := preload("res://materials/courtyard_roof.gdshader")

const PATINA := Color("#40584d")
const TERRACOTTA := Color("#6b5146")


# Rectangles use west, north, east, south world coordinates.
static func add(parent: Node3D, outside: Vector4, inside: Vector4,
		eaves: float, rise: float, palette: int) -> void:
	var outer := _corners(outside + Vector4(-0.15, -0.15, 0.15, 0.15), eaves)
	var inner := _corners(inside + Vector4(0.13, 0.13, -0.13, -0.13), eaves)
	var ridge := _corners(outside.lerp(inside, 0.5), eaves + rise)
	var mesh := ArrayMesh.new()
	for color_index in 2:
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		surface.set_smooth_group(-1)
		for side in 4:
			if ((palette >> side) & 1) != color_index:
				continue
			var next := (side + 1) % 4
			var along := (outer[next] - outer[side]).normalized()
			_quad(surface, outer[side], outer[next], ridge[next], ridge[side], along)
			_quad(surface, ridge[side], ridge[next], inner[next], inner[side], along)
		surface.generate_normals()
		surface.set_material(material(TERRACOTTA if color_index else PATINA))
		surface.commit(mesh)
	Geometry.mesh_part(parent, "CourtyardRoof", Vector3.ZERO, mesh, null)


static func material(color: Color) -> ShaderMaterial:
	var roof := ShaderMaterial.new()
	roof.shader = ROOF_SHADER
	roof.set_shader_parameter(&"roof_color", color)
	return roof


static func _corners(bounds: Vector4, height: float) -> PackedVector3Array:
	return PackedVector3Array([
		Vector3(bounds.x, height, bounds.y), Vector3(bounds.z, height, bounds.y),
		Vector3(bounds.z, height, bounds.w), Vector3(bounds.x, height, bounds.w),
	])


static func _quad(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, along: Vector3) -> void:
	for point: Vector3 in [a, b, c, a, c, d]:
		surface.set_uv(Vector2(point.dot(along), 0))
		surface.add_vertex(point)
