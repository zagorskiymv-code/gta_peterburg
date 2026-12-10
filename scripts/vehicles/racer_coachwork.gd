@tool
extends RefCounted

const G = preload("res://scripts/world/district_geometry.gd")
const Section = preload("res://scripts/world/section_mesh.gd")
const Finish = preload("res://materials/vehicles/racer_finish.gdshader")

static var _tyres: Dictionary[float, ArrayMesh] = {}
static var _rubber: ShaderMaterial


static func material(tint: Color, finish: int, roughness: float, metallic := 0.0) -> ShaderMaterial:
	var surface := ShaderMaterial.new()
	surface.shader = Finish
	surface.set_shader_parameter(&"tint", tint)
	surface.set_shader_parameter(&"finish", finish)
	surface.set_shader_parameter(&"matte", roughness)
	surface.set_shader_parameter(&"metalness", metallic)
	return surface


static func build(model: Node3D, paint: ShaderMaterial, ash: ShaderMaterial) -> void:
	var brass := material(Color("#b99358"), 1, 0.32, 0.68)
	var steel := material(Color("#514d49"), 1, 0.44, 0.76)
	var copper := material(Color("#946344"), 1, 0.47, 0.71)
	var leather := material(Color("#513026"), 3, 0.58)
	var grille := material(Color("#706052"), 5, 0.50, 0.53)
	G.beveled_panel(model, "PressedChassisApron", Vector3(0, 0.56, 0.14), Vector3(1.06, 0.15, 2.55), 0.044, steel)
	_shell(model, "PressedEngineBonnet", Vector3(0, 0.88, 0), [
		Vector4(-1.452, 0.0, 0.271, 0.201), Vector4(-1.422, 0.0, 0.313, 0.211),
		Vector4(-1.36, 0.0, 0.335, 0.223), Vector4(-0.94, 0.0, 0.368, 0.252),
		Vector4(-0.47, 0.018, 0.397, 0.265), Vector4(-0.27, 0.024, 0.418, 0.276),
		Vector4(-0.20, 0.024, 0.385, 0.250), Vector4(-0.18, 0.024, 0.020, 0.014)
	], paint)
	_shell(model, "TaperedRearTail", Vector3(0, 0.78, 0.96), [
		Vector4(-0.28, 0.02, 0.42, 0.236), Vector4(-0.17, 0.02, 0.487, 0.232),
		Vector4(0.09, 0.023, 0.48, 0.221), Vector4(0.31, 0.023, 0.40, 0.191),
		Vector4(0.48, 0.027, 0.28, 0.134), Vector4(0.56, 0.027, 0.15, 0.074),
		Vector4(0.59, 0.027, 0.025, 0.020)
	], paint)
	G.beveled_panel(model, "CastBrassRadiator", Vector3(0, 0.88, -1.488), Vector3(0.653, 0.484, 0.106), 0.094, brass)
	G.beveled_panel(model, "CellularRadiatorCore", Vector3(0, 0.88, -1.543), Vector3(0.553, 0.389, 0.026), 0.067, grille)
	_cylinder(model, "KnurledRadiatorCap", Vector3(0, 1.14, -1.46), 0.040, 0.048, brass)
	G.beveled_panel(model, "WalnutInstrumentBoard", Vector3(0, 0.978, -0.181), Vector3(0.727, 0.225, 0.049), 0.038, ash)
	G.beveled_panel(model, "CockpitFloor", Vector3(0, 0.670, 0.24), Vector3(0.866, 0.05, 0.92), 0.018, ash)
	G.beveled_panel(model, "FuelTankServiceHatch", Vector3(0, 1.012, 1.01), Vector3(0.31, 0.022, 0.24), 0.010, steel)
	_cylinder(model, "BrassFuelFiller", Vector3(0.113, 1.047, 1.04), 0.041, 0.067, brass)
	for side: float in [-1, 1]:
		G.beveled_panel(model, "CockpitSill", Vector3(side * 0.482, 0.763, 0.260),
				Vector3(0.141, 0.237, 1.04), 0.045, paint)
		G.beveled_panel(model, "RivetedRunningBoard", Vector3(side * 0.605, 0.49, 0.19),
				Vector3(0.23, 0.064, 0.74), 0.020, ash)
		G.beveled_panel(model, "FoldedSideTrim", Vector3(side * 0.54, 0.817, 0.20),
				Vector3(0.026, 0.037, 0.89), 0.011, brass)
		var center := Vector3(side * 0.245, 0.887, 0.475)
		G.beveled_panel(model, "PaddedSeat", center, Vector3(0.427, 0.147, 0.46), 0.061, leather)
		var back := G.group(model, "StitchedSeatBack", center + Vector3(0, 0.195, 0.199))
		back.rotation.x = 0.18
		G.beveled_panel(back, "LeatherBackrest", Vector3.ZERO, Vector3(0.44, 0.414, 0.14), 0.064, leather)
		var pleats: Array[Transform3D] = []
		var vents: Array[Transform3D] = []
		var fasteners: Array[Transform3D] = []
		for i in 7:
			pleats.append(G.box_transform(Vector3((i - 3.0) * 0.041, 0.004, -0.074),
					Vector3(0.004, 0.277, 0.006)))
		for i in 10:
			var z := -1.31 + i * 0.102
			var x := lerpf(0.335, 0.401, float(i) / 9.0)
			vents.append(G.box_transform(Vector3(side * x, 0.918, z),
					Vector3(0.011, 0.10, 0.036)).rotated_local(Vector3.RIGHT, -0.24))
			fasteners.append(G.box_transform(Vector3(side * 0.548, 0.817, -0.24 + i * 0.096),
					Vector3(0.009, 0.011, 0.011)))
		G.batch(back, "SeatStitching", BoxMesh.new(), material(Color("#a67753"), 3, 0.83), pleats)
		G.batch(model, "BonnetCoolingLouvres", BoxMesh.new(), steel, vents)
		G.batch(model, "CoachworkRivets", BoxMesh.new(), brass, fasteners)
		G.beveled_panel(model, "BonnetLatch", Vector3(side * 0.402, 0.836, -0.391), Vector3(0.028, 0.063, 0.047), 0.011, brass)
		var dial := _cylinder(model, "BrassInstrumentBezel", Vector3(side * 0.132, 1.014, -0.146),
				0.043, 0.018, brass)
		dial.rotation.x = PI * 0.5
		dial = _cylinder(model, "IvoryInstrumentFace", Vector3(side * 0.132, 1.014, -0.132),
				0.032, 0.012, G.solid_material(Color("#d8c49e")))
		dial.rotation.x = PI * 0.5
		var number := Label3D.new()
		number.name = "PaintedRacingNumber"
		number.text = "7"
		number.font_size = 82
		number.pixel_size = 0.0021
		number.outline_size = 0
		number.modulate = Color("#eadbb0")
		number.position = Vector3(side * 0.556, 0.738, 0.282)
		number.rotation.y = side * PI * 0.5
		model.add_child(number)
	_shell(model, "ExposedSideExhaust", Vector3(0.55, 0.562, 0), [
		Vector4(-0.95, 0.041, 0.024, 0.025), Vector4(-0.83, 0.017, 0.033, 0.031),
		Vector4(-0.69, 0.0, 0.041, 0.037), Vector4(0.36, 0.0, 0.043, 0.041),
		Vector4(0.64, -0.016, 0.058, 0.049), Vector4(1.15, -0.016, 0.055, 0.047),
		Vector4(1.30, -0.016, 0.042, 0.035), Vector4(1.31, -0.016, 0.033, 0.027)
	], copper)


static func attach_tyre(wheel: Node3D, radius: float, front: bool) -> void:
	if not _tyres.has(radius):
		_tyres[radius] = _tyre_mesh(radius, 0.061 if front else 0.077)
	if _rubber == null:
		_rubber = material(Color("#35312d"), 4, 0.88)
	G.mesh_part(wheel, "PneumaticRacingTyre", Vector3.ZERO, _tyres[radius], _rubber)


static func _tyre_mesh(radius: float, half_width: float) -> ArrayMesh:
	# Revolved tyre carcass with recessed chevrons cut into the crown.
	const STEPS := 180
	const PROFILE := [
		Vector2(-0.53, -0.084), Vector2(-0.86, -0.077), Vector2(-1, -0.046),
		Vector2(-0.94, -0.018), Vector2(-0.78, -0.005), Vector2(-0.57, -0.001),
		Vector2(-0.37, 0), Vector2(-0.18, 0), Vector2(0, 0), Vector2(0.18, 0),
		Vector2(0.37, 0), Vector2(0.57, -0.001), Vector2(0.78, -0.005),
		Vector2(0.94, -0.018), Vector2(1, -0.046), Vector2(0.86, -0.077),
		Vector2(0.53, -0.084), Vector2(-0.53, -0.084)
	]
	var positions := PackedVector3Array()
	var uv := PackedVector2Array()
	var indices := PackedInt32Array()
	const STRIDE := STEPS + 1
	for row: Vector2 in PROFILE:
		var tread := 1.0 - smoothstep(0.57, 0.91, absf(row.x))
		for i in range(STEPS + 1):
			var phase := float(i) / STEPS
			var angle := TAU * phase
			var chevron := absf(fposmod(phase * 45.0 - absf(row.x) * 1.10, 1.0) - 0.5)
			var groove := (1.0 - smoothstep(0.075, 0.23, chevron)) * tread * 0.007
			var distance := radius + row.y - groove
			uv.append(Vector2(phase, 0.5 + row.x * 0.5))
			positions.append(Vector3(row.x * half_width, cos(angle) * distance, sin(angle) * distance))
	for row in range(PROFILE.size() - 1):
		for step in STEPS:
			var a := row * STRIDE + step
			var b := a + 1
			indices.append_array(PackedInt32Array([a, a + STRIDE, b + STRIDE, a, b + STRIDE, b]))
	var normals := PackedVector3Array()
	normals.resize(positions.size())
	for i in range(0, indices.size(), 3):
		var a := indices[i]
		var b := indices[i + 1]
		var c := indices[i + 2]
		var normal := (positions[c] - positions[a]).cross(positions[b] - positions[a])
		normals[a] += normal
		normals[b] += normal
		normals[c] += normal
	for row in PROFILE.size():
		var first := row * STRIDE
		var last := first + STEPS
		var common := normals[first] + normals[last]
		normals[first] = common
		normals[last] = common
	for i in normals.size():
		normals[i] = normals[i].normalized()
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = positions
	arrays[Mesh.ARRAY_INDEX] = indices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uv
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func _shell(parent: Node3D, title: String, center: Vector3, profiles: Array[Vector4],
		surface: Material) -> void:
	G.mesh_part(parent, title, center, Section.build(profiles, 40), surface)


static func _cylinder(parent: Node3D, title: String, center: Vector3, radius: float,
		length: float, surface: Material) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = length
	mesh.radial_segments = 24
	return G.mesh_part(parent, title, center, mesh, surface)
