@tool
extends RefCounted

const Vegetation = preload("res://scripts/world/district_vegetation.gd")
const CourtyardRoof = preload("res://scripts/world/courtyard_roof.gd")
const Geometry = preload("res://scripts/world/district_geometry.gd")
const Facades = preload("res://scripts/world/district_facades.gd")
const Courtyards = preload("res://scripts/world/petersburg_courtyards.gd")
const LAMP := preload("res://scenes/world/props/gas_lamp.tscn")
const BENCH := preload("res://scenes/world/props/wooden_bench.tscn")

var brick := Geometry.solid_material(Color("#a56850"))
var produce := [Geometry.solid_material(Color("#a14030")), Geometry.solid_material(Color("#747e42")), Geometry.solid_material(Color("#c29453"))]
var stucco := Geometry.solid_material(Color("#baa48a"))
var stone_trim := Geometry.solid_material(Color("#cdbb9d"))
var wood := Geometry.solid_material(Color("#564434"))
var iron := Geometry.solid_material(Color("#414845"))
var grass := Geometry.solid_material(Color("#6b7450"))
var window := Geometry.solid_material(Color("#444843"))
var box := BoxMesh.new()


func build(parent: Node3D, paving: Material, stone: Material) -> void:
	var blocks := Geometry.group(parent, "UrbanBlocks")
	_streets(Geometry.group(blocks, "NewStreets"), paving, stone)
	var courts := Courtyards.new()
	courts.build_rental_block(blocks, "QuayRentalCourt", Vector2(72, -108.5), 90, 3, paving)
	courts.build_rental_block(blocks, "WorkshopRentalCourt", Vector2(-73.6, 86), 90, 4, paving)
	_market(Geometry.group(blocks, "StoneMarket", Vector3(-49.25, 0, -224.3)), paving)
	_firehouse(Geometry.group(blocks, "FireWatchHouse", Vector3(36.5, 0, 80)))
	_quay_yard(Geometry.group(blocks, "QuayServiceYard", Vector3(76, 0, -67)), paving, stone)
	_garden(Geometry.group(blocks, "IsaacWestGarden", Vector3(-62, 0, -172.5)), Vector2(9, 16), stone)
	_garden(Geometry.group(blocks, "SouthernGarden", Vector3(16, 0, 79)), Vector2(15, 13), stone)
	_garden(Geometry.group(blocks, "PalaceSidePromenade", Vector3(-49, 0, -272)), Vector2(24, 15), stone)
	_garden(Geometry.group(blocks, "OuterQuayGarden", Vector3(80, 0, 79)), Vector2(15, 14), stone)
	_frontages(blocks)
	_rebuild_west_blocks(blocks, paving, stone)
	_perimeter_blocks(blocks, paving, stone)


func _perimeter_blocks(blocks: Node3D, paving: Material, stone: Material) -> void:
	var facades := Facades.new()
	var southern := Geometry.group(blocks, "PrintworksCourt")
	_lot(facades, southern, "TailorCourtSouthReturn", Vector4(-22.5, 84.9, -8.0, 88.4), 0, 3, "#c4aa8e")

	var central := Geometry.group(blocks, "MorskayaCourtyards")
	_lot(facades, central, "AdmiraltyNorthReturn", Vector4(26.0, -165.3, 30.5, -158.7), 180, 4, "#c5ad8e")
	_lot(facades, central, "AdmiraltySouthRange", Vector4(22.5, -132.0, 30.5, -126.2), 0, 4, "#bdb296")
	_lot(facades, central, "VoznesenskyNorthRange", Vector4(21.9, -116.2, 26.0, -110.8), 180, 3, "#cbb795")
	_lot(facades, central, "VoznesenskySouthRange", Vector4(21.9, -106.7, 26.0, -103.35), 0, 3, "#bdab92")
	_court_garden(central, Vector2(23.95, -108.75), Vector2(3.9, 3.8), stone)
	_lot(facades, central, "MorskayaNorthRange", Vector4(21.7, -84.65, 32.8, -82.0), 180, 4, "#b6ae93")
	_lot(facades, central, "MorskayaCanalRange", Vector4(32.8, -84.65, 39.95, -69.6), -90, 4, "#bdac95")
	_court_garden(central, Vector2(27.1, -76.15), Vector2(9.0, 10.1), stone)

	var canal := Geometry.group(blocks, "CanalCourtRanges")
	_lot(facades, canal, "NorthCourtRange", Vector4(25.9, -19.85, 30.7, -14.65), 180, 3, "#c6b295")
	_lot(facades, canal, "LowerCourtNorthRange", Vector4(26.3, 26.25, 40.55, 30.35), 180, 3, "#bfa98e")
	_lot(facades, canal, "LowerCourtSouthRange", Vector4(23.0, 57.5, 31.1, 63.8), 0, 4, "#b5ac92")
	_lot(facades, canal, "SouthCourtRange", Vector4(24.35, 7.65, 30.7, 14.75), 0, 3, "#c0ad89")
	_slab(canal, "CanalCourtFloor", Vector2(23.8, -3.2), Vector2(4, 18.1), 0.023, paving)

	var palace := Geometry.group(blocks, "EastPalaceCourt")
	_lot(facades, palace, "MuseumWestRange", Vector4(67.5, -241.15, 74.4, -222.6), 90, 4, "#c8b090")
	_lot(facades, palace, "GardenEastRange", Vector4(84.6, -220.3, 88.5, -204.0), -90, 4, "#cab498")
	_lot(facades, palace, "MuseumNorthRange", Vector4(67.5, -246.9, 88.7, -241.15), 180, 4, "#b7ad95")
	_slab(palace, "MuseumCourtWalk", Vector2(70.9, -219.5), Vector2(6.7, 5.2), 0.04, stone)

	var east := Geometry.group(blocks, "OuterCanalCourts")
	_lot(facades, east, "NorthernCourtEastWing", Vector4(85.3, 2.8, 88.9, 20.4), -90, 3, "#c4b197")
	_lot(facades, east, "NorthernCourtNorthWing", Vector4(76.3, 2.8, 85.3, 6.7), 180, 3, "#c4b197")
	_lot(facades, east, "MiddleCourtEastWing", Vector4(86.05, 25.5, 88.9, 45.35), -90, 4, "#c0b097")
	_lot(facades, east, "SouthernCourtEastWing", Vector4(85, 50.85, 88.9, 64.15), -90, 3, "#b8a88c")
	_lot(facades, east, "SouthernCourtSouthWing", Vector4(81, 64.15, 88.9, 67.65), 0, 3, "#b8a88c")
	_slab(east, "PlantingBed", Vector2(85.35, 37.5), Vector2(1.05, 9.2), 0.058, grass)
	for z in [34.0, 37.5, 41.0]:
		Vegetation.shrub(east, Vector3(85.35, 0.058, z), 0.55)

func _court_garden(parent: Node3D, at: Vector2, dimensions: Vector2, stone: Material) -> void:
	var garden := Geometry.group(parent, "CourtGarden", Vector3(at.x, 0, at.y))
	_slab(garden, "GardenCourt", Vector2.ZERO, dimensions, 0.037, stone)
	for side: float in [-1.0, 1.0]:
		var bed := Vector2(0, side * dimensions.y * 0.28)
		_slab(garden, "PlantingBed", bed, Vector2(dimensions.x * 0.70, dimensions.y * 0.21), 0.063, grass)
		Vegetation.tree(garden, Vector3(bed.x, 0.063, bed.y), 3.8, Vector3(0.28, 1.9, 0.28))
		if dimensions.x > 6.0:
			for x: float in [-1.0, 1.0]:
				Vegetation.shrub(garden, Vector3(x * dimensions.x * 0.24, 0.063, bed.y), 0.62)


func _rebuild_west_blocks(parent: Node3D, paving: Material, stone: Material) -> void:
	var facades := Facades.new()
	var arches := Courtyards.new()
	var north := Geometry.group(parent, "IsaacSouthCourtyard")
	_street_wall(facades, arches, north, Vector4(-79.5, -79.5, -15.0, -72.5), 180, [-72.5, -44.0])
	_street_wall(facades, arches, north, Vector4(-79.5, -43.0, -39.3, -34.0), 0, [-72.5, -44.0])
	# The mechanical workshop occupies the central part of the south range.
	_street_wall(facades, arches, north, Vector4(-22.3, -43.0, -15.0, -34.0), 0, [])
	_street_wall(facades, arches, north, Vector4(-79.5, -86.5, -34.0, -79.5), -90, [-57.0])
	_street_wall(facades, arches, north, Vector4(-79.5, -15.0, -53.81, -8.0), 90, [-57.0])
	_lot(facades, north, "NorthernTenement", Vector4(-15.0, -53.81, -8.0, -34.0), 90, 4,
			"#d9c6a9", false, true)
	CourtyardRoof.add(north, Vector4(-86.5, -79.5, -8.0, -34.0),
			Vector4(-79.5, -72.5, -15.0, -43.0), 11.03, 1.8, 5)
	_plant_court(north, [Vector2(-65, -62), Vector2(-54, -52), Vector2(-34, -60), Vector2(-23, -52)], stone)

	var middle := Geometry.group(parent, "NevaResidentialCourtyard")
	_street_wall(facades, arches, middle, Vector4(-79.5, -20.0, -14.0, -13.0), 180, [-57.0, -29.0])
	_street_wall(facades, arches, middle, Vector4(-79.5, 17.0, -14.0, 24.0), 0, [-57.0, -43.0, -30.25])
	_lot(facades, middle, "QuayShop", Vector4(-86.5, -20.0, -79.5, -1.89), -90, 4,
			"#d9c6a9", true, true)
	_street_wall(facades, arches, middle, Vector4(-1.89, -86.5, 24.0, -79.5), -90, [1.3])
	_street_wall(facades, arches, middle, Vector4(-20.0, -14.0, 24.0, -7.0), 90, [9.5])
	CourtyardRoof.add(middle, Vector4(-86.5, -20.0, -7.0, 24.0),
			Vector4(-79.5, -13.0, -14.0, 17.0), 11.03, 1.8, 10)
	_slab(middle, "GardenCourt", Vector2(-46.75, 2), Vector2(65.5, 30), 0.016, stone)
	_slab(middle, "SouthArchFloor", Vector2(-43, 20.25), Vector2(3.6, 8.5), 0.036, stone)
	_slab(middle, "NevaCourtPassage", Vector2(-69, 1.3), Vector2(32, 3.2), 0.028, paving)
	_plant_court(middle, [Vector2(-72, -7), Vector2(-48, -7), Vector2(-35, 10.5), Vector2(-20, -7)], stone)

	var south := Geometry.group(parent, "SouthernResidentialCourtyard")
	_street_wall(facades, arches, south, Vector4(-79.5, 34.2, -18.0, 41.2), 180, [-57.0, -29.0])
	_street_wall(facades, arches, south, Vector4(-79.5, 57.0, -18.0, 64.0), 0, [-57.0, -29.0])
	_street_wall(facades, arches, south, Vector4(34.2, -86.5, 64.0, -79.5), -90, [49.0])
	# The carriage workshop occupies the northern part of the east range.
	_street_wall(facades, arches, south, Vector4(49.8, -18.0, 64.0, -8.0), 90, [])
	CourtyardRoof.add(south, Vector4(-86.5, 34.2, -8.0, 64.0),
			Vector4(-79.5, 41.2, -18.0, 57.0), 11.03, 1.8, 6)
	_plant_court(south, [Vector2(-69, 49), Vector2(-46, 49), Vector2(-36, 49)], stone)

	# Join the existing east–west routes to the embankment between the blocks.
	_slab(parent, "QuayCrossStreet", Vector2(-82, -27), Vector2(14, 10), 0.011, paving)
	_slab(parent, "WorkshopCrossStreet", Vector2(-71.5, 28), Vector2(35, 6), 0.029, paving)
	_slab(parent, "SouthQuayCrossStreet", Vector2(-74.5, 68), Vector2(29, 6), 0.028, paving)


# Bounds are along-start, across-start, along-end, across-end.
func _street_wall(facades: RefCounted, arches: RefCounted, parent: Node3D, bounds: Vector4,
		yaw: float, gates: Array) -> void:
	var depth := bounds.w - bounds.y
	var vertical := absf(yaw) == 90.0
	var across := (bounds.y + bounds.w) * 0.5
	var start := bounds.x
	for gate: float in gates:
		_street_range(facades, parent, start, gate - 3.19, bounds.y, bounds.w, yaw)
		var center := Vector2(across, gate) if vertical else Vector2(gate, across)
		arches.add_passage(parent, "CourtArch", center, yaw, 4, depth, true)
		start = gate + 3.19
	_street_range(facades, parent, start, bounds.z, bounds.y, bounds.w, yaw)


func _street_range(facades: RefCounted, parent: Node3D, first: float, last: float,
		near_edge: float, far_edge: float, yaw: float) -> void:
	if last - first < 0.01:
		return
	var count := maxi(1, roundi((last - first) / 17.0))
	for index in count:
		var low := lerpf(first, last, float(index) / count)
		var high := lerpf(first, last, float(index + 1) / count)
		var lot := Vector4(near_edge, low, far_edge, high) if absf(yaw) == 90.0 else Vector4(low, near_edge, high, far_edge)
		_lot(facades, parent, "StreetRange", lot, yaw, 4, ["#d3c3a6", "#d9c6a9", "#caba9e"][index % 3], false, true)


func _plant_court(parent: Node3D, beds: Array, stone: Material) -> void:
	for center: Vector2 in beds:
		_slab(parent, "GardenWalk", center, Vector2(9.3, 11.6), 0.037, stone)
		_slab(parent, "LindenBed", center, Vector2(7.6, 9.8), 0.075, grass)
		Vegetation.tree(parent, Vector3(center.x - 1.5, 0.075, center.y - 2.45), 4.65, Vector3.ZERO, 1.33)
		Vegetation.tree(parent, Vector3(center.x + 1.2, 0.075, center.y + 1.9), 4.15, Vector3.ZERO, 1.27)


func _lot(facades: RefCounted, parent: Node3D, title: String, bounds: Vector4,
		yaw: float, floors: int, tint: String, retail := false, shared_roof := false) -> void:
	var dimensions := Vector2(bounds.z - bounds.x, bounds.w - bounds.y)
	if absf(yaw) == 90.0:
		dimensions = Vector2(dimensions.y, dimensions.x)
	var kind := Facades.Kind.SHOP if retail else Facades.Kind.TENEMENT
	facades.add_building(parent, title, Vector2((bounds.x + bounds.z) / 2, (bounds.y + bounds.w) / 2),
			yaw, dimensions, floors, kind, Color(tint), shared_roof)


func _streets(parent: Node3D, paving: Material, stone: Material) -> void:
	# Rectangles reference the existing main, palace, and quay streets.
	var roads := {
		"IsaacGardenLane": Vector4(-86, -76.5, -98.5, -93.5),
		"IsaacGardenCross": Vector4(-76.5, -54, -98.5, -93.5),
		"MarketStreet": Vector4(-58, -53, -202, -188.5),
		"MarketToPalace": Vector4(-53, -36, -202, -197),
		"PalaceWestStreet": Vector4(-40, -36, -265, -202),
		"RentalCourtApproach": Vector4(-69, -63, -232.5, -229),
		"WestPalaceLateral": Vector4(-69, -40, -229, -224),
		"RentalServiceLane": Vector4(-69, -49, -268, -263.5),
		"QuayCourtApproach": Vector4(44, 56.5, -124.2, -120.35),
		"QuayCourtForecourt": Vector4(53.25, 56.5, -120.35, -107),
		"OuterServiceLane": Vector4(87.5, 89.1, -111, -93),
		"SouthwestCourtLink": Vector4(-56.5, -53.5, 71, 74),
		"WorkshopRearLane": Vector4(-89.15, -87.5, 72, 87.2),
		"WorkshopServiceLink": Vector4(-89.15, -56.5, 87.2, 89),
		"OuterQuayGardenAccess": Vector4(68, 74, 70, 78),
	}
	for label in roads:
		var rect: Vector4 = roads[label]
		_slab(parent, label, Vector2((rect.x + rect.y) * 0.5, (rect.z + rect.w) * 0.5),
				Vector2(rect.y - rect.x, rect.w - rect.z), 0.025, paving)
	_slab(parent, "MarketForecourt", Vector2(-47, -234), Vector2(21, 3), 0.035, stone)
	_slab(parent, "WestPalaceFootway", Vector2(-42, -232.5), Vector2(4, 50), 0.05, stone)
	_slab(parent, "StationForecourt", Vector2(35, 73), Vector2(17, 4), 0.04, stone)


func _frontages(parent: Node3D) -> void:
	var facades := Facades.new()
	var lots := [
		["GardenFrontage", -85, -240.75, 90, 9.5, 6, 4, "#c4ab92"],
		["WestBoundaryFrontage", -81, -272, 90, 18, 9, 5, "#b7ab92"],
		["PalaceServiceHouse", -53, -285, 0, 14, 6, 3, "#bda78c"],
		["GardenGateHouse", -79, -89, 0, 11, 7, 2, "#c6b398"],
		["IsaacWestFrontage", -17, -85, 90, 10, 8, 4, "#bdb196"],
		["QuayLodging", 85, -201, 180, 7, 6, 3, "#beaa94"],
		["QuayEastHouse", 80, -223.8, -90, 7, 11, 4, "#b3b197"],
		["CanalNorthEnd", 32, -92, 180, 10, 5.3, 3, "#baa98b"],
		["InnerCanalCourtyardHouse", 31.75, -105.8, 90, 20.8, 11.5, 4, "#cbbba3"],
		["WestAdmiraltyWorkshop", -72, -278, 90, 15, 8, 2, "#bca586"],
	]
	for lot in lots:
		var kind := Facades.Kind.TENEMENT if int(lot[6]) >= 4 else Facades.Kind.MERCHANT
		facades.add_building(parent, lot[0], Vector2(lot[1], lot[2]), lot[3], Vector2(lot[4], lot[5]),
				lot[6], kind, Color(lot[7]))


func _market(market: Node3D, paving: Material) -> void:
	_slab(market, "MarketPassage", Vector2(0, 0), Vector2(25, 17), 0.038, paving)
	for side in [-1, 1]:
		var row := Geometry.group(market, "MerchantGallery", Vector3(side * 9.5, 0, 0))
		Geometry.box(row, "BrickHall", Vector3(side * 1.25, 2.0, 0),
				Vector3(4.5, 4.0, 15.9), stucco, true)
		Geometry.box(row, "GalleryRoof", Vector3(0, 4.11, 0),
				Vector3(7.26, 0.33, 17.25), stone_trim)
		var pilasters: Array[Transform3D] = []
		var signboards: Array[Transform3D] = []
		var arches: Array[Transform3D] = []
		for i in 6:
			var z := -7.4 + i * 2.95
			pilasters.append(Geometry.box_transform(Vector3(-side * 3.25, 1.92, z), Vector3(0.5, 3.84, 0.46)))
			Geometry.collider(row, "GalleryPier", Vector3(-side * 3.25, 1.92, z), Vector3(0.5, 3.84, 0.46))
			signboards.append(Geometry.box_transform(Vector3(-side * 1.02, 2.88, z), Vector3(0.14, 0.28, 1.45)))
		for i in 5:
			var center_z := -5.925 + i * 2.95
			for j in 9:
				var angle := PI * j / 8.0
				var center := Vector3(-side * 3.25, 2.84 + sin(angle) * 1.07,
						center_z + cos(angle) * 1.32)
				var tangent := atan2(1.32 * sin(angle), 1.07 * cos(angle))
				var basis := Basis(Vector3.RIGHT, tangent).scaled_local(Vector3(0.48, 0.48, 0.24))
				arches.append(Transform3D(basis, center))
		Geometry.batch(row, "ArcadeVoussoirs", box, stone_trim, arches)
		Geometry.batch(row, "StonePiers", box, stone_trim, pilasters)
		Geometry.batch(row, "ShopfrontHeaders", box, wood, signboards)
		for i in 5:
			var z := -5.9 + i * 2.95
			Geometry.box(row, "Counter", Vector3(-side * 1.86, 0.61, z), Vector3(1.16, 1.22, 1.63), wood, true)
			_stock_counter(row, Vector3(-side * 1.86, 1.22, z), i)
	for side: float in [-1.0, 1.0]:
		Geometry.box(market, "FairSignPost", Vector3(side * 2.14, 1.68, 7.85),
				Vector3(0.14, 3.36, 0.14), wood, true)
	Geometry.box(market, "FairSignBoard", Vector3(0, 3.14, 7.87), Vector3(4.43, 0.46, 0.12), wood)
	var title := Label3D.new()
	title.text = "ЯРМАРКА"
	title.font_size = 44
	title.pixel_size = 0.008
	title.position = Vector3(0, 3.14, 7.95)
	title.modulate = Color("#edca8e")
	market.add_child(title)
	_prop(market, LAMP, Vector3(-3.5, 0.04, 6.1))
	_prop(market, LAMP, Vector3(3.5, 0.04, -6.1))


func _stock_counter(row: Node3D, at: Vector3, index: int) -> void:
	Geometry.box(row, "CounterCloth", at + Vector3.UP * 0.014, Vector3(1.10, 0.028, 1.53), produce[index % 3])
	Geometry.box(row, "ProduceTray", at + Vector3(0, 0.064, -0.26), Vector3(0.79, 0.10, 0.58), wood)
	var fruit := SphereMesh.new()
	fruit.radial_segments = 7
	fruit.rings = 3
	var heap: Array[Transform3D] = []
	for i in 12:
		heap.append(Geometry.box_transform(at + Vector3(-0.27 + (i % 4) * 0.177, 0.16 + (i % 3) * 0.014,
				-0.44 + (i / 4) * 0.15), Vector3(0.14, 0.17, 0.14)))
	Geometry.batch(row, "ApplesOrRoots", fruit, produce[(index + 1) % 3], heap)
	for i in 3:
		Geometry.box(row, "FoldedGoods", at + Vector3(0.02, 0.06 + i * 0.055, 0.43), Vector3(0.62, 0.057, 0.39), produce[(i + index) % 3])


func _firehouse(station: Node3D) -> void:
	Geometry.box(station, "StationMasonry", Vector3(0, 3.27, 0), Vector3(16, 6.55, 9), brick, true)
	Geometry.box(station, "Entablature", Vector3(0, 6.31, 0), Vector3(16.4, 0.49, 9.4), stone_trim)
	var parts: Array[Transform3D] = []
	for x in [-5.0, 0.0, 5.0]:
		Geometry.box(station, "EngineBayDoor", Vector3(x, 1.78, -4.61), Vector3(2.65, 3.57, 0.21), wood)
		Geometry.box(station, "EngineBayLintel", Vector3(x, 3.60, -4.66), Vector3(3.05, 0.35, 0.31), stone_trim)
	var casings: Array[Transform3D] = []
	for yaw in [0, 90, 180, 270]:
		var yaw_basis := Basis(Vector3.UP, deg_to_rad(yaw))
		var face := 4.5 if yaw % 180 == 0 else 8.0
		var offsets := [-5.0, 0.0, 5.0] if yaw % 180 == 0 else [-2.65, 0.0, 2.65]
		for offset: float in offsets:
			for y in ([5.1] if yaw == 180 else [2.31, 5.1]):
				var orientation := Transform3D(yaw_basis, Vector3.ZERO)
				casings.append(orientation * Geometry.box_transform(Vector3(offset, y, face + 0.045), Vector3(1.75, 1.56, 0.11)))
				parts.append(orientation * Geometry.box_transform(Vector3(offset, y, face + 0.14), Vector3(1.46, 1.26, 0.10)))
	Geometry.batch(station, "StoneWindowSurrounds", box, stone_trim, casings)
	Geometry.batch(station, "UpperWindows", box, window, parts)
	Geometry.box(station, "FloorStringcourse", Vector3(0, 4.28, 0), Vector3(16.2, 0.16, 9.19), stone_trim)
	var sign_label := Label3D.new()
	sign_label.name = "PeriodStationSign"
	sign_label.position = Vector3(0, 5.90, -4.61)
	sign_label.rotation_degrees.y = 180
	sign_label.text = "ПОЖАРНАЯ ЧАСТЬ"
	sign_label.font_size = 40
	sign_label.pixel_size = 0.0065
	sign_label.outline_size = 0
	sign_label.modulate = Color("#f1d4a4")
	station.add_child(sign_label)
	Geometry.box(station, "Watchtower", Vector3(0, 10.65, 0.35), Vector3(4.25, 8.4, 4.2), brick)
	Geometry.box(station, "WatchBalcony", Vector3(0, 14.72, 0.35), Vector3(5.15, 0.31, 5.05), stone_trim)
	Geometry.box(station, "LanternStage", Vector3(0, 16.04, 0.35), Vector3(3.21, 2.45, 3.21), stucco)
	for yaw in [0, 90, 180, 270]:
		var side := Geometry.group(station, "LookoutWindow", Vector3(0, 16.06, 0.35))
		side.rotation_degrees.y = yaw
		Geometry.box(side, "DeepWindow", Vector3(0, 0, 1.62), Vector3(1.83, 1.51, 0.13), window)
	var rails: Array[Transform3D] = []
	for side in [-1, 1]:
		rails.append(Geometry.box_transform(Vector3(side * 2.40, 15.46, 0.35), Vector3(0.08, 0.10, 4.84)))
		rails.append(Geometry.box_transform(Vector3(0, 15.46, 0.35 + side * 2.40), Vector3(4.84, 0.10, 0.08)))
		for i in 7:
			var offset := -2.40 + 0.80 * i
			rails.append(Geometry.box_transform(Vector3(side * 2.40, 15.12, 0.35 + offset), Vector3(0.07, 0.68, 0.07)))
			if i > 0 and i < 6:
				rails.append(Geometry.box_transform(Vector3(offset, 15.12, 0.35 + side * 2.40), Vector3(0.07, 0.68, 0.07)))
	Geometry.batch(station, "IronBalconyRail", box, iron, rails)
	var cap := CylinderMesh.new()
	cap.radial_segments = 4
	cap.bottom_radius = 2.78
	cap.top_radius = 0.13
	cap.height = 2.05
	Geometry.mesh_part(station, "WatchtowerRoof", Vector3(0, 18.27, 0.35), cap, iron).rotation_degrees.y = 45


func _quay_yard(yard: Node3D, paving: Material, stone: Material) -> void:
	_slab(yard, "ServiceCourt", Vector2(0, 0), Vector2(24, 28), 0.035, paving)
	_slab(yard, "QuayAccess", Vector2(-9, 0), Vector2(7, 30), 0.047, stone)
	var facade := Facades.new()
	facade.add_building(yard, "WarehouseNorth", Vector2(3.5, -10), -90, Vector2(9, 12), 2,
			Facades.Kind.WAREHOUSE, Color("#a27a67"))
	facade.add_building(yard, "WarehouseSouth", Vector2(3.5, 9), -90, Vector2(10, 12), 3,
			Facades.Kind.WAREHOUSE, Color("#aa846d"))
	for z in [-5.5, 4.5]:
		Geometry.box(yard, "ShippingCrate", Vector3(3.5, 0.40, z), Vector3(0.96, 0.8, 0.92), wood, true)
	_prop(yard, LAMP, Vector3(-4, 0.04, -12))


func _garden(garden: Node3D, size: Vector2, stone: Material) -> void:
	_slab(garden, "GravelWalk", Vector2.ZERO, size, 0.018, stone)
	for side in [-1, 1]:
		var bed := Vector2(side * size.x * 0.31, 0)
		_slab(garden, "PlantingBed", bed, Vector2(size.x * 0.31, size.y - 2.2), 0.08, grass)
		for fraction in [-0.29, 0.0, 0.29]:
			var position := Vector3(bed.x, 0.08, fraction * size.y)
			Vegetation.tree(garden, position, 4.65, Vector3(0.36, 2.0, 0.36))
		for fraction in [-0.37, -0.15, 0.15, 0.37]:
			var position := Vector3(bed.x - side * size.x * 0.07, 0.08, fraction * size.y)
			Vegetation.shrub(garden, position, 0.84)
	_prop(garden, BENCH, Vector3(0, 0.018, size.y * 0.30))
	_prop(garden, LAMP, Vector3(size.x * 0.15, 0.018, -size.y * 0.39))


func _slab(parent: Node3D, label: String, center: Vector2, dimensions: Vector2,
		height: float, material: Material) -> void:
	Geometry.box(parent, label, Vector3(center.x, height - 0.12, center.y),
			Vector3(dimensions.x, 0.24, dimensions.y), material, true)


func _prop(parent: Node3D, scene: PackedScene, center: Vector3) -> void:
	var prop: Node3D = scene.instantiate()
	prop.position = center
	parent.add_child(prop, true)
