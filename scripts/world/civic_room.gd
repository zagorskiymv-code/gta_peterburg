extends RefCounted

const Geometry = preload("res://scripts/world/district_geometry.gd")
const BOARDS := preload("res://materials/civic_boards.gdshader")
const Surfaces = preload("res://scripts/world/district_surfaces.gd")

enum Kind { TAVERN, SHOP, HOME, STATION }

var wood := Surfaces.make(Color("#77523a"), Surfaces.Finish.WOOD)
var iron := Geometry.solid_material(Color("#333438"))
var linen := Geometry.solid_material(Color("#bba689"))
var _cup: CylinderMesh
var _saucer: CylinderMesh
var paper := Geometry.solid_material(Color("#ded0aa"))


func build(room: Node3D, kind: Kind, title: String) -> void:
	var court := room.name in [&"CourtTavern", &"CourtApartment"]
	var wall := Surfaces.make(Color(["#847b5e", "#c5baa2", "#b59684", "#a9aa99"][kind]), Surfaces.Finish.PLASTER)
	wall.set_shader_parameter(&"plaster_weathering", 0.23 if court else 0.15)
	if court:
		wall.set_shader_parameter(&"tint", Color("#b3a08d"))
	var floor_finish := ShaderMaterial.new()
	floor_finish.shader = BOARDS
	floor_finish.set_shader_parameter(&"oak", Color("#896d4d"))
	floor_finish.set_shader_parameter(&"walnut", Color("#5b4636"))
	floor_finish.set_shader_parameter(&"room_size", Vector2(8, 10))
	Geometry.box(room, "Boards", Vector3(0, -0.13, 0), Vector3(8, 0.26, 10), floor_finish, true)
	Geometry.box(room, "Ceiling", Vector3(0, 3.32, 0), Vector3(8, 0.24, 10), wall, true)
	for side in [-1, 1]:
		Geometry.box(room, "SideWall", Vector3(side * 4, 1.65, 0), Vector3(0.24, 3.3, 10), wall, true)
		Geometry.box(room, "EndWall", Vector3(0, 1.65, side * 4.93), Vector3(8, 3.3, 0.24), wall, true)
		Geometry.box(room, "Skirting", Vector3(side * 3.86, 0.085, 0), Vector3(0.065, 0.17, 9.6), wood)
		Geometry.box(room, "ChairRail", Vector3(side * 3.85, 0.92, 0), Vector3(0.08, 0.10, 9.6), wood)
	Geometry.box(room, "DoorFrame", Vector3(0, 1.24, 4.78), Vector3(1.48, 2.48, 0.14), wood)
	Geometry.box(room, "DoorPanel", Vector3(0, 1.19, 4.68), Vector3(1.19, 2.26, 0.08), wall)
	Geometry.box(room, "Latch", Vector3(0.44, 1.03, 4.60), Vector3(0.18, 0.06, 0.07), iron)
	for z in [-2.6, 2.6]:
		var light := OmniLight3D.new()
		light.position = Vector3(0, 2.73, z)
		light.light_color = Color("#ffc994")
		light.light_energy = 1.0
		light.omni_range = 6.5
		room.add_child(light)
		var globe := Geometry.solid_material(Color("#ffdda1"))
		globe.emission_enabled = true
		globe.emission = Color("#fac67a")
		Geometry.box(room, "LampGlass", light.position + Vector3.UP * 0.12, Vector3(0.20, 0.25, 0.20), globe)
		Geometry.box(room, "LampStem", light.position + Vector3.UP * 0.39, Vector3(0.045, 0.29, 0.045), iron)
	var panes := Geometry.solid_material(Color("#909b9b"))
	panes.roughness = 0.55
	panes.emission_enabled = true
	panes.emission = Color("#98a8b2")
	panes.emission_energy_multiplier = 0.23
	for x in [-2.46, 2.46]:
		_window(room, Vector3(x, 1.94, -4.78), panes)
	var sign := Label3D.new()
	sign.font = preload("res://scripts/ui/period_theme.gd").typeface()
	sign.text = title
	sign.font_size = 56
	sign.pixel_size = 0.006
	sign.position = Vector3(0, 2.16, -4.78)
	room.add_child(sign)
	match kind:
		Kind.TAVERN:
			_counter(room)
			var rows := [-0.65, 1.68] if court else [-0.85, 1.65]
			for x in [-2.25, 2.25]:
				for z in rows:
					_table(room, Vector3(x, 0, z), Vector2(1.3, 0.85))
					_tea_place(room, Vector3(x + 0.15, 0.81, z - 0.13))
					_bench(room, Vector3(x, 0, z + 0.78))
			_stove(room, Vector3(3.12, 0, -3.76))
			if court:
				_bench(room, Vector3(-2.44, 0, 3.60))
				_bench(room, Vector3(2.44, 0, 3.60))
		Kind.SHOP:
			_counter(room)
			for x in [-2.63, 2.63]:
				for row in 4:
					var height := 0.32 + row * 0.46
					Geometry.box(room, "Shelf", Vector3(x, height, -4.34), Vector3(1.73, 0.07, 0.64), wood, true)
					for slot in 4:
						var tint: Material = [linen, paper, wood, iron][(row + slot) % 4]
						Geometry.box(room, "WrappedStock", Vector3(x + (slot - 1.5) * 0.37, height + 0.16, -4.32),
								Vector3(0.27, 0.24, 0.34), tint)
		Kind.HOME:
			_stove(room, Vector3(-3.13, 0, -3.75))
			_table(room, Vector3(-1.85, 0, -0.8), Vector2(1.45, 0.9))
			_bench(room, Vector3(-1.85, 0, 0.08))
			Geometry.box(room, "BedFrame", Vector3(2.62, 0.29, -2.72), Vector3(1.25, 0.58, 2.12), wood, true)
			Geometry.box(room, "Mattress", Vector3(2.62, 0.62, -2.72), Vector3(1.19, 0.18, 2.02), linen)
			Geometry.box(room, "Pillow", Vector3(2.62, 0.74, -3.45), Vector3(0.68, 0.11, 0.38), paper)
			Geometry.box(room, "Chest", Vector3(2.62, 0.30, -1.05), Vector3(1.10, 0.60, 0.55), wood, true)
			if court:
				Geometry.box(room, "LinenCupboard", Vector3(-3.54, 0.92, 1.84), Vector3(0.65, 1.84, 1.37), wood, true)
				for z in [1.47, 2.20]:
					Geometry.box(room, "CupboardPanel", Vector3(-3.19, 0.98, z), Vector3(0.06, 1.45, 0.56), linen)
		Kind.STATION:
			_table(room, Vector3(-1.95, 0, -2.4), Vector2(2.18, 0.96))
			_bench(room, Vector3(-1.95, 0, -3.35))
			_stove(room, Vector3(-3.18, 0, 2.60))
			Geometry.box(room, "Ledger", Vector3(-1.94, 0.83, -2.37), Vector3(0.40, 0.065, 0.34), paper)
			Geometry.box(room, "CellPartition", Vector3(2.44, 1.48, -1.6), Vector3(2.85, 2.96, 0.20), iron, true).hide()
			var bars := PackedVector3Array()
			for i in 12:
				bars.append(Vector3(1.16 + i * 0.23, 1.48, -1.6))
			_batch_boxes(room, "IronBars", bars, Vector3(0.044, 2.96, 0.044), iron)
			for y in [0.24, 1.3, 2.82]:
				Geometry.box(room, "Crossbar", Vector3(2.44, y, -1.6), Vector3(2.85, 0.078, 0.08), iron)
			Geometry.box(room, "CellSide", Vector3(1.07, 1.48, -3.22), Vector3(0.16, 2.96, 3.26), wall, true)
			_bench(room, Vector3(2.50, 0, -4.09))


func _window(room: Node3D, at: Vector3, panes: Material) -> void:
	Geometry.box(room, "WindowCase", at, Vector3(1.31, 1.64, 0.12), wood)
	Geometry.box(room, "FrostedGlass", at + Vector3.BACK * 0.07, Vector3(1.11, 1.43, 0.025), panes)
	Geometry.box(room, "Mullion", at + Vector3(0, 0, 0.096), Vector3(0.055, 1.47, 0.060), wood)
	Geometry.box(room, "SashRail", at + Vector3(0, 0.29, 0.096), Vector3(1.14, 0.062, 0.060), wood)
	Geometry.box(room, "WindowSill", at + Vector3(0, -0.81, 0.095), Vector3(1.45, 0.075, 0.31), wood)


func _tea_place(room: Node3D, at: Vector3) -> void:
	if not _cup:
		_cup = CylinderMesh.new()
		_cup.top_radius = 0.048
		_cup.bottom_radius = 0.033
		_cup.height = 0.07
		_cup.radial_segments = 12
		_saucer = CylinderMesh.new()
		_saucer.top_radius = 0.074
		_saucer.bottom_radius = 0.055
		_saucer.height = 0.013
		_saucer.radial_segments = 12
	Geometry.mesh_part(room, "TeaCup", at + Vector3.UP * 0.047, _cup, paper)
	Geometry.mesh_part(room, "Saucer", at + Vector3.UP * 0.006, _saucer, linen)


func _counter(room: Node3D) -> void:
	Geometry.box(room, "Counter", Vector3(0, 0.51, -2.75), Vector3(3.65, 1.02, 0.73), wood, true)
	Geometry.box(room, "Countertop", Vector3(0, 1.03, -2.75), Vector3(3.83, 0.12, 0.88), wood)
	Geometry.box(room, "Daybook", Vector3(0.63, 1.11, -2.74), Vector3(0.30, 0.04, 0.22), paper)


func _table(room: Node3D, at: Vector3, size: Vector2) -> void:
	Geometry.box(room, "Tabletop", at + Vector3.UP * 0.76, Vector3(size.x, 0.09, size.y), wood, true)
	for x in [-1, 1]:
		for z in [-1, 1]:
			Geometry.box(room, "TableLeg", at + Vector3(x * (size.x / 2 - 0.12), 0.36, z * (size.y / 2 - 0.12)),
					Vector3(0.095, 0.72, 0.095), wood)


func _bench(room: Node3D, at: Vector3) -> void:
	Geometry.box(room, "BenchSeat", at + Vector3.UP * 0.43, Vector3(1.31, 0.10, 0.37), wood, true)
	for x in [-0.49, 0.49]:
		Geometry.box(room, "BenchSupport", at + Vector3(x, 0.21, 0), Vector3(0.13, 0.42, 0.33), wood)


func _stove(room: Node3D, at: Vector3) -> void:
	Geometry.box(room, "CastIronStove", at + Vector3.UP * 0.53, Vector3(0.69, 1.06, 0.63), iron, true)
	Geometry.box(room, "FireboxDoor", at + Vector3(0, 0.60, 0.33), Vector3(0.47, 0.37, 0.06), iron)
	Geometry.box(room, "Stovepipe", at + Vector3.UP * 2.16, Vector3(0.16, 2.30, 0.16), iron)

func _batch_boxes(room: Node3D, label: String, positions: PackedVector3Array, size: Vector3, material: Material) -> void:
	var box := BoxMesh.new()
	box.size = size
	box.material = material
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = box
	batch.instance_count = positions.size()
	for i in positions.size():
		batch.set_instance_transform(i, Transform3D(Basis.IDENTITY, positions[i]))
	var instance := MultiMeshInstance3D.new()
	instance.name = label
	instance.multimesh = batch
	room.add_child(instance)
