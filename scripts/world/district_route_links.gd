@tool
extends RefCounted

const Vegetation = preload("res://scripts/world/district_vegetation.gd")
const Surfaces = preload("res://scripts/world/district_surfaces.gd")
const Geometry = preload("res://scripts/world/district_geometry.gd")
const BENCH := preload("res://scenes/world/props/wooden_bench.tscn")
const LAMP := preload("res://scenes/world/props/gas_lamp.tscn")
const FOOTBRIDGE_Z := 40.0
const FOOTBRIDGE_HALF_WIDTH := 1.55
const SOUTH_BRIDGE_Z := 68.0
const SOUTH_BRIDGE_HALF_WIDTH := 3.25
const SOUTH_BRIDGE_WEST_X := 43.0
const SOUTH_BRIDGE_LENGTH := 25.0
const SOUTH_BRIDGE_SEGMENTS := 50
const SOUTH_BRIDGE_RISE := 1.30
const SOUTH_BRIDGE_BASE := 0.043
const WATER_STEPS_Z := -27.0
const WATER_STEPS_HALF_WIDTH := 1.8
const STAIR_BOLLARD_OFFSET := 0.66
const CROSSWALK_Z := 24.0

var granite := Geometry.solid_material(Color("#9a9284"))
var iron := Geometry.solid_material(Color("#494742"))
var wood := Geometry.solid_material(Color("#786550"))
var inlay := Surfaces.make(Color("#a79d8a"), Surfaces.Finish.QUAY_STONE)
var unit_box := BoxMesh.new()


func build(world: Node3D, paving: Material, stone: Material) -> void:
	var routes := Geometry.group(world, "QuayAndCourtyardRoutes")
	_promenade(routes, paving, stone)
	_water_steps(routes)
	_courtyard_walk(routes, stone)
	_bridges(routes, paving)
	_southern_loop(routes, paving)


func _promenade(parent: Node3D, paving: Material, stone: Material) -> void:
	var quay := Geometry.group(parent, "NevaPromenade")
	_slab(quay, "BridgeFootwayConnection", Rect2(-90.90, -204.0, 4.8, 4.9), 0.043, stone)
	_slab(quay, "IsaacEmbankmentFootway", Rect2(-91.42, -201.0, 2.55, 106.9), 0.081, stone)
	_slab(quay, "SouthernEmbankmentFootway", Rect2(-89.4, -98.5, 2.9, 188.5), 0.056, stone)
	_slab(quay, "SouthernEmbankmentRoad", Rect2(-86.5, -93.5, 8, 182.5), 0.025, paving)
	# Flush openings line up with the cross street, the courtyard arch and the workshop lane.
	for span: Vector2 in [Vector2(-87.5, -68), Vector2(-62, -32), Vector2(-22, -0.5),
			Vector2(2.57, 18), Vector2(24, 55), Vector2(62, 70.2), Vector2(73.8, 86)]:
		_slab(quay, "InlandFootway", Rect2(-78.5, span.x, 1.1, span.y - span.x), 0.056, stone)
	_slab(quay, "PalaceGardenExit", Rect2(-89.37, -234.56, 49.37, 2.3), 0.057, stone)
	_slab(quay, "PalaceQuayFootway", Rect2(-89.34, -252.0, 1.95, 25.3), 0.054, stone)
	for z in [-82.0, -55.0, -14.0, 21.0, 49.0]:
		_prop(quay, LAMP, Vector3(-89.05, 0.056, z), 0.0)
	for z in [-73.0, -46.0, 36.0]:
		_prop(quay, BENCH, Vector3(-88.82, 0.056, z), -90.0)
	for z in [-83.0, -58.0, -21.0, -7.0, 38.0, 54.0]:
		_slab(quay, "QuayPlantingBed", Rect2(-89.26, z - 0.77, 0.65, 1.54), 0.09, granite)
		Vegetation.shrub(quay, Vector3(-88.935, 0.09, z), 0.58)


func _water_steps(parent: Node3D) -> void:
	var stairs := Geometry.group(parent, "NevaWaterSteps", Vector3(0, 0, WATER_STEPS_Z))
	var upper := Vector3(-90.74, 0.056, 0)
	var lower := Vector3(-95.5, -1.88, 0)
	var width := WATER_STEPS_HALF_WIDTH * 2.0
	_slab(stairs, "UpperLanding", Rect2(upper.x, -width * 0.5, 3.7, width), upper.y, granite)
	_slab(stairs, "LowerLanding", Rect2(-97.55, -width * 0.5, 2.1, width), lower.y, granite)
	for i in 12:
		var step_back := upper.lerp(lower, float(i) / 12.0)
		var step_front := upper.lerp(lower, float(i + 1) / 12.0)
		Geometry.box(stairs, "GraniteTread", Vector3((step_back.x + step_front.x) * 0.5,
				step_front.y - 0.17, 0), Vector3(step_back.x - step_front.x + 0.02, 0.34, width), granite)
	# A continuous walking surface follows the stone risers.
	var slope := Geometry.group(stairs, "StairCollision", (upper + lower) * 0.5)
	slope.rotation.z = atan2(upper.y - lower.y, upper.x - lower.x)
	Geometry.collider(slope, "StairRamp", Vector3(0, -0.07, 0),
			Vector3(upper.distance_to(lower) + 0.04, 0.14, width))
	for side in [-1.0, 1.0]:
		Geometry.box(stairs, "StairBollard", Vector3(-89.5, 0.56, side * STAIR_BOLLARD_OFFSET),
				Vector3(0.23, 1.03, 0.23), iron, true)
		var offset := Vector3(0, 0, side * width * 0.5)
		_guard(stairs, upper + offset, lower + offset)
		_guard(stairs, lower + offset, Vector3(-97.57, lower.y, offset.z))
		_guard(stairs, upper + offset, Vector3(-89.65, upper.y, offset.z))
	_guard(stairs, Vector3(-97.57, lower.y, -width * 0.5),
			Vector3(-97.57, lower.y, width * 0.5))


func _courtyard_walk(parent: Node3D, stone: Material) -> void:
	var paths := Geometry.group(parent, "CourtyardWalkToCanal")
	_crossing(paths, "QuayArchCrossing", -82.5, 1.295, 0.025)
	_slab(paths, "QuayArchApproach", Rect2(-78.5, 0.02, 18, 2.55), 0.06, stone)
	_slab(paths, "MerchantArchFloor", Rect2(-54, 7.22, 11.4, 2.55), 0.061, stone)
	_slab(paths, "CourtyardExitWalk", Rect2(-43.8, 24.0, 11.8, 1.0), 0.07, stone)
	_slab(paths, "CourtyardExitWalk", Rect2(-26, 24.0, 19, 1.0), 0.07, stone)
	_slab(paths, "WestCrossingApproach", Rect2(-7.3, 22.92, 3.3, 2.08), 0.071, stone)
	_slab(paths, "EastCrossingApproach", Rect2(4, 22.65, 22.1, 2.45), 0.071, stone)
	_slab(paths, "CanalGardenWalk", Rect2(23.55, 23.8, 2.55, 17.45), 0.065, stone)
	_slab(paths, "WestFootbridgeApproach", Rect2(24, 38.8, 17.34, 2.5), 0.112, stone)
	_footpath_ramp(paths, "GardenApproachRamp", Vector2(41.34, 43.1), Vector2(0.112, 0.026), stone)
	_slab(paths, "WestFootbridgeQuay", Rect2(43.1, 38.8, 3.22, 2.5), 0.026, stone)
	_footpath_ramp(paths, "FootbridgeApproachRamp", Vector2(46.32, 47.2), Vector2(0.026, 0.127), stone)
	_footpath_ramp(paths, "EastFootbridgeRamp", Vector2(62.8, 64.3), Vector2(0.127, 0.044), stone)
	_slab(paths, "EastFootbridgeApproach", Rect2(64.3, 38.8, 3.75, 2.5), 0.044, stone)
	_crossing(paths, "CrossingSetts", 0.0, CROSSWALK_Z, 0.0)


func _crossing(paths: Node3D, label: String, x: float, z: float, grade: float) -> void:
	# Two inset courses of wettable granite frame the foot route. Snap to
	# the stone joint grid; no modern painted bars, raised kerb or extra body.
	const COURSE := 0.43
	for side: int in [-1, 1]:
		var row := (floorf((z + side * 1.05) / COURSE) + 0.5) * COURSE
		Geometry.box(paths, label, Vector3(x, grade + 0.001, row),
				Vector3(8, 0.002, COURSE), inlay)


func _footpath_ramp(parent: Node3D, label: String, run: Vector2, height: Vector2, material: Material) -> void:
	Geometry.graded_surface(parent, label, Rect2(run.x, 38.8, run.y - run.x, 2.5),
			Vector2i.ONE, func(point: Vector2) -> float:
				return lerpf(height.x, height.y, inverse_lerp(run.x, run.y, point.x)),
			material)


func _bridges(parent: Node3D, paving: Material) -> void:
	var foot := Geometry.group(parent, "CanalFootbridge")
	var foot_width := FOOTBRIDGE_HALF_WIDTH * 2.0
	_slab(foot, "GraniteSpringing", Rect2(47.7, FOOTBRIDGE_Z - foot_width * 0.5, 14.6, foot_width),
			0.10, granite, 0.52)
	_slab(foot, "TimberDeck", Rect2(47.2, FOOTBRIDGE_Z - foot_width * 0.5, 15.6, foot_width),
			0.127, wood)
	var planks: Array[Transform3D] = []
	for i in 63:
		planks.append(Geometry.box_transform(Vector3(47.34 + 0.247 * i, 0.153, FOOTBRIDGE_Z),
				Vector3(0.235, 0.054, foot_width - 0.10)))
	Geometry.batch(foot, "DeckPlanks", unit_box, wood, planks)
	for side in [-1.0, 1.0]:
		var z: float = FOOTBRIDGE_Z + side * (FOOTBRIDGE_HALF_WIDTH - 0.10)
		_guard(foot, Vector3(47.35, 0.17, z), Vector3(62.65, 0.17, z))
		for x in [47.12, 62.88]:
			Geometry.box(foot, "PedestrianBollard", Vector3(x, 0.48, FOOTBRIDGE_Z + side * 0.63),
					Vector3(0.19, 0.76, 0.19), iron, true)

	var road := Geometry.group(parent, "SouthernCanalBridge")
	var road_width := SOUTH_BRIDGE_HALF_WIDTH * 2.0
	_slab(road, "GraniteAbutments", Rect2(47.8, SOUTH_BRIDGE_Z - road_width * 0.5, 14.4, road_width),
			0.021, granite, 1.01)
	Geometry.graded_surface(road, "Carriageway",
			Rect2(SOUTH_BRIDGE_WEST_X, SOUTH_BRIDGE_Z - road_width * 0.5, SOUTH_BRIDGE_LENGTH, road_width), Vector2i(SOUTH_BRIDGE_SEGMENTS, 1),
			func(point: Vector2) -> float: return south_bridge_height(point.x), paving, granite, 0.02)
	road.get_node("CarriagewayCollision").add_to_group(&"wheel_supported_bridge")
	for side in [-1.0, 1.0]:
		var z: float = SOUTH_BRIDGE_Z + side * (SOUTH_BRIDGE_HALF_WIDTH - 0.17)
		for i in 6:
			var start := lerpf(47.5, 62.5, float(i) / 6.0)
			var end := start + 2.5
			_guard(road, Vector3(start, south_bridge_height(start), z),
					Vector3(end, south_bridge_height(end), z), i == 5)


static func south_bridge_height(x: float) -> float:
	var t := clampf((x - SOUTH_BRIDGE_WEST_X) / SOUTH_BRIDGE_LENGTH, 0.0, 1.0)
	return SOUTH_BRIDGE_BASE + SOUTH_BRIDGE_RISE * pow(sin(PI * t), 2.0)


static func south_bridge_grade(x: float) -> float:
	var t := clampf((x - SOUTH_BRIDGE_WEST_X) / SOUTH_BRIDGE_LENGTH, 0.0, 1.0)
	return SOUTH_BRIDGE_RISE * PI / SOUTH_BRIDGE_LENGTH * sin(TAU * t)


func _southern_loop(parent: Node3D, paving: Material) -> void:
	var road := Geometry.group(parent, "SouthernDriveLoop")
	# From the district axis to the bridge, the pavement rises by just 4.3 cm.
	# Make that change over a real run, not the vertical end of a slab.
	Geometry.graded_surface(road, "SouthCrossStreetWest", Rect2(4, 64.9, 1.5, 6.2), Vector2i.ONE,
			func(p: Vector2) -> float: return 0.043 * clampf((p.x - 4.0) / 1.5, 0.0, 1.0), paving)
	_slab(road, "SouthCrossStreetWest", Rect2(5.5, 64.9, 37.5, 6.2), 0.043, paving)
	_slab(road, "SouthCrossStreetEast", Rect2(68, 64.9, 6.2, 6.2), 0.043, paving)
	_slab(road, "EastBankCarriageway", Rect2(68.05, 6.0, 6.1, 58.9), 0.043, paving)
	Geometry.graded_surface(road, "UpperBridgeLink", Rect2(63.25, -22, 6, 1.5), Vector2i.ONE,
			func(p: Vector2) -> float: return 0.043 * clampf((p.y + 22.0) / 1.5, 0.0, 1.0), paving)
	_slab(road, "UpperBridgeLink", Rect2(63.25, -20.5, 6.0, 19.3), 0.043, paving)
	_slab(road, "EastBankBend", Rect2(63.25, -1.2, 10.9, 7.2), 0.043, paving)


func _guard(parent: Node3D, a: Vector3, b: Vector3, include_end := true) -> void:
	var span := b - a
	var guard := Geometry.group(parent, "IronGuard", (a + b) * 0.5)
	guard.rotation.y = atan2(-span.z, span.x)
	guard.rotation.z = atan2(span.y, Vector2(span.x, span.z).length())
	for y in [0.42, 0.97]:
		Geometry.box(guard, "Rail", Vector3.UP * y, Vector3(span.length(), 0.067, 0.074), iron)
	var posts: Array[Transform3D] = []
	var intervals := ceili(span.length() / 1.15)
	for i in intervals + int(include_end):
		var x := (float(i) / intervals - 0.5) * span.length()
		posts.append(Geometry.box_transform(Vector3(x, 0.51, 0), Vector3(0.09, 1.06, 0.09)))
	Geometry.batch(guard, "Uprights", unit_box, iron, posts)
	Geometry.collider(guard, "GuardCollision", Vector3.UP * 0.52, Vector3(span.length(), 1.08, 0.13))


func _slab(parent: Node3D, label: String, footprint: Rect2, top: float, material: Material,
		depth := 0.13) -> void:
	var center := footprint.get_center()
	Geometry.box(parent, label, Vector3(center.x, top - depth * 0.5, center.y),
			Vector3(footprint.size.x, depth, footprint.size.y), material, true)


func _prop(parent: Node3D, scene: PackedScene, at: Vector3, yaw: float) -> void:
	var prop := scene.instantiate() as Node3D
	prop.position = at
	prop.rotation_degrees.y = yaw
	parent.add_child(prop, true)
