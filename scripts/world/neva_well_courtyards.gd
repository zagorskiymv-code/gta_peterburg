@tool
extends RefCounted

const Cadastre := preload("res://scripts/world/cadastral_blocks.gd")
const Geometry = preload("res://scripts/world/district_geometry.gd")
const Facades = preload("res://scripts/world/district_facades.gd")
const Courtyards = preload("res://scripts/world/petersburg_courtyards.gd")
const LAMP := preload("res://scenes/world/props/gas_lamp.tscn")
const ARCH_HALF_SPAN := 3.19


func build(parent: Node3D, paving: Material, stone: Material) -> void:
	var district := Geometry.group(parent, "NevaWellCourtyards")
	var facades := Facades.new()
	var arches := Courtyards.new()
	for span: Vector2 in [Vector2(-87.5, -68), Vector2(-62, -32), Vector2(-22, -0.5),
			Vector2(3.1, 18), Vector2(24, 55), Vector2(62, 70.2), Vector2(73.8, 86)]:
		Geometry.box(district, "InlandFootway", Vector3(-61.35, -0.044, (span.x + span.y) * 0.5),
				Vector3(1.7, 0.2, span.y - span.x), stone, true)
	# Paired contours run clockwise in plan, from the north-west corner.
	_court(district, facades, arches, "IsaacSquareCourt", -87.0,
			PackedVector2Array([Vector2(0, 0), Vector2(15, 0), Vector2(15, 18.5), Vector2(0, 18.5)]),
			PackedVector2Array([Vector2(4, 5), Vector2(11, 5), Vector2(11, 12), Vector2(4, 12)]),
			{1: 8.5}, 4, Color("#c4b598"), paving)
	_court(district, facades, arches, "MarketTrapezoidCourt", -61.5,
			PackedVector2Array([Vector2(0, 0), Vector2(14, 2), Vector2(15, 28), Vector2(0, 28)]),
			PackedVector2Array([Vector2(4, 5), Vector2(9, 6), Vector2(11, 23), Vector2(4, 23)]),
			{3: 14.0}, 3, Color("#c19a84"), paving)
	_court(district, facades, arches, "NevaHexagonalCourt", -21,
			PackedVector2Array([Vector2(0, 0), Vector2(11, 0), Vector2(15, 5),
				Vector2(15, 38), Vector2(4, 38), Vector2(0, 34)]),
			PackedVector2Array([Vector2(4, 5), Vector2(8, 5), Vector2(11, 10),
				Vector2(11, 33), Vector2(7, 33), Vector2(4, 29)]),
			{2: 22.3, 5: 22.3}, 4, Color("#adb8a4"), paving)
	_court(district, facades, arches, "MerchantPentagonalCourt", 24.5,
			PackedVector2Array([Vector2(0, 0), Vector2(15, 0), Vector2(15, 25),
				Vector2(10, 30), Vector2(0, 30)]),
			PackedVector2Array([Vector2(4, 4), Vector2(11, 4), Vector2(11, 22),
				Vector2(8, 25), Vector2(4, 25)]),
			{1: 8.15}, 3, Color("#d0b38b"), paving)
	_court(district, facades, arches, "WorkshopOctagonalCourt", 62.5,
			PackedVector2Array([Vector2(2, 0), Vector2(13, 0), Vector2(15, 2), Vector2(15, 20),
				Vector2(13, 23), Vector2(2, 23), Vector2(0, 20), Vector2(0, 2)]),
			PackedVector2Array([Vector2(5, 4), Vector2(9, 4), Vector2(11, 6), Vector2(11, 17),
				Vector2(9, 19), Vector2(5, 19), Vector2(4, 17), Vector2(4, 6)]),
			{2: 9.5, 6: 9.5}, 4, Color("#b5a69a"), paving)


func _court(parent: Node3D, facades: RefCounted, arches: RefCounted, title: String, north: float,
		outer: PackedVector2Array, inner: PackedVector2Array, gates: Dictionary,
		floors: int, tint: Color, paving: Material) -> void:
	var court := Geometry.group(parent, title, Vector3(-77.2, 0, north))
	Cadastre.admit(court,outer)
	var actual_gates: Array[Dictionary]=[]
	var height := 0.48 + floors * 2.65
	var roof := Color("#555d5d")
	var min_z := outer[0].y
	var max_z := outer[0].y
	for point in outer:
		min_z = minf(min_z, point.y)
		max_z = maxf(max_z, point.y)
	# Keep the courtyard and every arch on the same paving level.
	Geometry.box(court, "CourtPaving", Vector3(7.5, -0.075, (min_z + max_z) * 0.5),
			Vector3(15, 0.2, max_z - min_z), paving, true)
	for edge in outer.size():
		var next := (edge + 1) % outer.size()
		var a := outer[edge]
		var b := outer[next]
		var c := inner[next]
		var d := inner[edge]
		var wall_color := tint.lightened(0.035 * (edge % 3))
		if not gates.has(edge):
			facades.add_polygon_building(court, "Range", PackedVector2Array([a, b, c, d]),
					height, floors, wall_color, roof, 1.35)
			continue
		# Arch-bearing walls run north-south, with parallel inner and outer faces.
		var z: float = gates[edge]
		actual_gates.append(Cadastre.gate("StreetGate%d"%edge,Vector2(a.x,z),Vector2(d.x,z),3.6))
		var offset := signf(b.y - a.y) * ARCH_HALF_SPAN
		var first := z - offset
		var last := z + offset
		facades.add_polygon_building(court, "GateWing", PackedVector2Array([
			a, Vector2(a.x, first), Vector2(d.x, first), d]), height, floors, wall_color, roof, 1.35)
		facades.add_polygon_building(court, "GateWing", PackedVector2Array([
			Vector2(b.x, last), b, c, Vector2(c.x, last)]), height, floors, wall_color, roof, 1.35)
		arches.add_passage(court, "CourtArch", Vector2((a.x + d.x) * 0.5, z),
				90 if a.x > d.x else -90, floors, absf(a.x - d.x))
		# Extend the courtyard paving to the road on both sides of the parcel.
		var entry_x := 15.85 if a.x > d.x else -0.65
		Geometry.box(court, "CourtEntry", Vector3(entry_x, -0.075, z),
				Vector3(1.7 if a.x > d.x else 1.3, 0.2, 3.6), paving, true)
	var lamp := LAMP.instantiate() as Node3D
	lamp.position = Vector3(8.7, 0.025, inner[0].y + 0.85)
	court.add_child(lamp)
	Cadastre.make(court,inner,actual_gates,0.025,false)
