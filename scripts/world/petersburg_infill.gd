@tool
extends RefCounted

const Junctions := preload("res://scripts/world/street_junction_plan.gd")

const Vegetation = preload("res://scripts/world/district_vegetation.gd")
const Geometry = preload("res://scripts/world/district_geometry.gd")
const Surfaces = preload("res://scripts/world/district_surfaces.gd")
const Facades = preload("res://scripts/world/district_facades.gd")
const BENCH := preload("res://scenes/world/props/wooden_bench.tscn")
const LAMP := preload("res://scenes/world/props/gas_lamp.tscn")

var lawn := Surfaces.make(Color("#686f4a"), Surfaces.Finish.LAWN)
var gravel := Surfaces.make(Color("#a49a85"), Surfaces.Finish.GRAVEL)


func build(parent: Node3D, paving: Material, stone: Material) -> void:
	var roads := Geometry.group(parent, "SideStreets")
	# Bounds are x minimum, x maximum, z minimum, z maximum.
	var network := {
		"WestLaneLink": Vector4(-54, -32, 25, 31),
		"SouthernCrossStreet": Vector4(-54, -4, 65, 71),
		# Later-built court ranges, their gate and the footbridge walk break
		# the old 87 m line. Pave only the actual forecourts and service spurs;
		# the southern approach is the existing parallel MerchantServiceLane.
		"InnerQuayLane": Vector4(23, 29, -22, -19.85),
		"CanalServiceCourt": Vector4(25.8, 29, -14.65, 7.65),
		"CanalGardenApproach": Vector4(23, 29, 14.75, 22.65),
		"CanalServiceSpur": Vector4(22.9, 29, 41.3, 57.5),
		"CanalGardenLane": Vector4(29, 42, 14, 19),
		"NorthernQuayStreet": Vector4(38, 44, -183.25, -94),
	}
	# West Street meets the bypass, not a second avenue through the park.
	# Its last two metres meet the bypass crown without a step at the gutter.
	var mouth := Junctions.WEST_STREET_MOUTH
	var street := Rect2(mouth.position.x, mouth.end.y, mouth.size.x, 89.0 - mouth.end.y)
	_surface(roads, "WestStreet", street.get_center(), street.size, 0.0, paving)
	Geometry.graded_surface(roads, "WestStreetMouth", mouth, Vector2i.ONE,
			func(at: Vector2) -> float: return 0.037 * inverse_lerp(mouth.end.y, mouth.position.y, at.y), paving)
	# There is no carriageway south from Palace Lane through the cathedral
	# stairs and west garden. The existing forecourt serves pedestrians.
	for entry in [["AdmiraltyCrossStreet", Junctions.ADMIRALTY_CROSS], ["WestPalaceLane", Junctions.PALACE_WEST]]:
		var rect: Rect2 = entry[1]
		_surface(roads, entry[0], rect.get_center(), rect.size, 0.0, paving)
	for label in network:
		var b: Vector4 = network[label]
		_surface(roads, label, Vector2((b.x + b.y) * 0.5, (b.z + b.w) * 0.5),
				Vector2(b.y - b.x, b.w - b.z), 0.0, paving)

	_build_houses(Geometry.group(parent, "AdditionalFrontages"))
	var parks := Geometry.group(parent, "NeighbourhoodGardens")
	_garden(parks, Vector2(-39.9, -59), Vector2(16, 19), stone)
	_garden(parks, Vector2(35, 38), Vector2(11, 23), stone, true)
	_garden(parks, Vector2(26.55, -145.7), Vector2(7.4, 17.4), stone)
	_garden(parks, Vector2(-41.8, -245), Vector2(7.8, 20), stone)
	_garden(parks, Vector2(75.5, -211), Vector2(12, 23), stone)


func _build_houses(parent: Node3D) -> void:
	var facade := Facades.new()
	var lots := [
		["SouthwestCourt", -47.7, 48.8, -90, 23.8, 10.6, 4, Facades.Kind.TENEMENT, "#c8aa9d"],
		["SouthernRow", -26.05, 59.15, 0, 16.5, 8.7, 3, Facades.Kind.MERCHANT, "#d3c3a5"],
		["SouthernPrintworks", -37.6, 79.45, 180, 17.2, 10.9, 3, Facades.Kind.WAREHOUSE, "#a98370"],
		["SouthernTailor", -15.1, 79.45, 180, 14.8, 10.9, 3, Facades.Kind.SHOP, "#c5b596"],
		["QuayCustoms", 35.35, 7.05, -90, 13.9, 9.3, 3, Facades.Kind.CIVIC, "#d9c3a0"],
		["QuayMerchant", 35.55, 57.8, -90, 12.0, 8.9, 4, Facades.Kind.MERCHANT, "#c5c8ac"],
		["OuterBankRow", 80.45, 13.55, -90, 13.7, 8.3, 4, Facades.Kind.TENEMENT, "#cbaf9f"],
		["OuterBankWarehouse", 80.45, 35.5, -90, 19.5, 8.3, 3, Facades.Kind.WAREHOUSE, "#aa8b78"],
		["OuterBankSouthHouse", 80.45, 57.5, -90, 13.3, 8.3, 4, Facades.Kind.MERCHANT, "#c6c19d"],
		["NorthernMarket", 49.4, -108.1, -90, 20.4, 7.2, 3, Facades.Kind.SHOP, "#c5b294"],
		["NorthernCornerTenement", 49.4, -137.4, -90, 25.2, 7.2, 4, Facades.Kind.TENEMENT, "#d6c6a8"],
		["MillionnayaCorner", 49.65, -171.4, -90, 21.8, 7.7, 4, Facades.Kind.MERCHANT, "#c6b6a4"],
		["AdmiraltyWestRow", -74.0, -187.15, 90, 10.9, 8.4, 3, Facades.Kind.MERCHANT, "#d0bd99"],
		["MuseumLaneHouse", 81.55, -235.9, 180, 14.3, 10.5, 4, Facades.Kind.MERCHANT, "#d1b6a1"],
	]
	for lot in lots:
		facade.add_building(parent, lot[0], Vector2(lot[1], lot[2]), lot[3],
				Vector2(lot[4], lot[5]), lot[6], lot[7], Color(lot[8]))


func _garden(parent: Node3D, center: Vector2, size: Vector2, stone: Material, through_walk := false) -> void:
	var garden := Geometry.group(parent, "Garden", Vector3(center.x, 0, center.y))
	_surface(garden, "GravelCourt", Vector2.ZERO, size, 0.04, gravel)
	var edging: Array[Transform3D] = []
	var bed_size := Vector2(size.x - 2.2, size.y * 0.33)
	for side in [-1, 1]:
		var position := Vector2(0, side * size.y * 0.24)
		_surface(garden, "GrassBed", position, bed_size, 0.105, lawn)
		for edge in [-0.5, 0.5]:
			edging.append(Geometry.box_transform(Vector3(position.x, 0.082, position.y + edge * bed_size.y),
					Vector3(bed_size.x, 0.055, 0.11)))
			edging.append(Geometry.box_transform(Vector3(position.x + edge * bed_size.x, 0.082, position.y),
					Vector3(0.11, 0.055, bed_size.y)))
		for x in [-0.28, 0.28]:
			var at := Vector3(x * bed_size.x, 0.105, position.y)
			Vegetation.tree(garden, at, 4.8, Vector3(0.38, 2.5, 0.38))
		for x in [-0.32, 0.0, 0.32]:
			var at := Vector3(x * bed_size.x, 0.105, position.y - side * bed_size.y * 0.31)
			Vegetation.shrub(garden, at, 0.82 if x == 0.0 else 0.68)
		var bench_offset := 4.1 if through_walk else 1.25
		_prop(garden, BENCH, Vector3(side * (size.x * 0.5 - 1.25), 0.04, side * bench_offset), side * 90.0)
	Geometry.batch(garden, "StoneGardenEdging", BoxMesh.new(), stone, edging)
	_prop(garden, LAMP, Vector3(size.x * 0.5 - 0.65, 0.04, size.y * 0.5 - 0.65))


func _surface(parent: Node3D, label: String, center: Vector2, size: Vector2,
		height: float, material: Material) -> void:
	Geometry.box(parent, label, Vector3(center.x, height - 0.09, center.y),
			Vector3(size.x, 0.18, size.y), material, true)


func _prop(parent: Node3D, scene: PackedScene, center: Vector3, yaw := 0.0) -> void:
	var prop: Node3D = scene.instantiate()
	prop.position = center
	prop.rotation_degrees.y = yaw
	parent.add_child(prop, true)
