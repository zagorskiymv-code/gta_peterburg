@tool
extends RefCounted

const Geometry := preload("res://scripts/world/district_geometry.gd")
const Surfaces := preload("res://scripts/world/district_surfaces.gd")
const ATLAS := preload("res://resources/architecture/atlas.res")

var limestone := Surfaces.make(Color("#bba98a"), Surfaces.Finish.CUT_STONE)
var sandstone := Surfaces.make(Color("#988066"), Surfaces.Finish.CUT_STONE)
var walnut := Surfaces.make(Color("#452e22"), Surfaces.Finish.WOOD)
var brass := Surfaces.make(Color("#ac803f"), Surfaces.Finish.BRONZE)
var granite := Surfaces.make(Color("#694940"), Surfaces.Finish.CUT_STONE)

var trim: Array[Transform3D] = []
var blocks: Array[Transform3D] = []
var glass: Array[Transform3D] = []
var wood: Array[Transform3D] = []
var metal: Array[Transform3D] = []
var bases: Array[Transform3D] = []


func build(museum: Node3D) -> void:
	var stucco := Surfaces.make(Color("#ac9371"), Surfaces.Finish.PLASTER)
	Geometry.box(museum, "MuseumBody", Vector3(0, 6.5, 0), Vector3(20, 13, 19), stucco, true)
	for side in 4:
		var rotation := Basis(Vector3.UP, side * PI / 2)
		var depth := 9.5 if side % 2 == 0 else 10.0
		_elevation(Transform3D(rotation, rotation.z * depth), 19.5 - depth, side == 0)
	_portico(museum)
	_entrance()
	var box := BoxMesh.new()
	Geometry.batch(museum, "CarvedLimestone", box, limestone, trim)
	Geometry.batch(museum, "SandstoneCourses", box, sandstone, blocks)
	Geometry.batch(museum, "MuseumWindows", box, Surfaces.glazing(), glass)
	Geometry.batch(museum, "MuseumJoinery", box, walnut, wood)
	Geometry.batch(museum, "GiltDetails", box, brass, metal)
	Geometry.batch(museum, "GranitePedestals", box, granite, bases)


func _elevation(face: Transform3D, half_width: float, front: bool) -> void:
	# Plinth, string courses and projecting cornice return around all four corners.
	for profile: Vector3 in [
			Vector3(0.33, 0.66, 0.13), Vector3(0.74, 0.12, 0.17),
			Vector3(4.95, 0.24, 0.27), Vector3(5.21, 0.13, 0.34),
			Vector3(6.36, 0.17, 0.22), Vector3(11.17, 0.19, 0.2),
			Vector3(12.32, 0.12, 0.24), Vector3(12.73, 0.19, 0.38),
			Vector3(12.95, 0.14, 0.48)]:
		trim.append(face * Geometry.box_transform(Vector3(0, profile.x, 0),
				Vector3(2 * (half_width + profile.z), profile.y, 2 * profile.z)))
	for i in 9:
		blocks.append(face * Geometry.box_transform(Vector3(0, 1.02 + i * 0.45, 0),
				Vector3(half_width * 2 + 0.14, 0.426, 0.14)))
	for i in 49:
		trim.append(face * Geometry.box_transform(Vector3((i - 24) * half_width / 25, 12.5, 0.14),
				Vector3(0.18, 0.25, 0.29)))
	var pitch := half_width / 3.63
	for i in range(-3, 4):
		var bay := face.translated_local(Vector3(i * pitch, 0, 0))
		if not front or absi(i) == 3:
			_window(bay, 2.69, 2.44)
		_window(bay, 8.56, 3.13)
		blocks.append(bay * Geometry.box_transform(Vector3(0, 11.79, 0.03), Vector3(2.1, 0.66, 0.12)))
		for j in range(-2, 3):
			var diamond := Transform3D(Basis(Vector3.BACK, PI / 4), Vector3(j * 0.394, 11.79, 0.11))
			trim.append(bay * diamond.scaled_local(Vector3(0.23, 0.23, 0.085)))
	for i in range(-4, 4):
		var pier := face.translated_local(Vector3((i + 0.5) * pitch, 0, 0))
		trim.append(pier * Geometry.box_transform(Vector3(0, 8.79, 0.05), Vector3(0.46, 4.56, 0.2)))
		for y in [6.63, 10.8, 11.0]:
			trim.append(pier * Geometry.box_transform(Vector3(0, y, 0.1), Vector3(0.65, 0.16, 0.3)))


func _window(bay: Transform3D, y: float, height: float) -> void:
	var window := bay.translated_local(Vector3(0, y, 0))
	trim.append(window * Geometry.box_transform(Vector3(0, 0, 0.1), Vector3(1.77, height + 0.32, 0.23)))
	glass.append(window * Geometry.box_transform(Vector3(0, 0, 0.22), Vector3(1.38, height, 0.04)))
	for side in [-1, 1]:
		trim.append(window * Geometry.box_transform(Vector3(0, side * (height / 2 + 0.17), 0.16),
				Vector3(2.03, 0.15, 0.42)))
		wood.append(window * Geometry.box_transform(Vector3(0, side * height / 6, 0.25),
				Vector3(1.38, 0.055, 0.05)))
	for x in [-0.68, 0.0, 0.68]:
		wood.append(window * Geometry.box_transform(Vector3(x, 0, 0.25), Vector3(0.065, height, 0.06)))
	if y > 6:
		for side in [-1, 1]:
			var rake := Transform3D(Basis(Vector3.BACK, -side * 0.31), Vector3(side * 0.49, 1.99, 0.14))
			trim.append(window * rake.scaled_local(Vector3(1.07, 0.12, 0.39)))


func _entrance() -> void:
	trim.append(Geometry.box_transform(Vector3(0, 2.31, 9.64), Vector3(3.7, 4.61, 0.24)))
	wood.append(Geometry.box_transform(Vector3(0, 2.09, 9.79), Vector3(2.8, 4.13, 0.16)))
	for side in [-1, 1]:
		for y in [0.89, 2.17, 3.45]:
			var panel := Vector3(side * 0.69, y, 9.89)
			metal.append(Geometry.box_transform(panel, Vector3(1.15, 1.12, 0.06)))
			wood.append(Geometry.box_transform(panel + Vector3.BACK * 0.04, Vector3(1.07, 1.04, 0.06)))
		metal.append(Geometry.box_transform(Vector3(side * 0.2, 1.5, 9.99), Vector3(0.06, 0.55, 0.1)))
		for x in [2.09, 3.47, 4.86]:
			trim.append(Geometry.box_transform(Vector3(side * x, 2.33, 9.6), Vector3(0.48, 4.2, 0.32)))


func _portico(museum: Node3D) -> void:
	Geometry.box(museum, "PorticoPlatform", Vector3(0, -0.27, 11.52),
			Vector3(12.2, 0.96, 5.25), limestone, true)
	# Split the 26 cm rise so a walking player can reach the statues on foot.
	Geometry.box(museum, "PorticoStep", Vector3(0, -0.03, 11.75),
			Vector3(13.12, 0.22, 5.71), limestone, true)
	var canopy := Geometry.group(museum, "PorticoRoof")
	var mouldings: Array[Transform3D] = []
	var beam: Array[Transform3D] = []
	beam.append(Geometry.box_transform(Vector3(0, 4.83, 11.61), Vector3(12.24, 0.83, 4.68)))
	for profile: Vector3 in [Vector3(4.45, 0.12, 12.39), Vector3(4.59, 0.08, 12.48),
			Vector3(5.14, 0.09, 12.55), Vector3(5.38, 0.15, 12.83), Vector3(5.51, 0.09, 13.0)]:
		mouldings.append(Geometry.box_transform(Vector3(0, profile.x, 11.61),
				Vector3(profile.z, profile.y, profile.z - 7.5)))
	for i in 41:
		mouldings.append(Geometry.box_transform(Vector3((i - 20) * 0.308, 5.24, 14.06), Vector3(0.15, 0.16, 0.27)))
	# Recessed ceiling panels between the front beam and the entrance.
	for i in range(-3, 4):
		for z in [10.57, 11.99]:
			mouldings.append(Geometry.box_transform(Vector3(i * 1.54, 4.376, z), Vector3(1.39, 0.04, 1.25)))
	var inscription := TextMesh.new()
	# Isolate glyph generation from the shared shop sign font cache.
	inscription.font = preload("res://resources/fonts/OldStandard-Regular.ttf").duplicate()
	inscription.text = "И М П Е Р А Т О Р С К І Й    Э Р М И Т А Ж Ъ"
	inscription.font_size = 96
	inscription.pixel_size = 0.005
	inscription.depth = 0.034
	Geometry.mesh_part(canopy, "Inscription", Vector3(0, 4.84, 13.96), inscription, walnut)
	Geometry.batch(canopy, "PorticoBeam", BoxMesh.new(), sandstone, beam)
	Geometry.batch(canopy, "PorticoRelief", BoxMesh.new(), limestone, mouldings)
	var figures: Array[Transform3D] = []
	for side in [-1, 1]:
		for i in 4:
			figures.append(Transform3D(Basis.IDENTITY, Vector3(side * (0.95 + i * 1.39), 1.07, 13.2)))
		figures.append(Transform3D(Basis(Vector3.UP, side * PI / 2), Vector3(side * 5.37, 1.07, 11.1)))
	for i in figures.size():
		var placement := figures[i]
		for profile: Vector3 in [Vector3(0.29, 0.16, 1.1), Vector3(0.4, 0.06, 1.02),
				Vector3(0.68, 0.5, 0.91), Vector3(0.96, 0.06, 1.0), Vector3(1.03, 0.08, 1.08)]:
			bases.append(Geometry.box_transform(Vector3(placement.origin.x, profile.x, placement.origin.z),
					Vector3(profile.z, profile.y, profile.z)))
		Geometry.collider(museum, "AtlasPedestal", placement.origin - Vector3.UP * 0.43, Vector3(1.02, 0.86, 1.02))
		# Keep the elbows clear of adjoining figures at the existing bay spacing.
		figures[i] = placement.scaled_local(Vector3(0.925, 1, 1))
	var stone := ShaderMaterial.new()
	stone.shader = preload("res://materials/hermitage_granite.gdshader")
	Geometry.batch(museum, "TenGraniteAtlantes", ATLAS, stone, figures)
	if not Engine.is_editor_hint():
		var event := preload("res://scripts/world/landmarks/atlantes_event.gd").new()
		event.name = "AtlantesEvent"
		museum.add_child(event)
		event.setup(figures, canopy, museum.get_node("TenGraniteAtlantes"))
