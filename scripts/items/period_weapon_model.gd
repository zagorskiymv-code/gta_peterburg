extends Node3D

const G = preload("res://scripts/world/district_geometry.gd")
const Section = preload("res://scripts/world/section_mesh.gd")
const Surfaces = preload("res://scripts/world/district_surfaces.gd")

@export_enum("Revolver", "Rifle", "Knife") var kind := 0

static var _meshes: Dictionary = {}
static var _steel: StandardMaterial3D
static var _blade: StandardMaterial3D
static var _bronze: StandardMaterial3D
static var _wood: ShaderMaterial

var action_part: Node3D
var _action_rest: Vector3
var _action_origin: Vector3
var _drum: Node3D


func _ready() -> void:
	if _steel == null:
		_steel = G.solid_material(Color("#48494b"))
		_steel.metallic = 0.64
		_steel.roughness = 0.37
		_blade = G.solid_material(Color("#8d9496"))
		_blade.metallic = 0.72
		_blade.roughness = 0.33
		_bronze = G.solid_material(Color("#8e7048"))
		_bronze.metallic = 0.58
		_bronze.roughness = 0.56
		_wood = Surfaces.make(Color("#77523a"), Surfaces.Finish.WOOD)
	match kind:
		0: _revolver()
		1: _rifle()
		2: _knife()
	if action_part:
		_action_rest = action_part.rotation
		_action_origin = action_part.position


func show_action(open: float, travel: float, rounds: int) -> void:
	if not action_part:
		return
	action_part.rotation = _action_rest + Vector3(0, 0, open * (0.77 if kind == 1 else -0.83))
	action_part.position = _action_origin + Vector3(0, 0, travel * 0.064)
	if _drum:
		_drum.rotation.z = float(rounds) * TAU / 7.0


func _revolver() -> void:
	_plate("FlaredWalnutGrip", self, _wood, 0.036, [
		Vector2(-0.027, 0.047), Vector2(-0.044, 0.003), Vector2(-0.085, -0.084),
		Vector2(-0.071, -0.104), Vector2(-0.029, -0.099), Vector2(0.021, -0.039), Vector2(0.026, 0.037)])
	_plate("BluedFrame", self, _steel, 0.022, [
		Vector2(-0.018, 0.108), Vector2(0.046, 0.119), Vector2(0.123, 0.106),
		Vector2(0.139, 0.064), Vector2(0.101, 0.047), Vector2(0.040, 0.033), Vector2(-0.040, 0.047)])
	_loft("OctagonalBarrel", self, _steel, [
		Vector4(-0.259, 0.100, 0.002, 0.002), Vector4(-0.255, 0.100, 0.0105, 0.0118),
		Vector4(-0.151, 0.100, 0.012, 0.013), Vector4(-0.115, 0.100, 0.015, 0.016),
		Vector4(-0.105, 0.100, 0.002, 0.002)], 8)
	_drum = G.group(self, "CylinderDetail", Vector3(0, 0.087, -0.075))
	_loft("ExternalCylinder", _drum, _steel, [
		Vector4(-0.041, 0, 0.001, 0.001), Vector4(-0.038, 0, 0.026, 0.026),
		Vector4(-0.030, 0, 0.029, 0.029), Vector4(0.023, 0, 0.029, 0.029),
		Vector4(0.029, 0, 0.025, 0.025), Vector4(0.031, 0, 0.001, 0.001)], 21, 7, 0.08)
	action_part = G.group(self, "LoadingGate", Vector3(0.024, 0.076, -0.044))
	_plate("GateExterior", action_part, _steel, 0.006, [
		Vector2(-0.006, -0.016), Vector2(0.008, -0.013), Vector2(0.011, 0.013), Vector2(-0.003, 0.022)])
	_tube("TriggerGuard", self, _steel, [
		Vector3(0, 0.046, -0.126), Vector3(0, 0.023, -0.140), Vector3(0, 0.005, -0.118),
		Vector3(0, 0.005, -0.081), Vector3(0, 0.018, -0.053), Vector3(0, 0.043, -0.051)], 0.0040)
	_tube("TriggerCurve", self, _steel, [Vector3(0, 0.046, -0.072), Vector3(0, 0.029, -0.090), Vector3(0, 0.019, -0.085)], 0.0035)
	_plate("HammerSilhouette", self, _steel, 0.012, [
		Vector2(-0.008, 0.105), Vector2(-0.036, 0.137), Vector2(-0.027, 0.148), Vector2(0.001, 0.131), Vector2(0.010, 0.110)])
	_plate("FrontSight", self, _steel, 0.0035, [Vector2(0.234, 0.107), Vector2(0.248, 0.125), Vector2(0.253, 0.107)])
	_marker("Muzzle", Vector3(0, 0.100, -0.260))


func _rifle() -> void:
	_loft("ShapedWalnutStock", self, _wood, [
		Vector4(-0.805, 0.050, 0.004, 0.004), Vector4(-0.795, 0.045, 0.020, 0.022),
		Vector4(-0.590, 0.047, 0.022, 0.023), Vector4(-0.370, 0.042, 0.026, 0.029),
		Vector4(-0.150, 0.029, 0.027, 0.042), Vector4(-0.045, 0.018, 0.028, 0.064),
		Vector4(0.058, 0, 0.033, 0.037), Vector4(0.145, -0.003, 0.036, 0.038),
		Vector4(0.278, -0.011, 0.040, 0.055), Vector4(0.354, -0.023, 0.039, 0.064),
		Vector4(0.367, -0.022, 0.002, 0.002)], 16)
	_loft("LongBluedBarrel", self, _steel, [
		Vector4(-1.025, 0.072, 0.001, 0.001), Vector4(-1.022, 0.072, 0.010, 0.010),
		Vector4(-0.721, 0.072, 0.009, 0.009), Vector4(-0.360, 0.072, 0.012, 0.012),
		Vector4(-0.175, 0.072, 0.016, 0.016), Vector4(-0.025, 0.072, 0.019, 0.019),
		Vector4(0.028, 0.072, 0.002, 0.002)], 12)
	for z in [-0.79, -0.60, 0.348]:
		var radius := 0.041 if z > 0 else 0.025
		var height := 0.060 if z > 0 else 0.025
		var center := -0.022 if z > 0 else 0.049
		_loft("Band%.2f" % z, self, _steel, [
			Vector4(z - 0.008, center, radius * 0.88, height * 0.89),
			Vector4(z - 0.006, center, radius, height),
			Vector4(z + 0.006, center, radius, height),
			Vector4(z + 0.008, center, radius * 0.88, height * 0.89)], 12)
	action_part = G.group(self, "ReceiverDetail", Vector3(0, 0.075, -0.042))
	_tube("ExteriorBoltHandle", action_part, _steel, [
		Vector3.ZERO, Vector3(0.019, 0.003, 0.003), Vector3(0.037, -0.010, 0.015),
		Vector3(0.049, -0.014, 0.024)], 0.006)
	_plate("RearSight", self, _steel, 0.016, [Vector2(0.27, 0.076), Vector2(0.279, 0.100), Vector2(0.35, 0.096), Vector2(0.38, 0.076)])
	_plate("FrontSight", self, _steel, 0.004, [Vector2(0.985, 0.077), Vector2(0.991, 0.103), Vector2(1.007, 0.096), Vector2(1.012, 0.077)])
	_tube("TriggerGuard", self, _steel, [Vector3(0, -0.015, -0.159), Vector3(0, -0.052, -0.139),
		Vector3(0, -0.064, -0.095), Vector3(0, -0.063, -0.045), Vector3(0, -0.035, -0.018)], 0.0048)
	_marker("Muzzle", Vector3(0, 0.072, -1.030))


func _knife() -> void:
	_loft("WalnutKnifeGrip", self, _wood, [
		Vector4(-0.065, 0, 0.002, 0.002), Vector4(-0.059, 0, 0.012, 0.018),
		Vector4(-0.043, 0, 0.014, 0.019), Vector4(-0.015, 0, 0.013, 0.016),
		Vector4(0.026, -0.002, 0.015, 0.017), Vector4(0.058, -0.005, 0.015, 0.018),
		Vector4(0.064, -0.005, 0.001, 0.001)], 14)
	_plate("ForgedBlade", self, _blade, 0.0032, [
		Vector2(0.059, -0.020), Vector2(0.141, -0.022), Vector2(0.213, -0.010),
		Vector2(0.258, 0.009), Vector2(0.189, 0.017), Vector2(0.065, 0.015)])
	_plate("BronzeGuard", self, _bronze, 0.050, [
		Vector2(0.054, -0.027), Vector2(0.059, -0.031), Vector2(0.065, -0.030),
		Vector2(0.066, 0.027), Vector2(0.059, 0.031), Vector2(0.055, 0.024)])
	_marker("BladeHeel", Vector3(0, 0, -0.063))
	_marker("BladeTip", Vector3(0, 0.009, -0.258))


func _marker(title: String, at: Vector3) -> void:
	var marker := Marker3D.new()
	marker.name = title
	marker.position = at
	add_child(marker)


func _loft(title: String, parent: Node3D, material: Material, sections: Array[Vector4],
		sides := 16, flutes := 0, depth := 0.0) -> void:
	var key := "%d:%s" % [kind, title]
	if not _meshes.has(key):
		_meshes[key] = Section.build(sections, sides, flutes, depth)
	G.mesh_part(parent, title, Vector3.ZERO, _meshes[key], material)


func _plate(title: String, parent: Node3D, material: Material, thickness: float, outline: PackedVector2Array) -> void:
	var key := "%d:%s" % [kind, title]
	if not _meshes.has(key):
		if Geometry2D.is_polygon_clockwise(outline):
			outline = outline.duplicate()
			outline.reverse()
		var center := Vector2.ZERO
		for p in outline:
			center += p
		center /= outline.size()
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		var face := Geometry2D.triangulate_polygon(outline)
		for side in [-1, 1]:
			for i in range(0, face.size(), 3):
				for k in [0, 2, 1] if side > 0 else [0, 1, 2]:
					var p := outline[face[i + k]].lerp(center, 0.12)
					_vertex(surface, Vector3(side * thickness * 0.5, p.y, -p.x), p * 3.0)
		for row in 3:
			for j in outline.size():
				var k := (j + 1) % outline.size()
				for point in [Vector2i(row, j), Vector2i(row + 1, j), Vector2i(row + 1, k),
						Vector2i(row, j), Vector2i(row + 1, k), Vector2i(row, k)]:
					var p := outline[point.y].lerp(center, 0.12 if point.x == 0 or point.x == 3 else 0.0)
					var x: float = [-0.50, -0.34, 0.34, 0.50][point.x] * thickness
					_vertex(surface, Vector3(x, p.y, -p.x), Vector2(p.x * 3.0, x * 4.0))
		surface.generate_normals()
		_meshes[key] = surface.commit()
	G.mesh_part(parent, title, Vector3.ZERO, _meshes[key], material)


func _tube(title: String, parent: Node3D, material: Material, points: Array[Vector3], radius: float) -> void:
	var key := "%d:%s" % [kind, title]
	if not _meshes.has(key):
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		var rings: Array[PackedVector3Array] = []
		for i in points.size():
			var forward := (points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]).normalized()
			var across := forward.cross(Vector3.UP).normalized() if absf(forward.y) < 0.92 else Vector3.RIGHT
			var up := forward.cross(across).normalized()
			var ring := PackedVector3Array()
			for j in 8:
				var angle := TAU * float(j) / 8.0
				ring.append(points[i] + radius * (across * cos(angle) + up * sin(angle)))
			rings.append(ring)
		for i in rings.size() - 1:
			for j in 8:
				var a := rings[i][j]
				var b := rings[i][(j + 1) % 8]
				var c := rings[i + 1][j]
				var d := rings[i + 1][(j + 1) % 8]
				for p in [a, b, d, a, d, c]:
					_vertex(surface, p, Vector2(p.y, p.z))
		surface.generate_normals()
		_meshes[key] = surface.commit()
	G.mesh_part(parent, title, Vector3.ZERO, _meshes[key], material)


func _vertex(surface: SurfaceTool, position: Vector3, uv: Vector2) -> void:
	surface.set_uv(uv)
	surface.add_vertex(position)
