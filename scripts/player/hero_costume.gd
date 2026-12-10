extends RefCounted

const Profiles = preload("res://scripts/player/character_head.gd")
const Materials = preload("res://scripts/player/character_materials.gd")
const Section = preload("res://scripts/world/section_mesh.gd")
const G = preload("res://scripts/world/district_geometry.gd")

const FACE := preload("res://resources/characters/hero/face.res")
const NECK := preload("res://resources/characters/hero/neck.res")
const HAIR := preload("res://resources/characters/hero/hair.res")
const EYES := preload("res://resources/characters/hero/eyes.res")
const BROWS := preload("res://resources/characters/hero/eyebrows.res")
const TROUSERS := preload("res://resources/characters/hero/trousers.res")
const ARMS := [
	preload("res://resources/characters/hero/left_arm.res"),
	preload("res://resources/characters/hero/right_arm.res"),
]
const SKIN_MAP := preload("res://resources/characters/hero/skin_albedo.png")
const HAIR_MAP := preload("res://resources/characters/hero/hair_albedo.png")
const EYE_MAP := preload("res://resources/characters/hero/eyes_albedo.png")
const BROW_MAP := preload("res://resources/characters/hero/eyebrows_albedo.png")
const WEAVE_MAP := preload("res://resources/characters/hero/shirt_weave_albedo.png")
const WEAVE_NORMAL := preload("res://resources/characters/hero/shirt_weave_normal.png")
const WEAVE_CHANNELS := preload("res://resources/characters/hero/shirt_weave_ao_roughness.png")
const LEATHER_MAP := preload("res://resources/characters/hero/boot_leather_albedo.png")

# Height from the hips, half width, depth in front, depth behind.
const SHIRT_ROWS := [
	Vector4(0.09, 0.139, 0.094, 0.100), Vector4(0.12, 0.152, 0.103, 0.106),
	Vector4(0.15, 0.161, 0.112, 0.111), Vector4(0.185, 0.164, 0.113, 0.110),
	Vector4(0.22, 0.172, 0.113, 0.114), Vector4(0.27, 0.183, 0.119, 0.121),
	Vector4(0.32, 0.198, 0.133, 0.128), Vector4(0.37, 0.220, 0.145, 0.129),
	Vector4(0.408, 0.229, 0.146, 0.127), Vector4(0.443, 0.224, 0.134, 0.115),
	Vector4(0.47, 0.211, 0.109, 0.095), Vector4(0.489, 0.183, 0.089, 0.081),
	Vector4(0.507, 0.119, 0.078, 0.067), Vector4(0.529, 0.062, 0.064, 0.054),
]

static var _skin: StandardMaterial3D
static var _shirt: ShaderMaterial
static var _leather_materials: Dictionary[Color, ShaderMaterial] = {}
static var _body: Array[Dictionary] = []
static var _sleeves: Array[ArrayMesh] = [null, null]
static var _boots: Array = [[], []]
static var _belt_mesh: ArrayMesh
static var _carrier_meshes: Dictionary[bool, ArrayMesh] = {}


static func fit(visual: Node3D, hat: bool) -> MeshInstance3D:
	for part: MeshInstance3D in visual.find_children("*", "MeshInstance3D", true, false):
		part.hide()
	visual.head.position.y -= 0.034
	for path: NodePath in [^"BowlerBrim", ^"BowlerCrown", ^"BowlerBand"]:
		var part := visual.head.get_node(path) as MeshInstance3D
		part.visible = hat
		part.position.y += 0.053
	var eyes := _textured(EYE_MAP, 0.43, 0.24, true)
	var hair := _textured(HAIR_MAP, 0.83, 0.20, true)
	var brows := _textured(BROW_MAP, 0.9, 0.10, true)
	_attach(visual.head, "IrisAndSclera", EYES, eyes)
	_attach(visual.head, "CombedHair", HAIR, hair)
	_attach(visual.head, "Eyebrows", BROWS, brows).position.z = -0.0008
	return _attach(visual.head, "AnatomicalFace", FACE, skin_material())


static func skin_material() -> StandardMaterial3D:
	if _skin == null:
		_skin = _textured(SKIN_MAP, 0.78, 0.21)
	return _skin


static func shirt_material() -> Material:
	if _shirt == null:
		_shirt = _cotton(Color("#ebe5d7"))
	return _shirt


static func trouser_material() -> Material:
	return Materials.get_material(Color("#393633"), Materials.Finish.WOOL)


static func forearm(index: int) -> ArrayMesh:
	return ARMS[index]


static func fit_weapon_belt(belt: Node3D) -> void:
	var leather := _leather(Color("#463329"))
	if _belt_mesh == null:
		var rows: Array[PackedVector3Array] = []
		# The final rows turn the leather back onto itself.
		for profile: Vector3 in [Vector3(0.081, 0.174, 0.116), Vector3(0.085, 0.180, 0.121),
				Vector3(0.112, 0.178, 0.119), Vector3(0.117, 0.173, 0.114),
				Vector3(0.113, 0.167, 0.108), Vector3(0.085, 0.168, 0.111),
				Vector3(0.081, 0.174, 0.116)]:
			var ring := PackedVector3Array()
			for index in 48:
				var angle := TAU * float(index) / 48.0
				ring.append(Vector3(cos(angle) * profile.y, profile.x, sin(angle) * profile.z))
			rows.append(ring)
		_belt_mesh = _ring_mesh(rows)
	_attach(belt, "LeatherBelt", _belt_mesh, leather)
	var brass := Materials.get_material(Color("#927651"), Materials.Finish.METAL)
	var buckle := G.group(belt, "BrassBuckle", Vector3(0.008, 0.099, -0.123))
	for side: float in [-1.0, 1.0]:
		G.box(buckle, "Frame", Vector3(side * 0.020, 0, 0), Vector3(0.0045, 0.032, 0.006), brass)
		G.box(buckle, "Frame", Vector3(0, side * 0.014, 0), Vector3(0.039, 0.0045, 0.006), brass)
	G.box(buckle, "Tongue", Vector3(-0.003, 0, -0.002), Vector3(0.030, 0.003, 0.004), brass)


static func fit_weapon_carrier(belt: Node3D, knife: bool) -> Node3D:
	var side := -1.0 if knife else 1.0
	var carrier := G.group(belt, "KnifeSheath" if knife else "RevolverHolster",
			Vector3(side * 0.195, 0.084, 0.043 if knife else 0.018))
	var leather := _leather(Color("#38281f"))
	G.box(carrier, "BeltLoop", Vector3(-side * 0.022, 0.011, -0.007 if knife else -0.047),
			Vector3(0.033, 0.062, 0.044), leather)
	var socket := G.group(carrier, "WeaponSocket")
	socket.rotation.x = -1.43
	socket.rotation.z = side * 0.07
	_attach(carrier, "LeatherCase", _weapon_carrier_mesh(knife), leather).transform = socket.transform
	return socket


static func _weapon_carrier_mesh(knife: bool) -> ArrayMesh:
	if not _carrier_meshes.has(knife):
		var sections: Array[Vector4]
		if knife:
			sections = [
				Vector4(-0.277, 0.007, 0.001, 0.001), Vector4(-0.271, 0.004, 0.010, 0.012),
				Vector4(-0.246, 0.003, 0.013, 0.018), Vector4(-0.168, -0.001, 0.015, 0.026),
				Vector4(-0.095, -0.002, 0.017, 0.027), Vector4(-0.077, -0.002, 0.019, 0.030),
				Vector4(-0.069, -0.002, 0.018, 0.029), Vector4(-0.069, -0.002, 0.014, 0.024),
				Vector4(-0.088, -0.002, 0.013, 0.023),
			]
		else:
			sections = [
				Vector4(-0.282, 0.100, 0.001, 0.001), Vector4(-0.274, 0.100, 0.021, 0.024),
				Vector4(-0.213, 0.090, 0.024, 0.033), Vector4(-0.151, 0.072, 0.026, 0.049),
				Vector4(-0.109, 0.066, 0.035, 0.066), Vector4(-0.056, 0.070, 0.036, 0.070),
				Vector4(-0.036, 0.072, 0.039, 0.073), Vector4(-0.029, 0.072, 0.038, 0.072),
				Vector4(-0.029, 0.072, 0.033, 0.065), Vector4(-0.053, 0.070, 0.032, 0.063),
			]
		_carrier_meshes[knife] = Section.build(sections)
	return _carrier_meshes[knife]


static func body_panels() -> Array[Dictionary]:
	if not _body.is_empty():
		return _body
	var rows: Array[PackedVector3Array] = []
	for profile: Vector4 in SHIRT_ROWS:
		var row := PackedVector3Array()
		for column in 64:
			row.append(_shirt_point(profile, TAU * float(column) / 64.0))
		rows.append(row)
	# The folded facing leads into the chest so head turns cannot expose the
	# inside of the torso through the open collar.
	var neckline := rows[-1]
	var inner_center := Vector3(0, 0.454, -0.010)
	for inset: float in [0.09, 0.42, 0.82, 0.98]:
		var facing := PackedVector3Array()
		for point in neckline:
			facing.append(point.lerp(inner_center, inset))
		rows.append(facing)
	_body.append(_panel(_ring_mesh(rows, true), shirt_material()))
	# Placket, opened collar leaves and bone buttons are cut separately from the shirt shell.
	var placket := PackedVector3Array()
	for row: Vector4 in SHIRT_ROWS:
		if row.x < 0.44:
			placket.append(Vector3(0, row.x, -row.z - 0.003))
	_body.append(_panel(_ribbon(placket, Vector3.RIGHT, 0.015), shirt_material()))
	var collar := _collar()
	_body.append(_panel(collar, _cotton(Color("#f4ede0"))))
	var tape := _leather(Color("#322c29"))
	for side: float in [-1.0, 1.0]:
		_body.append(_panel(_ribbon(_strap(side), Vector3.RIGHT, 0.021), tape))
	var studs := SurfaceTool.new()
	studs.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row: Vector4 in SHIRT_ROWS:
		if row.x >= 0.148 and row.x <= 0.373:
			_disk(studs, Vector3(0.002, row.x, -row.z - 0.006), 0.0048)
	_body.append(_panel(studs.commit(), Materials.get_material(Color("#ab9b81"), Materials.Finish.COTTON)))
	var adjusters := SurfaceTool.new()
	adjusters.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side: float in [-1.0, 1.0]:
		var profile: Vector4 = SHIRT_ROWS[5]
		var x := lerpf(0.111, 0.145, smoothstep(0.11, 0.46, profile.x)) * side
		var place := _shirt_point(profile, asin(x / profile.y)) + Vector3(0, 0, -0.012)
		for height: float in [-0.008, 0.0, 0.008]:
			_quad(adjusters, place + Vector3(-0.013, height - 0.0015, 0),
					place + Vector3(0.013, height - 0.0015, 0),
					place + Vector3(0.013, height + 0.0015, 0),
					place + Vector3(-0.013, height + 0.0015, 0))
		for width: float in [-0.012, 0.012]:
			_quad(adjusters, place + Vector3(width - 0.001, -0.008, 0),
					place + Vector3(width + 0.001, -0.008, 0),
					place + Vector3(width + 0.001, 0.008, 0),
					place + Vector3(width - 0.001, 0.008, 0))
	_body.append(_panel(adjusters.commit(), Materials.get_material(Color("#8c744f"), Materials.Finish.METAL)))
	return _body


static func rolled_sleeve(index: int) -> ArrayMesh:
	if _sleeves[index] != null:
		return _sleeves[index]
	var side := -1.0 if index == 0 else 1.0
	var rows: Array[PackedVector3Array] = []
	var levels := [
		Vector4(-0.276, 0.057, 0.057, 0.0), Vector4(-0.270, 0.063, 0.063, 0.0),
		Vector4(-0.257, 0.065, 0.066, 0.0), Vector4(-0.247, 0.062, 0.061, 0.0),
		Vector4(-0.240, 0.063, 0.065, 0.0), Vector4(-0.229, 0.066, 0.069, 0.0),
		Vector4(-0.219, 0.064, 0.067, 0.0), Vector4(-0.196, 0.067, 0.070, 0.0),
		Vector4(-0.151, 0.072, 0.077, 0.005), Vector4(-0.110, 0.079, 0.082, 0.004),
		Vector4(-0.061, 0.083, 0.086, 0.002), Vector4(-0.017, 0.076, 0.081, 0.0),
		Vector4(0.017, 0.060, 0.071, 0.0), Vector4(0.039, 0.042, 0.061, 0.0),
		Vector4(0.055, 0.026, 0.041, 0.0),
	]
	var weights := PackedFloat32Array()
	for section: Vector4 in levels:
		var row := PackedVector3Array()
		for column in 32:
			var angle := TAU * float(column) / 32.0
			var fold := sin(section.x * 91.0 + angle * 3.0) * sin(angle * 2.0 + side) * 0.0025
			row.append(Vector3(cos(angle) * (section.y + fold) - side * maxf(section.x, 0.0) * 0.63,
					section.x + sin(angle * 2.0) * 0.0032,
					sin(angle) * (section.z + fold) + section.w))
			var bend := 1.0 - smoothstep(-0.279, -0.205, section.x)
			weights.append_array(PackedFloat32Array([1.0 - bend, bend, 0.0, 0.0]))
		rows.append(row)
	_sleeves[index] = _ring_mesh(rows, false, weights)
	return _sleeves[index]


static func boot_panels(index: int) -> Array:
	if not _boots[index].is_empty():
		return _boots[index]
	var side := -1.0 if index == 0 else 1.0
	var upper := _boot_shape(side, [
		Vector4(-0.089, 0.061, 0.118, -0.046), Vector4(-0.079, 0.062, 0.117, -0.046),
		Vector4(-0.065, 0.059, 0.113, -0.046), Vector4(-0.050, 0.055, 0.099, -0.041),
		Vector4(-0.033, 0.051, 0.075, -0.023), Vector4(-0.011, 0.049, 0.060, -0.009),
		Vector4(0.016, 0.053, 0.058, 0.0), Vector4(0.046, 0.055, 0.058, 0.0),
		Vector4(0.076, 0.054, 0.055, 0.002),
	])
	var welt := _boot_shape(side, [
		Vector4(-0.104, 0.060, 0.115, -0.046), Vector4(-0.098, 0.063, 0.119, -0.046),
		Vector4(-0.088, 0.064, 0.120, -0.046), Vector4(-0.084, 0.061, 0.117, -0.046),
	])
	var laces := SurfaceTool.new()
	laces.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in 5:
		var z := -0.089 + minf(row * 0.010, 0.031)
		var y := -0.022 + row * 0.015
		var a := Vector3(-0.014, y, z - 0.005)
		var b := Vector3(0.014, y + 0.004, z + 0.002)
		var width := Vector3(0, 0.0018, -0.0017)
		_quad(laces, b + width, a + width, a - width, b - width)
	_boots[index] = [
		_panel(upper, _leather(Color("#332820"))),
		_panel(welt, Materials.get_material(Color("#201b18"), Materials.Finish.LEATHER)),
		_panel(laces.commit(), Materials.get_material(Color("#55473a"), Materials.Finish.COTTON)),
	]
	return _boots[index]


static func _shirt_point(profile: Vector4, angle: float) -> Vector3:
	var across := sin(angle)
	var forward := cos(angle)
	var fold := sin(profile.x * 112.0 + angle * 5.0) * sin(angle * 3.0 + 1.0)
	var gather := 0.008 * exp(-pow((profile.x - 0.158) / 0.076, 2.0))
	var crease := fold * (0.002 + gather)
	var opening := 0.038 * pow(maxf(forward, 0.0), 16.0) * smoothstep(0.435, 0.523, profile.x)
	var depth := profile.z if forward > 0 else profile.w
	return Vector3(across * (profile.y + crease * 0.65), profile.x - opening,
			-forward * (depth + crease))


static func _strap(side: float) -> PackedVector3Array:
	var strap := PackedVector3Array()
	for row: Vector4 in SHIRT_ROWS:
		if row.x < 0.49:
			var x := lerpf(0.111, 0.145, smoothstep(0.11, 0.46, row.x))
			var angle := asin(clampf(x / row.y, 0.0, 0.98)) * side
			strap.append(_shirt_point(row, angle) + Vector3(0.0, 0.0, -0.009))
	strap.append_array(PackedVector3Array([
		Vector3(side * 0.145, 0.495, -0.052), Vector3(side * 0.145, 0.505, -0.018),
		Vector3(side * 0.143, 0.505, 0.024), Vector3(side * 0.137, 0.495, 0.056),
	]))
	for index in range(SHIRT_ROWS.size() - 3, -1, -1):
		var row: Vector4 = SHIRT_ROWS[index]
		var x := lerpf(-0.082, 0.132, smoothstep(0.108, 0.477, row.x))
		var angle := PI - asin(clampf(x / row.y, -0.96, 0.96)) * side
		strap.append(_shirt_point(row, angle) + Vector3(0, 0, 0.007 + (0.0015 if side > 0.0 else 0.0)))
	return strap


static func _collar() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var collar := [
		Vector3(0.051, 0.542, 0.036), Vector3(0.058, 0.530, -0.018),
		Vector3(0.046, 0.516, -0.049), Vector3(0.022, 0.491, -0.068),
		Vector3(0.080, 0.471, -0.075), Vector3(0.092, 0.490, -0.051),
		Vector3(0.086, 0.515, 0.012), Vector3(0.081, 0.531, 0.044),
	]
	for i in 3:
		_quad(tool, collar[i], collar[i + 1], collar[6 - i], collar[7 - i])
		var mirror := Vector3(-1, 1, 1)
		_quad(tool, collar[7 - i] * mirror, collar[6 - i] * mirror, collar[i + 1] * mirror, collar[i] * mirror)
	return tool.commit()


static func _boot_shape(side: float, levels: Array) -> ArrayMesh:
	var rows: Array[PackedVector3Array] = []
	for section: Vector4 in levels:
		var row := PackedVector3Array()
		for column in 32:
			var angle := TAU * float(column) / 32.0
			var fore := sin(angle)
			var toe := smoothstep(-0.088, -0.055, section.x) * (1.0 - smoothstep(-0.055, -0.016, section.x))
			row.append(Vector3(cos(angle) * section.y * (1.0 + 0.16 * absf(fore))
					- side * maxf(0.0, -fore) * 0.006, section.x,
					section.w + fore * section.z + toe * sin(angle * 13.0) * 0.0016))
		rows.append(row)
	return _ring_mesh(rows, true)


static func _ring_mesh(rows: Array[PackedVector3Array], caps := false,
		weights := PackedFloat32Array()) -> ArrayMesh:
	var arrays := Profiles.mesh_rings(rows, false, caps).surface_get_arrays(0)
	var uv := PackedVector2Array()
	for point: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
		uv.append(Vector2(point.x + point.z * 0.72, point.y + point.z * 0.38))
	arrays[Mesh.ARRAY_TEX_UV] = uv
	if not weights.is_empty():
		var bones := PackedInt32Array()
		bones.resize(weights.size())
		for index in range(1, bones.size(), 4):
			bones[index] = 1
		arrays[Mesh.ARRAY_BONES] = bones
		arrays[Mesh.ARRAY_WEIGHTS] = weights
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func _ribbon(points: PackedVector3Array, axis: Vector3, width: float) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half := axis * (width * 0.5)
	for i in range(points.size() - 1):
		_quad(tool, points[i] - half, points[i] + half, points[i + 1] + half, points[i + 1] - half)
	return tool.commit()


static func _disk(tool: SurfaceTool, center: Vector3, radius: float) -> void:
	for i in 10:
		var a := TAU * float(i) / 10.0
		var b := TAU * float(i + 1) / 10.0
		_triangle(tool, center + Vector3(0, 0, -0.0018),
				center + Vector3(cos(a), sin(a), 0) * radius,
				center + Vector3(cos(b), sin(b), 0) * radius)


static func _quad(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	_triangle(tool, a, b, c)
	_triangle(tool, a, c, d)


static func _triangle(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	tool.set_normal((c - a).cross(b - a).normalized())
	for point in [a, b, c]:
		tool.set_uv(Vector2(point.x + point.z * 0.72, point.y))
		tool.add_vertex(point)


static func _panel(mesh: ArrayMesh, material: Material) -> Dictionary:
	return {"mesh": mesh, "material": material}


static func _attach(parent: Node3D, label: String, mesh: ArrayMesh, material: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = label
	part.mesh = mesh
	part.material_override = material
	parent.add_child(part)
	return part


static func _cotton(tint: Color) -> ShaderMaterial:
	var material := Materials.get_material(tint, Materials.Finish.COTTON).duplicate() as ShaderMaterial
	material.set_shader_parameter(&"wool_albedo", WEAVE_MAP)
	material.set_shader_parameter(&"wool_normal", WEAVE_NORMAL)
	material.set_shader_parameter(&"wool_ao_roughness", WEAVE_CHANNELS)
	return material


static func _leather(tint: Color) -> ShaderMaterial:
	if _leather_materials.has(tint):
		return _leather_materials[tint]
	var material := Materials.get_material(tint, Materials.Finish.LEATHER).duplicate() as ShaderMaterial
	material.set_shader_parameter(&"tanned_leather_albedo", LEATHER_MAP)
	material.set_shader_parameter(&"use_tanned_leather", true)
	_leather_materials[tint] = material
	return material


static func _textured(texture: Texture2D, roughness: float, specular: float, cutout := false) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_texture = texture
	material.roughness = roughness
	material.metallic_specular = specular
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if cutout:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		material.alpha_scissor_threshold = 0.40
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material
