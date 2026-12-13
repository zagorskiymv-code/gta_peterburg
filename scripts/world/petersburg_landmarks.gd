@tool
extends RefCounted

const Junctions := preload("res://scripts/world/street_junction_plan.gd")

const Vegetation = preload("res://scripts/world/district_vegetation.gd")
const Geometry = preload("res://scripts/world/district_geometry.gd")
const Surfaces = preload("res://scripts/world/district_surfaces.gd")
const Finish = Surfaces.Finish
const Headquarters = preload("res://scripts/world/landmarks/general_staff.gd")
const CATHEDRAL := preload("res://scenes/world/landmarks/isaac/cathedral.tscn")
const Sculpture = preload("res://scripts/world/landmark_sculpture.gd")
const Facades = preload("res://scripts/world/district_facades.gd")
const LAMP := preload("res://scenes/world/props/gas_lamp.tscn")
const BENCH := preload("res://scenes/world/props/wooden_bench.tscn")

var marble := Surfaces.make(Color("#a4a197"), Finish.CUT_STONE)
var carved_stone := Surfaces.make(Color("#bdb6a4"), Finish.CUT_STONE)
var granite := Surfaces.make(Color("#68423c"), Finish.CUT_STONE)
var bronze := Surfaces.make(Color("#4b5946"), Finish.BRONZE)
var shadow := Surfaces.make(Color("#3a2c25"), Finish.WOOD)
var glazing := Surfaces.glazing()
var grass := Surfaces.make(Color("#686f48"), Finish.LAWN)
var box := BoxMesh.new()
var sculpture := Sculpture.new()


func build(parent: Node3D, paving: Material, flagstone: Material, ground: Material) -> void:
	Geometry.box(parent, "NorthernGround", Vector3(0, -0.45, -190), Vector3(180, 0.8, 200), ground, true)
	_tile(parent, "IsaacCrossStreet", Junctions.ISAAC_CROSS.get_center(), Junctions.ISAAC_CROSS.size, paving, 0.01)
	_tile(parent, "PalaceApproach", Junctions.PALACE_EAST.get_center(), Junctions.PALACE_EAST.size, paving, 0.01)

	_isaac_garden(Geometry.group(parent, "SaintIsaacGarden", Vector3(-49, 0, -93)), flagstone)
	var cathedral := CATHEDRAL.instantiate() as Node3D
	cathedral.position = Vector3(-48.2, 0, -145.6)
	parent.add_child(cathedral)
	_tile(parent, "IsaacStoneParvis", Vector2(-48.5, -142), Vector2(79, 76), flagstone, 0.018)
	_tile(parent, "IsaacNorthWalk", Vector2(-49, -174.5), Vector2(15, 7), flagstone, 0.017)
	# The Palace lane crosses the forecourt; its paving is the floor in that strip.
	for part in Junctions.subtract(Rect2(-61.5,-191,25,13), [Junctions.PALACE_WEST]):
		_tile(parent, "AdmiraltyForecourt", part.get_center(), part.size, flagstone, 0.017)
	for x in [-59.0, -39.0]:
		_tile(parent, "ForecourtPlanting", Vector2(x, -181), Vector2(3.4, 5.5), grass, 0.065)
		Vegetation.tree(parent, Vector3(x, 0.065, -181.2), 4.65, Vector3(0.38, 2.5, 0.38))
		for z in [-182.65, -179.45]:
			Vegetation.shrub(parent, Vector3(x, 0.065, z), 0.90)
		_prop(parent, BENCH, Vector3(x, 0.017, -184.5), 180)
	_tile(parent, "IsaacEastWalk", Vector2(-14.5, -117), Vector2(7, 7), flagstone, 0.017)
	Headquarters.new().build(parent, paving)
	_palace_square(Geometry.group(parent, "PalaceSquare", Vector3(17, 0, -222)), paving, flagstone)
	_palace(Geometry.group(parent, "WinterPalace", Vector3(17, 0, -271)))
	_new_hermitage(Geometry.group(parent, "NewHermitage", Vector3(78, 0, -278)))
	_tile(parent, "MillionnayaStreet", Vector2(61, -251.4), Vector2(56, 8), paving, 0.036)

	var facades := Facades.new()
	var blocks := Geometry.group(parent, "ConnectingFrontages")
	facades.add_building(blocks, "VoznesenskyHouse", Vector2(16.7, -110.3), -90, Vector2(11.8, 10.4), 3, Facades.Kind.MERCHANT, Color("#c8b895"))
	facades.add_building(blocks, "AdmiraltyTenement", Vector2(17, -138.2), -90, Vector2(23.6, 11), 4, Facades.Kind.TENEMENT, Color("#aebb9f"))
	facades.add_building(blocks, "Bookseller", Vector2(17, -158.75), -90, Vector2(17.5, 11), 2, Facades.Kind.SHOP, Color("#d2b19a"))
	facades.add_building(blocks, "WestAdmiraltyHouse", Vector2(34.15, -145.75), -90, Vector2(39.1, 7.3), 3, Facades.Kind.TENEMENT, Color("#d4b88d"))
	facades.add_building(blocks, "MorskayaHouse", Vector2(17.2, -76.7), -90, Vector2(14.2, 9.0), 4, Facades.Kind.MERCHANT, Color("#b7bda5"))


func _isaac_garden(garden: Node3D, stone: Material) -> void:
	# The northern park edge meets the bypass sidewalk. Keep the southern
	# street entrance connected to the bypass without paving over its lane
	# or the west-side courtyard frontage/footway that replaced the old lawn.
	var origin := Vector2(garden.position.x, garden.position.z)
	var drive := Junctions.WEST_STREET_MOUTH
	var west := Rect2(-76.5, -96.65, drive.position.x + 76.5, 9.15)
	var east := Rect2(drive.end.x, -96.65, Junctions.ISAAC_CROSS.position.x - drive.end.x, 16.65)
	for court in [west, east]:
		_tile(garden, "GardenCourt", court.get_center() - origin, court.size, stone, 0.028)
	for x: float in [-16, 16]:
		for north: bool in [true, false]:
			if x < 0 and not north:
				# The southwest entrance stays open; retain its small shrub bed.
				_tile(garden, "Lawn", Vector2(-3.5, 8.5), Vector2(2.4, 6), grass, 0.067)
				for offset in [-1.6, 1.6]:
					Vegetation.shrub(garden, Vector3(-3.5, 0.067, 8.5 + offset), 0.86)
				continue
			# Narrow only the two north beds alongside the bypass; shift the
			# west one inboard of the street, retaining all trees and shrubs.
			var cx := -18.9 if north and x < 0 else x
			var width := 12.7 if north and x < 0 else 18.5
			var z := -1.2 if north else 8.5
			_tile(garden, "Lawn", Vector2(cx, z), Vector2(width, 3.9 if north else 6.0), grass, 0.067)
			for offset: float in [-4.5, 0.0, 4.5]:
				var height := 4.45 if offset == 0.0 else 5.15
				Vegetation.tree(garden, Vector3(cx + offset * width / 18.5, 0.067, z), height, Vector3(0.42, 2.4, 0.42))
			var border := z + 1.1 if north else z - 1.9
			for offset: float in [-7.3, -2.0, 2.0, 7.3]:
				Vegetation.shrub(garden, Vector3(cx + offset * width / 18.5, 0.067, border), 1.03)
		_prop(garden, BENCH, Vector3(x - 2, 0.028, 1.55))
		_prop(garden, BENCH, Vector3(x + 2, 0.028, 4.4), 180)
		_prop(garden, LAMP, Vector3(x * 0.2, 0.028, -1.2))
		_prop(garden, LAMP, Vector3(x * 0.2, 0.028, 5))
	var monument := Geometry.group(garden, "NicholasIMonument", Vector3(0, 0, 8.5))
	Geometry.box(monument, "PedestalStep", Vector3(0, 0.15, 0), Vector3(3.3, 0.24, 2.5), marble, true)
	_cylinder(monument, "RedGranitePedestal", Vector3(0, 1.36, 0), 1.09, 1.29, 2.34, granite, 12)
	Geometry.collider(monument, "PedestalCollision", Vector3(0, 1.28, 0), Vector3(1.98, 2.55, 1.98))
	_cylinder(monument, "PedestalCap", Vector3(0, 2.56, 0), 1.23, 1.17, 0.22, marble, 12)
	var statue := Geometry.mesh_part(monument, "BronzeHorseAndRider", Vector3(0, 2.66, 0),
			sculpture.horse_and_rider(), bronze)
	statue.rotation_degrees.y = 90
	for side in [-1, 1]:
		Geometry.box(monument, "BronzeRelief", Vector3(side * 1.14, 1.26, 0),
				Vector3(0.13, 0.65, 0.96), bronze)


func _palace_square(square: Node3D, paving: Material, stone: Material) -> void:
	var origin := Vector2(square.position.x, square.position.z)
	var bounds := Rect2(origin - Vector2(53,36.5), Vector2(106,73))
	for part in Junctions.subtract(bounds, [Junctions.PALACE_WEST, Junctions.PALACE_EAST]):
		_tile(square, "ParadeGround", part.get_center() - origin, part.size, paving, 0.015)
	_tile(square, "PalaceForecourt", Vector2(0, -40), Vector2(106, 7), stone, 0.045)
	var monument := Geometry.group(square, "AlexanderColumn", Vector3(0, 0, 2))
	Geometry.box(monument, "GreyGraniteSteps", Vector3(0, 0.42, 0), Vector3(6.1, 0.83, 6.1), marble, true)
	Geometry.box(monument, "Pedestal", Vector3(0, 1.98, 0), Vector3(3.55, 2.64, 3.55), granite, true)
	var reliefs: Array[Transform3D] = []
	for yaw in [0, 90, 180, 270]:
		var basis := Basis(Vector3.UP, deg_to_rad(yaw))
		reliefs.append(Transform3D(basis.scaled_local(Vector3(2.42, 1.32, 0.12)),
				basis * Vector3(0, 1.91, 1.79)))
	Geometry.batch(monument, "BronzeBasReliefs", box, bronze, reliefs)
	_cylinder(monument, "ShaftFoot", Vector3(0, 3.37, 0), 1.38, 1.49, 0.63, bronze, 24)
	_cylinder(monument, "RedGraniteMonolith", Vector3(0, 11.64, 0), 0.95, 1.19, 16.1, granite, 32)
	_cylinder(monument, "BronzeCapital", Vector3(0, 19.98, 0), 1.38, 1.07, 0.65, bronze, 24)
	_cylinder(monument, "FigurePlinth", Vector3(0, 20.49, 0), 0.83, 1.30, 0.39, bronze, 24)
	Geometry.mesh_part(monument, "WingedAngelAndSerpent", Vector3(0, 20.68, 0), sculpture.angel(), bronze)
	_cross(monument, Vector3(0.61, 22.04, 0.10), 2.69, bronze)
	for at: Vector3 in [Vector3(-48, 0.015, -29), Vector3(48, 0.015, 29)]:
		_prop(square, LAMP, at)
	for x in [-48.4, 48.4]:
		for z in [-17.2, 17.2]:
			Vegetation.tree(square, Vector3(x, 0.015, z), 4.65, Vector3(0.38, 2.5, 0.38))
		for z in [-12.0, 11.5]:
			_prop(square, BENCH, Vector3(x, 0.015, z), -90.0 if x < 0 else 90.0)


func _palace(palace: Node3D) -> void:
	var plaster := Surfaces.make(Color("#a46a54"), Finish.PLASTER)
	plaster.set_shader_parameter(&"plaster_weathering", 0.42)
	var trim := Surfaces.make(Color("#b57b63"), Finish.CUT_STONE)
	var roof := Surfaces.make(Color("#565451"), Finish.SHEET_METAL)
	Geometry.box(palace, "WinterPalaceMasonry", Vector3(0, 6.3, 0), Vector3(102, 12.6, 25), plaster, true)
	Geometry.box(palace, "RusticatedGroundFloor", Vector3(0, 1.94, 0), Vector3(102.35, 3.88, 25.35), trim)
	Geometry.mesh_part(palace, "ContinuousCornice", Vector3(0, 3.95, 0), _palace_gate_course(), trim)
	for y in [11.82, 12.42]:
		Geometry.box(palace, "ContinuousCornice", Vector3(0, y, 0), Vector3(102.7, 0.29, 25.7), trim)
	Geometry.box(palace, "Roof", Vector3(0, 12.54, 0), Vector3(101.8, 0.25, 24.8), roof)
	var windows: Array[Transform3D] = []
	var frames: Array[Transform3D] = []
	var ornaments: Array[Transform3D] = []
	var columns: Array[Transform3D] = []
	var mullions: Array[Transform3D] = []
	var curved: Array[Transform3D] = []
	var peaked: Array[Transform3D] = []
	for i in 35:
		var x := (i - 17) * 2.86
		for y in [2.16, 6.54, 9.64]:
			if y < 3 and absi(i - 17) <= 1:
				continue
			frames.append(Geometry.box_transform(Vector3(x, y, 12.59), Vector3(1.37, 2.28, 0.23)))
			windows.append(Geometry.box_transform(Vector3(x, y, 12.735), Vector3(0.98, 1.83, 0.09)))
			ornaments.append(Geometry.box_transform(Vector3(x, y + 1.18, 12.75), Vector3(1.53, 0.13, 0.33)))
			ornaments.append(Geometry.box_transform(Vector3(x, y - 1.12, 12.81), Vector3(1.59, 0.12, 0.40)))
			mullions.append(Geometry.box_transform(Vector3(x, y, 12.80), Vector3(0.050, 1.85, 0.055)))
			mullions.append(Geometry.box_transform(Vector3(x, y + 0.27, 12.80), Vector3(0.99, 0.055, 0.055)))
			if y > 3.0:
				var pediments := curved if (i + int(y)) % 2 == 0 else peaked
				pediments.append(Transform3D(Basis.IDENTITY, Vector3(x, y + 1.20, 12.76)))
				for side in [-1, 1]:
					ornaments.append(Geometry.box_transform(Vector3(x + side * 0.64, y + 0.26, 12.75),
							Vector3(0.14, 1.66, 0.23)))
		if i % 2 == 0 or absi(i - 17) <= 3:
			columns.append(Transform3D(Basis.IDENTITY, Vector3(x - 1.43, 7.97, 12.81)))
		if i % 2 == 0:
			ornaments.append(Geometry.box_transform(Vector3(x, 13.05, 12.43), Vector3(0.37, 1.02, 0.39)))
	for side in [-1, 1]:
		for z in [-8.0, -4.0, 0.0, 4.0, 8.0]:
			for y in [2.16, 6.54, 9.64]:
				frames.append(Geometry.box_transform(Vector3(side * 51.10, y, z), Vector3(0.23, 2.28, 1.37)))
				windows.append(Geometry.box_transform(Vector3(side * 51.245, y, z), Vector3(0.09, 1.83, 0.98)))
	var rear_yaw := Basis(Vector3.UP, PI)
	for i in 25:
		for y in [2.16, 6.54, 9.64]:
			var x := (i - 12) * 3.95
			frames.append(Transform3D(rear_yaw, Vector3(x, y, -12.60)) *
					Geometry.box_transform(Vector3.ZERO, Vector3(1.37, 2.28, 0.24)))
			windows.append(Geometry.box_transform(Vector3(x, y, -12.76), Vector3(0.98, 1.83, 0.10)))
	Geometry.batch(palace, "BaroqueWindowFrames", box, trim, frames)
	Geometry.batch(palace, "Windows", box, glazing, windows)
	Geometry.batch(palace, "PaintedWindowMullions", box, shadow, mullions)
	Geometry.batch(palace, "CurvedWindowPediments", _pediment(false), trim, curved)
	Geometry.batch(palace, "AngularWindowPediments", _pediment(true), trim, peaked)
	_palace_roofline(palace, trim)
	Geometry.batch(palace, "SillsAndRoofOrnaments", box, trim, ornaments)
	_batch_columns(palace, columns, 7.25, 0.26, trim)
	for x in [-2.86, 0.0, 2.86]:
		Geometry.box(palace, "MainGate", Vector3(x, 1.52, 12.73), Vector3(2.13, 3.0, 0.14), shadow)
		var arch := CylinderMesh.new()
		arch.top_radius = 1.065
		arch.bottom_radius = 1.065
		arch.height = 0.14
		arch.radial_segments = 18
		Geometry.mesh_part(palace, "GateArch", Vector3(x, 3.0, 12.73), arch, shadow).rotation_degrees.x = 90
	_gate_details(palace, trim)


func _palace_gate_course() -> ArrayMesh:
	# Stop the projection at the three gate surrounds. Keep the whole river
	# face and both wings, but return to the wall behind the arch stones.
	const HALF_WIDTH := 51.35
	const DEPTH := 25.7
	const GATE_EDGE := 2.86 + 1.14 + 0.15 # outer axis + stone radius + joint clearance
	const REBATE := 0.23
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var center := BoxMesh.new()
	center.size = Vector3(GATE_EDGE * 2, 0.29, DEPTH - REBATE)
	surface.append_from(center, 0, Transform3D(Basis.IDENTITY, Vector3(0, 0, -REBATE * 0.5)))
	var wing := BoxMesh.new()
	wing.size = Vector3(HALF_WIDTH - GATE_EDGE, 0.29, DEPTH)
	for side in [-1, 1]:
		var x: float = side * (HALF_WIDTH + GATE_EDGE) * 0.5
		surface.append_from(wing, 0, Transform3D(Basis.IDENTITY, Vector3(x, 0, 0)))
	return surface.commit()


func _pediment(angular: bool) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 12:
		var x0 := lerpf(-0.74, 0.74, i / 12.0)
		var x1 := lerpf(-0.74, 0.74, (i + 1) / 12.0)
		var r0 := 1.0 - absf(x0 / 0.74)
		var r1 := 1.0 - absf(x1 / 0.74)
		var y0 := 0.31 * (r0 if angular else sqrt(maxf(0.0, 1.0 - pow(x0 / 0.74, 2.0))))
		var y1 := 0.31 * (r1 if angular else sqrt(maxf(0.0, 1.0 - pow(x1 / 0.74, 2.0))))
		for z in [0.06, 0.17]:
			var height := 0.07 if z > 0.1 else 0.0
			var a := Vector3(x0, y0 - height, z)
			var b := Vector3(x1, y1 - height, z)
			var c := b + Vector3.UP * 0.11
			var d := a + Vector3.UP * 0.11
			for vertex in [a, d, c, a, c, b]:
				surface.add_vertex(vertex)
	surface.generate_normals()
	return surface.commit()


func _palace_roofline(palace: Node3D, trim: Material) -> void:
	var rails: Array[Transform3D] = []
	var spindles: Array[Transform3D] = []
	var figures: Array[Transform3D] = []
	for z in [-12.39, 12.39]:
		for y in [12.73, 13.20]:
			rails.append(Geometry.box_transform(Vector3(0, y, z), Vector3(102.1, 0.16, 0.27)))
		for i in 178:
			spindles.append(Geometry.box_transform(Vector3((i - 88.5) * 0.565, 12.97, z),
					Vector3(0.12, 0.40, 0.14)))
		for i in 10:
			var yaw := (0.0 if z > 0 else PI) + (0.14 if i % 2 == 0 else -0.14)
			figures.append(Transform3D(Basis(Vector3.UP, yaw).scaled_local(Vector3.ONE * 0.78),
					Vector3((i - 4.5) * 10.77, 13.30, z)))
	for x in [-50.8, 50.8]:
		for y in [12.73, 13.20]:
			rails.append(Geometry.box_transform(Vector3(x, y, 0), Vector3(0.26, 0.16, 25.0)))
		for i in 43:
			spindles.append(Geometry.box_transform(Vector3(x, 12.97, (i - 21) * 0.565),
					Vector3(0.14, 0.40, 0.12)))
	Geometry.batch(palace, "BalustradeRails", box, trim, rails)
	Geometry.batch(palace, "BalustradeBalusters", box, trim, spindles)
	Geometry.batch(palace, "RoofStatues", sculpture.roof_figure(), bronze, figures)


func _gate_details(palace: Node3D, trim: Material) -> void:
	var arch_stones: Array[Transform3D] = []
	var doorwork: Array[Transform3D] = []
	for gate_x in [-2.86, 0.0, 2.86]:
		for i in 15:
			var theta := PI * i / 14.0
			var at := Vector3(gate_x + cos(theta) * 1.14, 3.0 + sin(theta) * 1.10, 12.84)
			arch_stones.append(Transform3D(Basis(Vector3.BACK, theta).scaled_local(
					Vector3(0.25, 0.22, 0.24)), at))
		for side in [-1, 1]:
			arch_stones.append(Geometry.box_transform(Vector3(gate_x + side * 1.135, 1.5, 12.83),
					Vector3(0.23, 3.04, 0.24)))
			for y in [0.48, 1.38, 2.46]:
				doorwork.append(Geometry.box_transform(Vector3(gate_x + side * 0.52, y, 12.84),
						Vector3(0.94, 0.069, 0.09)))
			doorwork.append(Geometry.box_transform(Vector3(gate_x + side * 0.065, 1.35, 12.85),
					Vector3(0.085, 2.67, 0.10)))
	Geometry.batch(palace, "GateStoneArchitraves", box, trim, arch_stones)
	Geometry.batch(palace, "ForgedGatework", box, bronze, doorwork)


func _tile(parent: Node3D, title: String, center: Vector2, size: Vector2, material: Material, top: float) -> void:
	Geometry.box(parent, title, Vector3(center.x, top - 0.48, center.y),
			Vector3(size.x, 0.96, size.y), material, true)


func _prop(parent: Node3D, scene: PackedScene, center: Vector3, yaw := 0.0) -> void:
	var prop: Node3D = scene.instantiate()
	prop.position = center
	prop.rotation_degrees.y = yaw
	parent.add_child(prop, true)


func _cross(parent: Node3D, center: Vector3, height: float, material: Material) -> void:
	Geometry.box(parent, "CrossUpright", center, Vector3(height * 0.105, height, height * 0.10), material)
	Geometry.box(parent, "CrossBeam", center + Vector3.UP * height * 0.15,
			Vector3(height * 0.68, height * 0.105, height * 0.10), material)


func _batch_columns(parent: Node3D, transforms: Array[Transform3D], height: float, radius: float,
		material: Material) -> void:
	var column := CylinderMesh.new()
	column.top_radius = radius * 0.84
	column.bottom_radius = radius
	column.height = height
	column.radial_segments = 20
	Geometry.batch(parent, "Columns", column, material, transforms)
	var ends: Array[Transform3D] = []
	for transform in transforms:
		for side in [-1, 1]:
			ends.append(Geometry.box_transform(transform.origin + Vector3.UP * side * height * 0.5,
					Vector3(radius * 2.65, radius * 0.63, radius * 2.65)))
	Geometry.batch(parent, "ColumnCapsAndPlinths", box, marble if material == granite else material, ends)


func _cylinder(parent: Node3D, title: String, center: Vector3, top: float, bottom: float,
		height: float, material: Material, segments: int) -> void:
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = top
	cylinder.bottom_radius = bottom
	cylinder.height = height
	cylinder.radial_segments = segments
	Geometry.mesh_part(parent, title, center, cylinder, material)


func _new_hermitage(museum: Node3D) -> void:
	var facade := Surfaces.make(Color("#b4a183"), Finish.PLASTER)
	var atlas_stone := Surfaces.make(Color("#4c5150"), Finish.CUT_STONE)
	Geometry.box(museum, "MuseumBody", Vector3(0, 6.5, 0), Vector3(20, 13, 19), facade, true)
	Geometry.box(museum, "UpperCornice", Vector3(0, 12.83, 0), Vector3(20.45, 0.43, 19.45), carved_stone)
	Geometry.box(museum, "Frieze", Vector3(0, 11.85, 9.62), Vector3(20.16, 0.66, 0.29), carved_stone)
	var windows: Array[Transform3D] = []
	var frames: Array[Transform3D] = []
	for x in [-8.3, -6.1, -3.6, 0.0, 3.6, 6.1, 8.3]:
		for y in [2.52, 8.62]:
			if y < 3.0 and absf(x) < 4.0:
				continue
			frames.append(Geometry.box_transform(Vector3(x, y, 9.58), Vector3(1.45, 2.38, 0.23)))
			windows.append(Geometry.box_transform(Vector3(x, y, 9.735), Vector3(1.05, 1.94, 0.14)))
	for yaw in [90, 180, 270]:
		var orientation := Basis(Vector3.UP, deg_to_rad(yaw))
		var face := 9.5 if yaw == 180 else 10.0
		for x in [-6.5, -3.25, 0.0, 3.25, 6.5]:
			for y in [2.52, 8.62]:
				var placement := Transform3D(orientation, Vector3.ZERO)
				frames.append(placement * Geometry.box_transform(Vector3(x, y, face + 0.07), Vector3(1.45, 2.38, 0.23)))
				windows.append(placement * Geometry.box_transform(Vector3(x, y, face + 0.23), Vector3(1.05, 1.94, 0.14)))
	var frieze_panels: Array[Transform3D] = []
	for i in 21:
		var x := (i - 10) * 0.91
		frieze_panels.append(Geometry.box_transform(Vector3(x, 11.84, 9.79), Vector3(0.55, 0.34, 0.08)))
	Geometry.batch(museum, "CarvedFacadeFrieze", box, marble, frieze_panels)
	Geometry.batch(museum, "WindowSurrounds", box, carved_stone, frames)
	Geometry.batch(museum, "MuseumWindows", box, glazing, windows)
	Geometry.box(museum, "Portal", Vector3(0, 2.31, 9.64), Vector3(3.7, 4.61, 0.24), carved_stone)
	Geometry.box(museum, "DoubleDoor", Vector3(0, 2.09, 9.79), Vector3(2.80, 4.13, 0.16), shadow)
	_tile(museum, "PorticoPlatform", Vector2(0, 11.52), Vector2(12.2, 5.25), carved_stone, 0.21)
	Geometry.box(museum, "PorticoEntablature", Vector3(0, 4.66, 11.52),
			Vector3(12.36, 0.54, 4.65), carved_stone)
	Geometry.box(museum, "PorticoCornice", Vector3(0, 4.99, 11.52),
			Vector3(12.66, 0.21, 4.91), marble)
	var figures: Array[Transform3D] = []
	var plinths: Array[Transform3D] = []
	for side in [-1, 1]:
		for i in 4:
			var x: float = side * (0.95 + i * 1.39)
			figures.append(Transform3D(Basis.IDENTITY, Vector3(x, 1.07, 13.20)))
		figures.append(Transform3D(Basis(Vector3.UP, side * PI / 2.0), Vector3(side * 5.37, 1.07, 11.10)))
	for placement in figures:
		plinths.append(Geometry.box_transform(placement.origin - Vector3.UP * 0.43, Vector3(0.98, 0.86, 0.91)))
		Geometry.collider(museum, "AtlasPedestal", placement.origin + Vector3.UP * 0.33, Vector3(0.88, 2.14, 0.78))
	Geometry.batch(museum, "GranitePedestals", box, atlas_stone, plinths)
	Geometry.batch(museum, "TenGraniteAtlantes", sculpture.atlas(), atlas_stone, figures)
	_prop(museum, LAMP, Vector3(7.25, -0.05, 15.15))
