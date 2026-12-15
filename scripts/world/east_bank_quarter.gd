@tool
extends RefCounted

const Relief := preload("res://scripts/world/street_relief.gd")
const G = preload("res://scripts/world/district_geometry.gd")
const Surfaces = preload("res://scripts/world/district_surfaces.gd")
const Finish = Surfaces.Finish
const Period = preload("res://scripts/ui/period_theme.gd")
const WATER := preload("res://materials/canal_water.gdshader")
const Facades = preload("res://scripts/world/district_facades.gd")
const Vegetation = preload("res://scripts/world/district_vegetation.gd")
const Citizen = preload("res://scripts/npc/citizen_npc.gd")
const Outfit = preload("res://scripts/npc/citizen_wardrobe.gd").Outfit
const CITIZEN := preload("res://scenes/npc/citizen_npc.tscn")
const Animal = preload("res://scripts/npc/district_animal.gd")
const BENCH := preload("res://scenes/world/props/wooden_bench.tscn")
const LAMP := preload("res://scenes/world/props/gas_lamp.tscn")

var _stone := Surfaces.make(Color("#aaa095"), Finish.CUT_STONE)
var _sidewalk := Surfaces.make(Color("#a69d90"), Finish.PAVEMENT)
var _soil := Surfaces.make(Color("#847562"), Finish.GRAVEL)
var _gravel := Surfaces.make(Color("#aaa08b"), Finish.GRAVEL)
var _grass := Surfaces.make(Color("#67774b"), Finish.LAWN)
var _brick := Surfaces.brick(Color("#976750"))
var _timber := Surfaces.make(Color("#735646"), Finish.WOOD)
var _iron := G.solid_material(Color("#344a43"))
var _copper := G.solid_material(Color("#526d62"))
var _terracotta := G.solid_material(Color("#945a42"))
var _canvas := G.solid_material(Color("#b6ab8f"))
var _market_red := G.solid_material(Color("#7f5148"))
var _box := BoxMesh.new()


func build(world: Node3D, paving: Material) -> void:
	var quarter := G.group(world, "EastBankQuarter")
	_slab(quarter, "EastQuarterGround", Vector2(147, -5), Vector2(114, 152), -0.052, _soil)
	# Both cross streets own their junction tiles. Side streets butt up at
	# one grade instead of covering those tiles with six intersecting boxes.
	const STREET_Y := 0.006
	_slab(quarter, "CrossStreetContinuation", Vector2(145.5, -27), Vector2(111, 10), STREET_Y, paving)
	_slab(quarter, "SouthQuarterStreet", Vector2(147, 51), Vector2(113, 8), STREET_Y, paving)
	for lane in [["EastQuayLane", 98.0], ["GardenLane", 149.0], ["WorkshopLane", 195.0]]:
		for span: Vector2 in [Vector2(-80, -32), Vector2(-22, 47), Vector2(55, 70)]:
			# The eastern row starts at x=195.075. Keep a metre of flags
			# between the narrow workshop carriageway and its doorsteps.
			var workshop: bool = lane[0] == "WorkshopLane" and span.x < 47
			var width := 3.05 if workshop else 8.0
			var middle := (span.x + span.y) * 0.5
			_slab(quarter, lane[0], Vector2(lane[1] - 4.0 + width * 0.5, middle),
					Vector2(width, span.y - span.x), STREET_Y, paving)
			if workshop:
				# Flare back out at CrossStreetContinuation, keeping its full mouth.
				var north := span.x + 3.0 if span.x == -22 else span.x
				var south := span.y - 3.0 if span.y == -32 else span.y
				_slab(quarter, "WorkshopFootway", Vector2(194.56, (north + south) * 0.5),
						Vector2(1.02, south - north), 0.045, _sidewalk)
	for z in [-33.5, -20.5]:
		_slab(quarter, "WorkshopLane", Vector2(196.525, z), Vector2(4.95, 3), STREET_Y, paving)
	# Paved recesses beside the printing supply shop and watch lodge.
	for span in [Vector2(-80,-60.5), Vector2(-35.5,-35), Vector2(-19,11), Vector2(33,47)]:
		_slab(quarter, "WorkshopFootway", Vector2(197.405, (span.x + span.y) * 0.5),
				Vector2(4.67, span.y - span.x), 0.045, _sidewalk)
	# Keep flagstones along the blocks, never across a side-road mouth.
	for z in [-33.5, -20.5]:
		for span: Vector2 in [Vector2(90.0,94.0), Vector2(102,145), Vector2(153,191), Vector2(199,199.74)]:
			_slab(quarter, "Sidewalk", Vector2((span.x + span.y) * 0.5, z),
					Vector2(span.y - span.x, 3), 0.045, _sidewalk)
	for x in [125.0, 172.0]:
		_slab(quarter, "NorthVerge", Vector2(x, -11.5), Vector2(34, 6), 0.008, _grass)
		_slab(quarter, "SouthStreetWalk", Vector2(x, 56.5), Vector2(34, 3), 0.031, _sidewalk)
	# Complete the two returns along the south street without paving over
	# the side streets. Keep the market and workshop yard entrances clear.
	for span in [Vector2(102,108), Vector2(142,145), Vector2(153,155), Vector2(189,191)]:
		_slab(quarter, "SouthStreetWalk", Vector2((span.x + span.y) * 0.5, 56.5),
				Vector2(span.y - span.x, 3), 0.031, _sidewalk)
	_slab(quarter, "Sidewalk", Vector2(123.5, 46.725), Vector2(43, 0.55), 0.032, _sidewalk)
	_slab(quarter, "Sidewalk", Vector2(173, 46), Vector2(36, 2), 0.045, _sidewalk)
	_slab(quarter, "Sidewalk", Vector2(172, 43.25), Vector2(34, 3.5), 0.045, _sidewalk)
	_slab(quarter, "Sidewalk", Vector2(154, 46.025), Vector2(2, 1.95), 0.045, _sidewalk)
	_slab(quarter, "Sidewalk", Vector2(190, 36), Vector2(2, 18), 0.045, _sidewalk)
	_slab(quarter, "Sidewalk", Vector2(190.5, 7), Vector2(1, 40), 0.045, _sidewalk)
	_slab(quarter, "Sidewalk", Vector2(190, -16), Vector2(2, 6), 0.045, _sidewalk)
	# Retain the planted west corner off the composing house. The three
	# former turf end-caps on the new building/front-walk lots are no longer soil.
	var verge := Rect2(155, 58, 4.5, 11)
	G.graded_surface(quarter, "SouthVerge", verge, Vector2i(10, 22),
			func(point: Vector2) -> float:
				var offset := (point - verge.get_center()) / (verge.size * 0.5)
				return 0.008 + 0.18 * (1.0 - smoothstep(0.0, 1.0, offset.length())),
			_grass)
	_wall(quarter, Vector3(200, 1.15, -56.5), Vector3(0.52, 2.4, 49))
	_wall(quarter, Vector3(200, 1.15, 24.5), Vector3(0.52, 2.4, 93))
	_wall(quarter, Vector3(144.85, 1.15, 70.7), Vector3(110.3, 2.4, 0.52))
	for span in [Vector2(90,93),Vector2(102,145),Vector2(153,190),Vector2(196,200)]:
		_wall(quarter,Vector3((span.x+span.y)*.5,1.15,-80.8),Vector3(span.y-span.x,2.4,.52))

	var court := G.group(quarter, "LindenCourt", Vector3(124, 0, -55))
	var market := G.group(quarter, "EastMarket", Vector3(173, 0, -49))
	var garden := G.group(quarter, "GardenCourt", Vector3(123, 0, 13))
	var workshops := G.group(quarter, "CraftCourtyard", Vector3(172, 0, 14))
	var facades := Facades.new()
	for site in [
		[market, "CoveredMarket", Vector2(0, -21), 0, Vector2(35, 10), 2, Facades.Kind.SHOP, "#d0b894"],
		[workshops, "Printworks", Vector2(0, 23), 180, Vector2(34, 9), 3, Facades.Kind.WAREHOUSE, "#a47965"],
		[quarter, "EastPrintingSupply", Vector2(197.4, -48), -90, Vector2(25.0, 4.65), 4, Facades.Kind.TENEMENT, "#bdb098"],
		[quarter, "EastWatchLodge", Vector2(197.4, 22), -90, Vector2(22, 4.65), 3, Facades.Kind.CIVIC, "#a9b5a2"],
		[workshops, "JoinerWing", Vector2(15, -1), -90, Vector2(28, 6), 2, Facades.Kind.WAREHOUSE, "#bc9981"],
	]:
		facades.add_building(site[0], site[1], site[2], site[3], site[4], site[5], site[6], Color(site[7]))

	# Keep the original trees, benches, fountain and orangery coordinates;
	# stop only the gravel at the inside face of the new range.
	_garden(court, Vector2(28, 24), Rect2(-14, -12, 27.6, 24))
	_garden(garden, Vector2(32, 38), Rect2(-16, -18.9, 32, 37.9))
	_fountain(court, Vector3(0, 0.05, 0))
	_greenhouse(garden, Vector3(-7, 0.05, 10))
	_slab(market, "MarketPassage", Vector2.ZERO, Vector2(35, 32), 0.025, paving)
	_slab(workshops, "WorkshopCourtFloor", Vector2.ZERO, Vector2(29, 42), 0.022, paving)
	for x in [-10.0, 0.0, 10.0]:
		_stall(market, Vector3(x, 0.03, -6.5), x == 0.0)
	for x in [104.0, 140.0, 157.0, 187.0]:
		for z in [-34.6, -19.4]:
			_prop(quarter, LAMP, Vector3(x, 0.046, z))
	_pump(workshops, Vector3(9, 0.025, 5))
	_joinery_bench(workshops, Vector3(10.43, 0.022, -6.5), false)
	_joinery_bench(workshops, Vector3(10.43, 0.022, 1.8), true)
	for x in [-10.0, -6.5, 6.0]:
		_crates(workshops, Vector3(x, 0.023, 15))
	_sign(court, "ЛИПОВЫЙ ДВОРЪ", Vector3(0, 3.04, -17.48))
	_sign(garden, "САДЪ И ОРАНЖЕРЕЯ", Vector3(0, 3.04, 27.68), PI)
	var market_sign: Label3D = market.get_node("CoveredMarket/HandPaintedSign")
	market_sign.text = "ВОСТОЧНЫЕ РЯДЫ"
	market_sign.font = Period.typeface()
	market_sign.font_size = 57
	market_sign.position.y += 0.29
	var market_board: Node3D = market.get_node("CoveredMarket/Signboard")
	market_board.position.y += 0.29
	_sign(workshops, "ПЕЧАТНЯ И МАСТЕРСКІЯ", Vector3(0, 3.04, 18.10), PI)
	if not Engine.is_editor_hint():
		_populate(quarter)


func _wall(parent: Node3D, at: Vector3, size: Vector3) -> void:
	G.box(parent, "BoundaryMasonry", at, size, _brick, true)
	G.box(parent, "StoneCoping", at + Vector3.UP * 1.22, Vector3(size.x + 0.13, 0.16, size.z + 0.13), _stone)


func _slab(parent: Node3D, title: String, at: Vector2, size: Vector2, height: float, surface: Material) -> void:
	if Relief.build(parent, title, Rect2(at - size * 0.5, size), height, surface):
		return
	G.box(parent, title, Vector3(at.x, height - 0.12, at.y), Vector3(size.x, 0.24, size.y), surface, true)


func _garden(parent: Node3D, size: Vector2, gravel: Rect2) -> void:
	_slab(parent, "GravelGarden", gravel.get_center(), gravel.size, 0.025, _gravel)
	for side in [-1, 1]:
		for z in [-7.2, 6.7]:
			var x: float = side * size.x * 0.32
			var elevation := Relief.lawn(parent, "Lawn", Vector2(x, z), Vector2(6.6, 6.0), 0.075, _grass)
			var tree_y: float = elevation.call(Vector2(x + side, z))
			Vegetation.tree(parent, Vector3(x + side, tree_y, z), 5.9, Vector3(0.54, 2.55, 0.54))
			for offset in [-1.6, 1.6]:
				var shrub_y: float = elevation.call(Vector2(x - side, z + offset))
				Vegetation.shrub(parent, Vector3(x - side, shrub_y, z + offset), 0.85)
		_prop(parent, BENCH, Vector3(side * 5.5, 0.025, -1.5), side * PI * 0.5)
		_prop(parent, LAMP, Vector3(side * 6.2, 0.025, -4.1))


func _fountain(parent: Node3D, at: Vector3) -> void:
	var fountain := G.group(parent, "GraniteFountain", at)
	_column(fountain, "GraniteBasin", Vector3.UP * 0.18, 2.2, 2.3, 0.36, _stone)
	G.collider(fountain, "BasinCollision", Vector3.UP * 0.27, Vector3(3.43, 0.58, 3.43))
	var water := ShaderMaterial.new()
	water.shader = WATER
	water.set_shader_parameter(&"basin_center", Vector3(at.x + parent.position.x, at.z + parent.position.z, 1.0))
	_column(fountain, "WaterSurface", Vector3.UP * 0.39, 1.95, 1.95, 0.02, water)
	var jet := GPUParticles3D.new()
	jet.name = "FountainJet"
	jet.position.y = 1.53
	jet.amount = 58
	jet.lifetime = 0.9
	jet.visibility_aabb = AABB(Vector3(-2, -1.6, -2), Vector3(4, 2.7, 4))
	jet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var motion := ParticleProcessMaterial.new()
	motion.direction = Vector3.UP
	motion.spread = 24.0
	motion.initial_velocity_min = 1.4
	motion.initial_velocity_max = 2.45
	motion.gravity = Vector3.DOWN * 8.2
	jet.process_material = motion
	var drop := SphereMesh.new()
	drop.radius = 0.018
	drop.height = 0.045
	drop.radial_segments = 5
	drop.rings = 2
	var drop_material := G.solid_material(Color(0.63, 0.74, 0.74, 0.66))
	drop_material.roughness = 0.19
	drop_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	drop.material = drop_material
	jet.draw_pass_1 = drop
	fountain.add_child(jet)
	var rim := TorusMesh.new()
	rim.inner_radius = 1.95
	rim.outer_radius = 2.2
	G.mesh_part(fountain, "BasinRim", Vector3.UP * 0.43, rim, _stone)
	_column(fountain, "Pedestal", Vector3.UP * 0.86, 0.24, 0.47, 1.05, _stone)
	_column(fountain, "UpperBowl", Vector3.UP * 1.46, 0.66, 0.25, 0.24, _stone)
	_column(fountain, "BronzeFinial", Vector3.UP * 1.75, 0.04, 0.13, 0.42, _iron)


func _greenhouse(parent: Node3D, at: Vector3) -> void:
	var house := G.group(parent, "IronAndGlassGreenhouse", at)
	G.box(house, "GreenhouseMasonry", Vector3.UP * 0.24, Vector3(8.8, 0.48, 5.1), _brick, true)
	var glazing := G.solid_material(Color(0.57, 0.69, 0.63, 0.29))
	glazing.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glazing.roughness = 0.26
	glazing.cull_mode = BaseMaterial3D.CULL_DISABLED
	var roof := SurfaceTool.new()
	roof.begin(Mesh.PRIMITIVE_TRIANGLES)
	for z in [-2.57, 2.57]:
		var left := Vector3(-4.46, 2.30, z)
		var right := Vector3(4.46, 2.30, z)
		var ridge_left := Vector3(-4.46, 3.77, 0)
		var ridge_right := Vector3(4.46, 3.77, 0)
		for point in [left, right, ridge_right, left, ridge_right, ridge_left]:
			roof.add_vertex(point)
	for x in [-4.46, 4.46]:
		for point in [Vector3(x, 2.30, -2.57), Vector3(x, 3.77, 0), Vector3(x, 2.30, 2.57)]:
			roof.add_vertex(point)
	roof.generate_normals()
	G.mesh_part(house, "GlassRoof", Vector3.ZERO, roof.commit(), glazing).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	G.box(house, "CopperRidge", Vector3(0, 3.77, 0), Vector3(9.03, 0.095, 0.15), _copper)
	var frame: Array[Transform3D] = []
	for z in [-2.5, 2.5]:
		G.box(house, "GlassWall", Vector3(0, 1.35, z), Vector3(8.7, 1.85, 0.06), glazing, true).cast_shadow = 0
		for y in [0.52, 1.39, 2.30]:
			frame.append(G.box_transform(Vector3(0, y, z), Vector3(8.9, 0.065, 0.12)))
		for i in 9:
			var x := i * 1.09 - 4.36
			frame.append(G.box_transform(Vector3(x, 1.4, z), Vector3(0.068, 1.95, 0.13)))
			var a := Vector3(x, 2.30, z)
			var b := Vector3(x, 3.77, 0)
			frame.append(Transform3D(Basis.looking_at(b - a), (a + b) * 0.5) *
					G.box_transform(Vector3.ZERO, Vector3(0.054, 0.06, a.distance_to(b))))
	for x in [-4.33, 4.33]:
		G.box(house, "GlassEnd", Vector3(x, 1.39, 0), Vector3(0.065, 1.86, 5.0), glazing, true).cast_shadow = 0
		for index in 6:
			frame.append(G.box_transform(Vector3(x, 1.4, index - 2.5), Vector3(0.12, 1.94, 0.07)))
	for z in [-1.25, 1.25]:
		frame.append(G.box_transform(Vector3(0, 3.04, z), Vector3(8.9, 0.056, 0.058)))
	G.batch(house, "CastIronGlazingBars", _box, _iron, frame)
	for z in [-1.21, 1.21]:
		G.box(house, "PottingBench", Vector3(0, 0.96, z), Vector3(6.6, 0.09, 0.69), _timber)
		for x in [-2.75, -0.9, 0.9, 2.75]:
			G.box(house, "BenchLeg", Vector3(x, 0.73, z), Vector3(0.09, 0.55, 0.5), _timber)
			_column(house, "TerracottaPot", Vector3(x, 1.07, z), 0.20, 0.13, 0.24, _terracotta)
			Vegetation.shrub(house, Vector3(x, 1.17, z), 0.45 + absf(x) * 0.12)


func _stall(parent: Node3D, at: Vector3, green: bool) -> void:
	var stall := G.group(parent, "MarketKiosk", at)
	G.box(stall, "Counter", Vector3(0, 0.58, 0.55), Vector3(3.9, 1.16, 0.83), _timber, true)
	G.box(stall, "CounterTop", Vector3(0, 1.19, 0.55), Vector3(4.05, 0.12, 1.0), _timber)
	var battens: Array[Transform3D] = []
	for x in [-1.84, -0.61, 0.61, 1.84]:
		battens.append(G.box_transform(Vector3(x, 0.62, 0.981), Vector3(0.095, 0.89, 0.036)))
	for y in [0.18, 1.06]:
		battens.append(G.box_transform(Vector3(0, y, 0.98), Vector3(3.83, 0.105, 0.044)))
	G.batch(stall, "CounterJoinery", _box, _timber, battens)
	for x in [-1.88, 1.88]:
		for z in [-0.88, 0.88]:
			G.box(stall, "Post", Vector3(x, 1.36, z), Vector3(0.12, 2.72, 0.12), _timber)
	G.box(stall, "CanvasRail", Vector3(0, 2.53, 1.08), Vector3(4.32, 0.07, 0.065), _timber)
	var pale: Array[Transform3D] = []
	var dyed: Array[Transform3D] = []
	for index in 13:
		var x := (index - 6) * 0.33
		var stripe := pale if index % 2 == 0 else dyed
		var middle := Vector3(x, 2.78, 0)
		var rear := Vector3(x, 2.70, -1.11)
		var front := Vector3(x, 2.53, 1.11)
		for edge in [rear, front]:
			stripe.append(Transform3D(Basis.looking_at(edge - middle), (edge + middle) * 0.5) *
					G.box_transform(Vector3.ZERO, Vector3(0.332, 0.036, edge.distance_to(middle) + 0.006)))
		stripe.append(G.box_transform(Vector3(x, 2.43, 1.108), Vector3(0.327, 0.185, 0.029)))
	G.batch(stall, "CanvasNaturalStripes", _box, _canvas, pale)
	G.batch(stall, "CanvasDyedStripes", _box, _iron if green else _market_red, dyed)
	_market_produce(stall, green)


func _market_produce(stall: Node3D, green: bool) -> void:
	var produce := SphereMesh.new()
	produce.radius = 0.5
	produce.height = 1.0
	produce.radial_segments = 7
	produce.rings = 4
	var goods: Array[Transform3D] = []
	var accent: Array[Transform3D] = []
	for x in [-1.37, -0.46, 0.46, 1.37]:
		var tray := G.group(stall, "MarketTray", Vector3(x, 1.28, 0.52))
		G.box(tray, "TrayBottom", Vector3.ZERO, Vector3(0.76, 0.067, 0.51), _timber)
		for side in [-1.0, 1.0]:
			G.box(tray, "TrayEdge", Vector3(0, 0.065, side * 0.246), Vector3(0.78, 0.135, 0.027), _timber)
			G.box(tray, "TrayEdge", Vector3(side * 0.368, 0.065, 0), Vector3(0.028, 0.13, 0.49), _timber)
		for i in 10:
			var position := tray.position + Vector3((i % 5 - 2) * 0.127, 0.112 + (i % 3) * 0.018,
					-0.123 + floorf(i / 5.0) * 0.23 + sin(i * 3.1) * 0.045)
			var size := Vector3(0.15, 0.13, 0.16) if green else Vector3(0.12, 0.12, 0.13)
			var batch := goods if i % 4 != 2 else accent
			batch.append(G.box_transform(position, size))
	G.batch(stall, "Produce", produce, G.solid_material(Color("#627348") if green else Color("#924737")), goods)
	G.batch(stall, "ProduceHighlights", produce, G.solid_material(Color("#87965d") if green else Color("#b67546")), accent)


func _pump(parent: Node3D, at: Vector3) -> void:
	var pump := G.group(parent, "CastIronPump", at)
	_column(pump, "PumpPlinth", Vector3.UP * 0.11, 0.39, 0.45, 0.22, _stone)
	_column(pump, "PumpBody", Vector3.UP * 0.82, 0.15, 0.19, 1.32, _iron)
	_column(pump, "CastFinial", Vector3.UP * 1.52, 0.075, 0.19, 0.18, _iron)
	G.box(pump, "Spout", Vector3(0, 1.05, 0.24), Vector3(0.15, 0.12, 0.47), _iron)
	G.box(pump, "Lever", Vector3(0, 1.27, -0.35), Vector3(0.07, 0.08, 0.64), _iron).rotation.x = -0.45
	G.box(pump, "StoneTrough", Vector3(0, 0.16, 0.65), Vector3(0.75, 0.32, 0.69), _stone, true)


func _joinery_bench(parent: Node3D, at: Vector3, has_stock: bool) -> void:
	var bench := G.group(parent, "JoinerWorkbench", at)
	bench.rotation.y = -PI * 0.5
	var timber: Array[Transform3D] = []
	for x in [-0.73, 0.73]:
		for z in [-0.29, 0.29]:
			timber.append(G.box_transform(Vector3(x, 0.40, z), Vector3(0.13, 0.80, 0.13)))
		timber.append(G.box_transform(Vector3(x, 0.27, 0), Vector3(0.11, 0.11, 0.66)))
	timber.append(G.box_transform(Vector3(0, 0.27, 0.25), Vector3(1.48, 0.096, 0.10)))
	timber.append(G.box_transform(Vector3(0, 0.85, 0), Vector3(1.81, 0.10, 0.77)))
	timber.append(G.box_transform(Vector3(0.61, 0.95, 0.40), Vector3(0.31, 0.10, 0.17)))
	G.batch(bench, "OakWorkbench", _box, _timber, timber)
	G.box(bench, "ViseScrew", Vector3(0.61, 0.87, 0.49), Vector3(0.05, 0.05, 0.23), _iron)
	G.box(bench, "ViseHandle", Vector3(0.61, 0.87, 0.60), Vector3(0.035, 0.24, 0.04), _iron)
	if has_stock:
		for i in 3:
			G.box(bench, "PlanedBoard", Vector3(-0.15, 0.926, -0.25 + 0.17 * i),
					Vector3(1.18 - 0.16 * i, 0.052, 0.137), _timber)
	else:
		G.box(bench, "PlaneBody", Vector3(-0.23, 0.94, 0.02), Vector3(0.35, 0.08, 0.114), _timber)
		G.box(bench, "PlaneIron", Vector3(-0.21, 0.98, 0.02), Vector3(0.04, 0.11, 0.088), _iron).rotation.z = 0.45
	G.collider(bench, "WorkbenchCollision", Vector3(0, 0.51, 0.07), Vector3(1.81, 1.02, 0.92))


func _crates(parent: Node3D, at: Vector3) -> void:
	for offset in [Vector3.ZERO, Vector3(0.8, 0, 0.12), Vector3(0.08, 0.66, 0)]:
		var crate := G.box(parent, "PackingCrate", at + offset + Vector3.UP * 0.33, Vector3(0.71, 0.66, 0.67), _timber, true)
		for x in [-0.26, 0.26]:
			G.box(crate, "CrateBatten", Vector3(x, 0, 0.34), Vector3(0.07, 0.65, 0.04), _timber)


func _column(parent: Node3D, label: String, at: Vector3, top: float, base: float, height: float, material: Material) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = base
	mesh.height = height
	mesh.radial_segments = 24
	G.mesh_part(parent, label, at, mesh, material)


func _prop(parent: Node3D, scene: PackedScene, at: Vector3, yaw := 0.0) -> void:
	var prop := scene.instantiate() as Node3D
	prop.position = at
	prop.rotation.y = yaw
	parent.add_child(prop, true)


func _sign(parent: Node3D, title: String, at: Vector3, yaw := 0.0) -> void:
	var sign := Label3D.new()
	var board := G.group(parent, "PaintedShopSign", at)
	board.rotation.y = yaw
	var width := title.length() * 0.19 + 0.42
	G.box(board, "SignBoard", Vector3(0, 0, -0.025), Vector3(width, 0.41, 0.075), _timber)
	G.box(board, "PaintedPanel", Vector3(0, 0, 0.024), Vector3(width - 0.10, 0.31, 0.025), _iron)
	sign.text = title
	sign.font = Period.typeface()
	sign.font_size = 62
	sign.pixel_size = 0.0044
	sign.modulate = Color("#e8d1a2")
	sign.outline_size = 0
	sign.position.z = 0.05
	board.add_child(sign)


func _populate(quarter: Node3D) -> void:
	var circuits := [
		[Vector2(101,-28), Vector2(120,-28), Vector2(141,-28)],
		[Vector2(150,-37), Vector2(150,-48), Vector2(150,-66)],
		[Vector2(119.5,-64.5), Vector2(119.5,-55.0), Vector2(120,-46.5)],
		[Vector2(142,-39), Vector2(142,-52), Vector2(142,-67)],
		[Vector2(157,-51), Vector2(165,-51), Vector2(181,-51)],
		[Vector2(184,-49), Vector2(185,-43), Vector2(177,-39)],
		[Vector2(165,-61), Vector2(176,-61), Vector2(184,-61)],
		[Vector2(150,-10), Vector2(150,10), Vector2(150,35)],
		[Vector2(124,4), Vector2(126,14), Vector2(124,29)],
		[Vector2(142,-7), Vector2(142,6), Vector2(142,31)],
		[Vector2(167,-3), Vector2(170,8), Vector2(173,26)],
		[Vector2(158,24), Vector2(159,12), Vector2(159,0)],
		[Vector2(121,50), Vector2(146,50), Vector2(166,50)],
		[Vector2(194,28), Vector2(194,5), Vector2(194,-14)],
	]
	var wardrobe := [Outfit.WORKER, Outfit.CLERK, Outfit.TOWNSWOMAN, Outfit.ELDER, Outfit.VENDOR, Outfit.MERCHANT]
	for i in circuits.size():
		var route := Path3D.new()
		route.curve = Curve3D.new()
		for point: Vector2 in circuits[i]:
			route.curve.add_point(Vector3(point.x, 0, point.y))
		quarter.add_child(route)
		var citizen: Citizen = CITIZEN.instantiate()
		citizen.name = "EastBankResident%d" % (i + 1)
		citizen.position = route.curve.get_point_position(0) + Vector3.UP * 0.15
		citizen.route = route
		citizen.outfit = wardrobe[i % wardrobe.size()]
		if i == 13:
			citizen.outfit = Outfit.PATROLMAN
			citizen.citizen_type = Citizen.CitizenType.SOLDIER
		citizen.variation_seed = i + 221
		citizen.activity_radius = 100.0
		citizen.crowd_lod = true
		quarter.add_child(citizen)

	var origins := [Vector2(131,-63), Vector2(116,-58), Vector2(163,-40),
			Vector2(183,-59), Vector2(132,17), Vector2(123,26), Vector2(172,10), Vector2(178,27)]
	var coats := ["#a6764e", "#6a594e", "#ba9669", "#564846", "#524847", "#bf8d55", "#887e78", "#5a4331"]
	for i in origins.size():
		var animal := Animal.new()
		animal.name = "EastBankAnimal%d" % (i + 1)
		var point: Vector2 = origins[i]
		animal.configure(Vector3(point.x, 0.05, point.y), i % 2 == 0, Color(coats[i]), Color("#e3c9a8"), 3.8, i + 630)
		quarter.add_child(animal)
