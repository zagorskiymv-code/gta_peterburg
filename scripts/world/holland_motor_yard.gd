@tool
extends RefCounted

const G = preload("res://scripts/world/district_geometry.gd")
const Surfaces = preload("res://scripts/world/district_surfaces.gd")
const Lighting = preload("res://scripts/world/interior_lighting.gd")
const STREET_LAMP = preload("res://scenes/world/props/gas_lamp.tscn")
const OIL = preload("res://materials/motor_yard_oil.gdshader")

const SITE := Vector3(16.5, 0, 79.3)
const ROAD_LEVEL := 0.045
const GARAGE_BAY := Vector3(-3.75, ROAD_LEVEL, 0)
const REPAIR_BAY := Vector3(3.75, ROAD_LEVEL, 0)
const PETROL_BAY := Vector3(4.95, ROAD_LEVEL, -6.05)

var _brick := Surfaces.brick(Color("#925742"))
var _trim := Surfaces.make(Color("#ad9a81"), Surfaces.Finish.CUT_STONE)
var _oak := Surfaces.make(Color("#644936"), Surfaces.Finish.WOOD)
var _green := Surfaces.make(Color("#495442"), Surfaces.Finish.WOOD)
var _roof := Surfaces.make(Color("#514d48"), Surfaces.Finish.SHEET_METAL)
var _iron := Surfaces.make(Color("#424540"), Surfaces.Finish.SHEET_METAL)
var _brass := Surfaces.make(Color("#a37e52"), Surfaces.Finish.BRONZE)
var _glass := Surfaces.glazing()
var _glow := G.solid_material(Color("#eacba5"))
var _cobble: Material


func build(parent: Node3D, paving: Material) -> void:
	_cobble = paving
	_glow.emission_enabled = true
	_glow.emission = Color("#ffc582")
	_glow.emission_energy_multiplier = 1.1
	var yard := G.group(parent, "HollandMotorYard", SITE)
	_floor(yard, "MotorYardApproach", Vector2(0, -6.25), Vector2(16.0, 4.80))
	_floor(yard, "HollandBridgeApproach", Vector2(10.0, 0.725), Vector2(4.0, 17.95))
	_bridge_ramp(yard)
	_bay(yard, "RacerGarage", GARAGE_BAY.x, "ГАРАЖЪ", false)
	_bay(yard, "MotorWorkshop", REPAIR_BAY.x, "МЕХАНИЧЕСКАЯ МАСТЕРСКАЯ", true)
	_marker(yard, "RepairBay", REPAIR_BAY)
	_marker(yard, "FuelBay", PETROL_BAY)
	_petrol_stand(yard, Vector3(6.78, ROAD_LEVEL, -5.95))
	var lamp := STREET_LAMP.instantiate() as Node3D
	lamp.position = Vector3(-7.20, ROAD_LEVEL, -4.35)
	yard.add_child(lamp)


func _bay(yard: Node3D, title: String, x: float, sign_text: String, workshop: bool) -> void:
	var bay := G.group(yard, title, Vector3(x, 0, 0))
	_floor(bay, "EngineBayFloor", Vector2.ZERO, Vector2(7.51, 7.7))
	for side: float in [-1.0, 1.0]:
		G.box(bay, "BrickSideWall", Vector3(side * 3.61, 1.93, 0), Vector3(0.30, 3.86, 7.70), _brick, true)
		G.box(bay, "SidePlinth", Vector3(side * 3.61, 0.27, 0), Vector3(0.36, 0.49, 7.70), _trim)
		G.box(bay, "FrontPier", Vector3(side * 3.02, 1.89, -3.72), Vector3(1.47, 3.78, 0.30), _brick, true)
		G.box(bay, "DoorJamb", Vector3(side * 2.26, 1.48, -3.84), Vector3(0.19, 2.88, 0.15), _trim)
		var door := G.group(bay, "OpenTimberGate", Vector3(side * 2.25, 0.05, -3.68))
		door.rotation.y = side * 0.10
		_open_gate(door)
	for side: float in [-1.0, 1.0]:
		G.box(bay, "RearBrickPier", Vector3(side * 2.19, 1.93, 3.7), Vector3(2.56, 3.86, 0.30), _brick, true)
	G.box(bay, "RearWallSill", Vector3(0, 1.18, 3.7), Vector3(1.82, 2.36, 0.30), _brick, true)
	G.box(bay, "RearWindowLintel", Vector3(0, 3.49, 3.7), Vector3(1.82, 0.74, 0.30), _brick, true)
	G.box(bay, "FrontArchLintel", Vector3(0, 3.33, -3.72), Vector3(4.58, 0.91, 0.30), _brick, true)
	G.box(bay, "CutStoneKeel", Vector3(0, 2.89, -3.88), Vector3(4.90, 0.18, 0.18), _trim)
	_gables_and_roof(bay)
	_sign(bay, sign_text, Vector3(0, 3.38, -3.89), 5.06, 0.35, 0.0058)
	_gable_vent(bay)
	_window(bay, Vector3(0, 2.76, 3.69))
	_lamp(bay, Vector3(0, 3.49, -1.72))
	_spill(bay, Vector2(0.19, -0.65 if workshop else 0.42), 1.8 if workshop else 0.9)
	if workshop:
		_workshop_tools(bay)
	else:
		_garage_tools(bay)


func _gables_and_roof(bay: Node3D) -> void:
	# Two standing-seam roof pitches rest on brick triangular end walls.
	for side: float in [-1.0, 1.0]:
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		var ends := [Vector3(-3.73, 3.78, side * 3.80), Vector3(0, 4.88, side * 3.80),
				Vector3(3.73, 3.78, side * 3.80)]
		for index in [0, 1, 2, 2, 1, 0]:
			surface.add_vertex(ends[index])
		surface.generate_normals()
		G.mesh_part(bay, "BrickGable", Vector3.ZERO, surface.commit(), _brick)
		var roof := G.group(bay, "RoofPitch", Vector3(side * 1.94, 4.33, 0))
		roof.rotation.z = -side * atan2(1.10, 3.74)
		G.box(roof, "RoofMasonry", Vector3.ZERO, Vector3(4.12, 0.12, 8.00), _roof, true)
		var seams: Array[Transform3D] = []
		for row in 11:
			seams.append(G.box_transform(Vector3(0, 0.077, -3.80 + 0.76 * row), Vector3(4.12, 0.026, 0.035)))
		G.batch(roof, "FoldedRoofSeams", BoxMesh.new(), _iron, seams)
		G.box(bay, "EaveGutter", Vector3(side * 4.00, 3.70, 0), Vector3(0.12, 0.13, 8.05), _iron)
	G.box(bay, "RidgeCap", Vector3(0, 4.92, 0), Vector3(0.22, 0.15, 8.03), _iron)
	for z: float in [-2.46, 0.12, 2.65]:
		G.beveled_panel(bay, "RoofTieBeam", Vector3(0, 3.68, z), Vector3(7.01, 0.20, 0.17), 0.021, _oak)
		for side: float in [-1, 1]:
			var rafter := G.box(bay, "OakRoofRafter", Vector3(side * 1.83, 4.24, z),
					Vector3(3.83, 0.12, 0.14), _oak)
			rafter.rotation.z = -side * atan2(1.10, 3.74)


func _gable_vent(bay: Node3D) -> void:
	var center := Vector3(0, 4.16, -3.83)
	G.beveled_panel(bay, "StoneVentFrame", center, Vector3(0.96, 0.42, 0.15), 0.054, _trim)
	G.box(bay, "RecessedVent", center + Vector3.FORWARD * 0.078, Vector3(0.76, 0.25, 0.036), _iron)
	for row in 4:
		var slat := G.box(bay, "VentLouvre", center + Vector3(0, -0.087 + row * 0.053, -0.105),
				Vector3(0.72, 0.021, 0.074), _green)
		slat.rotation.x = -0.31


func _open_gate(door: Node3D) -> void:
	G.box(door, "WoodenGateLeaf", Vector3(0, 1.39, 0.91), Vector3(0.11, 2.77, 1.82), _green, true)
	var slats: Array[Transform3D] = []
	for i in 12:
		slats.append(G.box_transform(Vector3(0.067, 1.39, 0.085 + i * 0.145),
				Vector3(0.021, 2.68, 0.136)))
	G.batch(door, "TongueAndGrooveBoards", BoxMesh.new(), _green, slats)
	for y in [0.37, 2.34]:
		G.box(door, "StrapHinge", Vector3(0.087, y, 0.44), Vector3(0.019, 0.072, 0.87), _iron)
	G.box(door, "DropBolt", Vector3(0.083, 0.33, 1.66), Vector3(0.042, 0.44, 0.054), _iron)


func _workshop_tools(bay: Node3D) -> void:
	_bench(bay, Vector3(0, 0.045, 2.98))
	_tool_board(bay, Vector3(0, 1.58, 3.49))
	for side: float in [-1.0, 1.0]:
		G.box(bay, "IronWorkBayGuide", Vector3(side * 0.70, 0.049, 0.24), Vector3(0.20, 0.012, 2.94), _iron)
	_barrel(bay, Vector3(-2.87, 0.045, 2.82), _oak)
	_barrel(bay, Vector3(2.84, 0.045, 2.80), _green)
	var vise := G.group(bay, "BenchVise", Vector3(1.15, 0.99, 2.71))
	G.box(vise, "CastVise", Vector3(0, 0.12, 0), Vector3(0.33, 0.24, 0.28), _iron)
	G.box(vise, "ViseJaws", Vector3(0, 0.27, 0), Vector3(0.36, 0.072, 0.22), _iron)
	_cylinder(vise, "ViseScrew", Vector3(0, 0.13, -0.21), 0.024, 0.20, _brass).rotation.x = PI * 0.5
	G.box(vise, "ViseHandle", Vector3(0, 0.13, -0.31), Vector3(0.38, 0.032, 0.031), _iron)
	var mallet := G.group(bay, "BenchMallet", Vector3(-0.49, 1.00, 2.73))
	mallet.rotation.y = -0.44
	_cylinder(mallet, "MalletHandle", Vector3(0, 0.02, 0.13), 0.028, 0.31, _oak).rotation.x = PI * 0.5
	_cylinder(mallet, "MalletHead", Vector3(0, 0.037, -0.03), 0.051, 0.20, _iron).rotation.z = PI * 0.5
	for shelf: int in 2:
		G.box(bay, "OiledTimberShelf", Vector3(2.95, 1.02 + shelf * 0.75, 1.04),
				Vector3(0.51, 0.074, 1.75), _oak)
		for index in 3:
			_can(bay, Vector3(2.95, 1.06 + shelf * 0.75, 0.52 + index * 0.52))


func _garage_tools(bay: Node3D) -> void:
	_bench(bay, Vector3(0.16, 0.045, 2.97))
	for i in 2:
		var wheel := TorusMesh.new()
		wheel.inner_radius = 0.313
		wheel.outer_radius = 0.44
		wheel.rings = 32
		wheel.ring_segments = 8
		var spare := G.mesh_part(bay, "SparePneumaticTyre", Vector3(-2.87, 0.49 + 0.58 * i, 2.72), wheel, _iron)
		spare.rotation.z = PI * 0.5
	_crate(bay, Vector3(2.84, 0.044, 2.62))
	_can(bay, Vector3(2.83, 0.46, 2.63))
	G.box(bay, "WheelChock", Vector3(2.52, 0.105, 2.98), Vector3(0.19, 0.12, 0.40), _oak)


func _petrol_stand(yard: Node3D, at: Vector3) -> void:
	var stand := G.group(yard, "PetrolHandPump", at)
	G.box(stand, "GranitePumpBase", Vector3(0, 0.087, 0), Vector3(0.58, 0.17, 0.62), _trim, true)
	_cylinder(stand, "EnamelReservoir", Vector3(0, 0.57, 0), 0.205, 0.80, _green)
	_cylinder(stand, "BronzePumpBarrel", Vector3(0, 1.02, 0), 0.094, 0.23, _brass)
	_cylinder(stand, "PumpHandle", Vector3(0.08, 1.20, 0), 0.023, 0.36, _oak).rotation.z = PI * 0.5
	G.box(stand, "PumpSpout", Vector3(-0.24, 0.95, 0), Vector3(0.42, 0.056, 0.059), _brass)
	_sign(stand, "БЕНЗИНЪ", Vector3(0, 1.56, 0), 1.06, 0.26, 0.0040)
	G.box(stand, "PumpSignPost", Vector3(0.22, 0.79, 0.12), Vector3(0.05, 1.60, 0.06), _iron)
	_crate(stand, Vector3(0.08, 0.0, 0.76))
	_can(stand, Vector3(0.08, 0.42, 0.76))
	_can(stand, Vector3(0.09, 0.015, 1.14))


func _bench(bay: Node3D, at: Vector3) -> void:
	G.box(bay, "WorkbenchTop", at + Vector3.UP * 0.89, Vector3(3.62, 0.12, 0.76), _oak, true)
	for x: float in [-1.57, 1.57]:
		for z: float in [-0.28, 0.28]:
			G.box(bay, "BenchLeg", at + Vector3(x, 0.43, z), Vector3(0.11, 0.86, 0.11), _oak)
	G.box(bay, "BenchLowerShelf", at + Vector3.UP * 0.33, Vector3(3.25, 0.08, 0.58), _oak)
	_crate(bay, at + Vector3(-0.70, 0.38, 0))


func _tool_board(bay: Node3D, at: Vector3) -> void:
	var board := G.group(bay, "HandTools", at)
	G.box(board, "ToolBoard", Vector3.ZERO, Vector3(3.15, 0.76, 0.06), _oak)
	for index in 6:
		var x := -1.24 + index * 0.48
		var handle := G.box(board, "HangingSpanner", Vector3(x, -0.045, -0.059), Vector3(0.047, 0.39, 0.032), _iron)
		handle.rotation.z = (index - 2) * 0.10
		_cylinder(board, "RingSpannerHead", Vector3(x + 0.031, 0.143, -0.067), 0.067, 0.026, _iron).rotation.x = PI * 0.5


func _window(bay: Node3D, at: Vector3) -> void:
	for side: float in [-1.0, 1.0]:
		G.box(bay, "StoneWindowFrame", at + Vector3(0, side * 0.39, 0), Vector3(1.94, 0.10, 0.35), _trim)
		G.box(bay, "StoneWindowFrame", at + Vector3(side * 0.89, 0, 0), Vector3(0.12, 0.78, 0.35), _trim)
	G.box(bay, "ThickWindowGlass", at, Vector3(1.76, 0.72, 0.06), _glass, true)
	for x in [-0.56, 0.0, 0.56]:
		G.box(bay, "WindowMullion", at + Vector3(x, 0, 0), Vector3(0.042, 0.70, 0.09), _oak)


func _lamp(bay: Node3D, at: Vector3) -> void:
	_cylinder(bay, "CeilingLampStem", at + Vector3.UP * 0.18, 0.022, 0.33, _iron)
	_cylinder(bay, "EnamelLampShade", at, 0.17, 0.085, _green)
	_cylinder(bay, "LampMantle", at + Vector3.DOWN * 0.077, 0.060, 0.085, _glow)
	Lighting.omni(bay, at + Vector3.DOWN * 0.24, Color("#ffdaae"), 2.0, 6.5)


func _barrel(parent: Node3D, at: Vector3, material: Material) -> void:
	_cylinder(parent, "BarrelStaves", at + Vector3.UP * 0.37, 0.275, 0.74, material)
	for y in [0.13, 0.60, 0.69]:
		_cylinder(parent, "IronBarrelHoop", at + Vector3.UP * y, 0.286, 0.042, _iron)


func _crate(parent: Node3D, at: Vector3) -> void:
	G.box(parent, "TimberCrate", at + Vector3.UP * 0.205, Vector3(0.58, 0.41, 0.49), _oak)
	for z in [-0.18, 0.18]:
		G.box(parent, "CrateBatten", at + Vector3(0, 0.422, z), Vector3(0.58, 0.025, 0.061), _green)


func _can(parent: Node3D, at: Vector3) -> void:
	G.beveled_panel(parent, "TinnedPetrolCan", at + Vector3.UP * 0.119, Vector3(0.185, 0.238, 0.145), 0.022, _iron)
	_cylinder(parent, "CanCap", at + Vector3(0.046, 0.248, 0), 0.031, 0.036, _brass)
	G.box(parent, "LeatherCanGrip", at + Vector3(-0.040, 0.263, 0), Vector3(0.078, 0.025, 0.039), _oak)


func _floor(parent: Node3D, title: String, at: Vector2, dimensions: Vector2) -> void:
	G.box(parent, title, Vector3(at.x, ROAD_LEVEL - 0.10, at.y), Vector3(dimensions.x, 0.20, dimensions.y), _cobble, true)


func _bridge_ramp(yard: Node3D) -> void:
	var street_edge := Vector3(10.0, ROAD_LEVEL, 9.69)
	var bridge_edge := Vector3(10.0, 0.01, 10.37)
	var ramp := G.group(yard, "HollandBridgeRamp", (street_edge + bridge_edge) * 0.5)
	ramp.rotation.x = atan2(street_edge.y - bridge_edge.y, bridge_edge.z - street_edge.z)
	G.box(ramp, "GraniteSettsRamp", Vector3.DOWN * 0.10,
			Vector3(4.0, 0.20, street_edge.distance_to(bridge_edge)), _cobble, true)


func _spill(bay: Node3D, at: Vector2, size: float) -> void:
	var material := ShaderMaterial.new()
	material.shader = OIL
	material.set_shader_parameter(&"stain_seed", size)
	var plane := PlaneMesh.new()
	plane.size = Vector2(size, size * 1.35)
	G.mesh_part(bay, "OilOnSetts", Vector3(at.x, ROAD_LEVEL + 0.002, at.y), plane,
			material).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _cylinder(parent: Node3D, title: String, at: Vector3, radius: float, height: float, material: Material) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 16
	return G.mesh_part(parent, title, at, mesh, material)


func _sign(parent: Node3D, title: String, at: Vector3, width: float, height: float, lettering: float) -> void:
	G.box(parent, "PaintedSignboard", at, Vector3(width, height, 0.082), _green)
	var sign := Label3D.new()
	sign.name = "PaintedLettering"
	sign.text = title
	sign.position = at + Vector3.FORWARD * 0.047
	sign.rotation.y = PI
	sign.font_size = 34
	sign.pixel_size = lettering
	sign.outline_size = 0
	sign.modulate = Color("#f0d7a4")
	parent.add_child(sign, true)


func _marker(parent: Node3D, title: String, at: Vector3) -> void:
	var marker := Marker3D.new()
	marker.name = title
	marker.position = at
	parent.add_child(marker)
