@tool
extends RefCounted

const Acoustics = preload("res://scripts/audio/acoustic_zone.gd")
const Geometry = preload("res://scripts/world/district_geometry.gd")
const Surfaces = preload("res://scripts/world/district_surfaces.gd")
const Facades = preload("res://scripts/world/district_facades.gd")
const WINDOW := preload("res://scenes/world/props/facade_window.tscn")
const LAMP := preload("res://scenes/world/props/gas_lamp.tscn")

const OPENING_HALF_WIDTH := 1.8
const SPRING_HEIGHT := 2.55
const ARCH_RISE := 1.10
const FRONT := 3.25
const Modules := preload("res://scripts/world/frontage_modules.gd")
const ARCHES := [&"round",&"segmental",&"lintel",&"barrel"]
static var _vaults: Dictionary = {}
static var _vault_shapes: Dictionary = {}
static var _brick: ShaderMaterial

var plaster := Surfaces.make(Color("#ae9a83"), Surfaces.Finish.PLASTER)
var trim := Surfaces.make(Color("#c5ae91"), Surfaces.Finish.CUT_STONE)
var base_stone := Surfaces.make(Color("#857869"), Surfaces.Finish.CUT_STONE)
var roof := Geometry.solid_material(Color("#575955"))


func build(parent: Node3D, paving: Material) -> void:
	var yards := Geometry.group(parent, "ConnectedWellCourtyards")
	var facades := Facades.new()
	# Outer faces of the authored long east/west wings and both end ranges.
	var footprint := PackedVector2Array([Vector2(56.75,-196.5),Vector2(88.5,-196.5),
			Vector2(88.5,-128.5),Vector2(56.75,-128.5)])
	if Modules.allowed(yards,footprint):
		yards.set_meta(&"ap4_frontages",true)
	_wing(facades, yards, "SouthWestWing", Vector2(60, -140.5), 90, Vector2(20.6, 6.5), 4, "#bfa58a")
	_wing(facades, yards, "NorthWestWing", Vector2(60, -170), 90, Vector2(25.6, 6.5), 4, "#bba18b")
	_wing(facades, yards, "SouthEastWing", Vector2(84.5, -144.5), -90, Vector2(29, 8), 5, "#bcab92")
	_wing(facades, yards, "NorthEastWing", Vector2(84.5, -174.55), -90, Vector2(31.1, 8), 4, "#c4b394")
	_wing(facades, yards, "SouthEndWing", Vector2(71.85, -132), 180, Vector2(17.2, 7), 4, "#b5b29a")
	_wing(facades, yards, "NorthEndWing", Vector2(71.85, -193), 0, Vector2(17.2, 7), 4, "#c1b397")
	_wing(facades, yards, "CrossWingWest", Vector2(66, -159), 0, Vector2(5.6, 6.5), 3, "#b5a38d")
	_wing(facades, yards, "CrossWingEast", Vector2(77.85, -159), 0, Vector2(5.3, 6.5), 3, "#b5a38d")

	_gate(yards, "StreetArch", Vector3(60, 0.015, -154), 90)
	_gate(yards, "ConnectingArch", Vector3(71.95, 0.015, -159), 0, 8.43)
	_gate(yards, "NorthernExitArch", Vector3(60, 0.015, -186), 90)
	_paving(yards, "CourtPaving", Vector2(72, -160.5), Vector2(20, 55), paving)
	_paving(yards, "StreetEntryLane", Vector2(52.5, -154), Vector2(19, 3.6), paving)
	_paving(yards, "NorthernExitLane", Vector2(52.5, -186), Vector2(19, 3.6), paving)

	for center in [Vector3(78.2, 0.015, -143), Vector3(77.6, 0.015, -178)]:
		var lamp: Node3D = LAMP.instantiate()
		lamp.position = center
		yards.add_child(lamp, true)


func _wing(facades: RefCounted, parent: Node3D, title: String, center: Vector2, yaw: float,
		dimensions: Vector2, floors: int, color: String) -> void:
	facades.add_building(parent, title, center, yaw, dimensions, floors, Facades.Kind.TENEMENT, Color(color))


func _paving(parent: Node3D, title: String, center: Vector2, dimensions: Vector2, material: Material) -> void:
	Geometry.box(parent, title, Vector3(center.x, -0.085, center.y),
			Vector3(dimensions.x, 0.20, dimensions.y), material, true)


func _gate(parent: Node3D, title: String, center: Vector3, yaw: float, height := 11.08, pitched_cover := false, depth := FRONT * 2.0, request: StringName = &"",
		masonry_supplied_by_wings := false) -> void:
	var gate := Geometry.group(parent, title, center)
	gate.rotation_degrees.y = yaw
	var kind := request
	if kind == &"" and (parent.get_meta(&"ap4_frontages",false) or parent.name in [
			&"WesternResidentialBlock",&"MainStreetWesternBlock",&"MorskayaCourtyards"]):
		kind = ARCHES[(String(parent.name)+"/"+title+str(center)).hash()%ARCHES.size()]
	if kind in ARCHES or masonry_supplied_by_wings:
		if not Modules.allowed(gate,Modules.rectangle(Vector2(6.6,depth+0.25))):
			kind = &""
			masonry_supplied_by_wings = false
	else:
		kind = &""
	if kind != &"":
		gate.set_meta(&"ap4_arch",kind)
		gate.set_meta(&"ap4_clear_width",2.0*OPENING_HALF_WIDTH)
		gate.set_meta(&"ap4_clear_crown",_soffit(0,kind,height))
		gate.set_meta(&"ap4_tunnel_depth",depth)
	gate.scale.z = depth / (2.0 * FRONT)
	var acoustics := Acoustics.mount(parent, center + Vector3.UP * 1.65, Vector3(3.35, 3.30, depth), 0.22)
	acoustics.rotation_degrees.y = yaw
	for side in [] if masonry_supplied_by_wings else [-1, 1]:
		Geometry.box(gate, "MasonryPier", Vector3(side * 2.49, height * 0.5, 0),
				Vector3(1.4, height, FRONT * 2.0), plaster, true)
		Geometry.box(gate, "PierFoot", Vector3(side * 2.52, 0.24, 0),
				Vector3(1.34, 0.48, FRONT * 2.0 + 0.10), base_stone)

	var arch: ArrayMesh
	var ribbed := kind == &"barrel" and depth >= 4.0
	var vault_key := Vector3i(ARCHES.find(kind),roundi(height*1000),int(ribbed))
	var vault_finish: Material = plaster
	if kind == &"":
		arch = _arch_mesh(height)
	else:
		if not _vaults.has(vault_key): _vaults[vault_key] = _arch_mesh(height,kind,ribbed)
		arch = _vaults[vault_key]
		if _brick == null:
			_brick = Surfaces.brick(Color("#896554"))
			_brick.set_shader_parameter(&"sheltered",true)
		vault_finish = _brick if kind in [&"barrel",&"segmental"] else plaster
	Geometry.mesh_part(gate, "BrickVault", Vector3.ZERO, arch, vault_finish)
	var solid := StaticBody3D.new()
	solid.name = "VaultCollision"
	solid.collision_mask = 0
	var shape := CollisionShape3D.new()
	if kind == &"":
		shape.shape = arch.create_trimesh_shape()
	else:
		if not _vault_shapes.has(vault_key): _vault_shapes[vault_key] = arch.create_trimesh_shape()
		shape.shape = _vault_shapes[vault_key]
	solid.add_child(shape)
	gate.add_child(solid)

	Geometry.box(gate, "Cornice", Vector3(0, height - 0.09, 0),
			Vector3(OPENING_HALF_WIDTH*2.0 if masonry_supplied_by_wings else 6.6, 0.27, FRONT * 2.0 + 0.25), trim)
	var arch_cover: MeshInstance3D
	if pitched_cover:
		var cover := PrismMesh.new()
		cover.size = Vector3(FRONT * 2.0 + 0.18, 1.3, OPENING_HALF_WIDTH*2.0 if masonry_supplied_by_wings else 6.48)
		arch_cover = Geometry.mesh_part(gate, "PitchedRoof", Vector3(0, height + 0.65, 0), cover, roof)
		arch_cover.rotation_degrees.y = 90
	else:
		arch_cover = Geometry.box(gate, "RoofCap", Vector3(0, height + 0.04, 0),
				Vector3(OPENING_HALF_WIDTH*2.0 if masonry_supplied_by_wings else 6.41, 0.18, FRONT * 2.0 + 0.18), roof)
	arch_cover.add_to_group(&"rain_arch_cover")
	var ring_parts: Array[Transform3D] = []
	var window_poses: Array[Transform3D] = []
	var residential := parent.is_in_group(&"perimeter_courtyards") or kind != &""
	for facing in [-1, 1]:
		if kind != &"":
			_ring(ring_parts,float(facing)*(FRONT+0.035),kind,height)
		else:
			for i in 13:
				var theta := PI * float(i) / 12.0
				var position := Vector3(cos(theta) * 1.96, SPRING_HEIGHT + sin(theta) * 1.22, facing * (FRONT + 0.035))
				var tangent := Vector2(-1.96 * sin(theta), 1.22 * cos(theta)).angle()
				var basis := Basis(Vector3.BACK, tangent).scaled_local(Vector3(0.39, 0.28, 0.16))
				ring_parts.append(Transform3D(basis, position))
		var floors := 2 if height > 10.0 else 1
		for floor_index in floors:
			for x in [-1.1, 1.1]:
				if residential:
					window_poses.append(Transform3D(Basis(Vector3.UP, 0.0 if facing > 0 else PI),
							Vector3(x, 5.25 + floor_index * 2.65, facing * FRONT)))
					continue
				var window: Node3D = WINDOW.instantiate()
				window.position = Vector3(x, 5.25 + floor_index * 2.65, facing * FRONT)
				window.rotation_degrees.y = 0 if facing > 0 else 180
				gate.add_child(window, true)
	if not window_poses.is_empty():
		# The same original mesh pieces, original materials, and true orientation on
		# each side of the arch, submitted once per material just like its wings.
		var detail := Geometry.group(gate, "CourtWindowDetails")
		detail.add_to_group(&"courtyard_gate_windows")
		Facades.new().batch_windows(detail, window_poses)
	# Ribs on long vaults belong to the continuous underside and collision,
	# not overlapping ornaments. Folded leaves stay against the masonry.
	Geometry.batch(gate, "StoneVoussoirs", Facades.unit_box if kind != &"" else BoxMesh.new(), trim, ring_parts)
	if kind != &"":
		_gate_furniture(gate,kind,depth)



func build_service_gate(parent: Node3D, center: Vector2, paving: Material) -> void:
	_paving(parent, "PrintworksPassagePaving", center, Vector2(3.6, 14.0), paving)
	_gate(parent, "PrintworksPassage", Vector3(center.x, -0.05, center.y), 0.0, 8.43, true)


func add_passage(parent: Node3D, title: String, center: Vector2, yaw: float,
		floors: int, depth: float, arch_type: StringName = &"", masonry_supplied_by_wings := false) -> void:
	_gate(parent, title, Vector3(center.x, -0.05, center.y), yaw,
			0.48 + floors * 2.65, true, depth,arch_type,masonry_supplied_by_wings)


func _arch_mesh(height: float,kind: StringName = &"",ribbed := false) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_smooth_group(-1)
	for i in 16:
		var left_x := lerpf(-OPENING_HALF_WIDTH, OPENING_HALF_WIDTH, float(i) / 16.0)
		var right_x := lerpf(-OPENING_HALF_WIDTH, OPENING_HALF_WIDTH, float(i + 1) / 16.0)
		var left_y := _soffit(left_x,kind,height)
		var right_y := _soffit(right_x,kind,height)
		var a := Vector3(left_x, left_y, FRONT)
		var b := Vector3(right_x, right_y, FRONT)
		var c := Vector3(right_x, right_y, -FRONT)
		var d := Vector3(left_x, left_y, -FRONT)
		if ribbed:
			# Axial sections of an actual projecting brick ring; world-depth
			# comes from the surveyed wing. The same triangles form the collider.
			var sections := [Vector2(1,0),Vector2(0.39,0),Vector2(0.37,-0.085),
					Vector2(0.31,-0.085),Vector2(0.29,0),Vector2(-0.29,0),
					Vector2(-0.31,-0.085),Vector2(-0.37,-0.085),Vector2(-0.39,0),Vector2(-1,0)]
			for index in range(sections.size()-1):
				var u: Vector2 = sections[index]; var v: Vector2 = sections[index+1]
				_quad(surface,Vector3(left_x,left_y+u.y,FRONT*u.x),Vector3(right_x,right_y+u.y,FRONT*u.x),
						Vector3(right_x,right_y+v.y,FRONT*v.x),Vector3(left_x,left_y+v.y,FRONT*v.x))
		else:
			_quad(surface, a, b, c, d)
		_quad(surface, a, a + Vector3.UP * (height - left_y), b + Vector3.UP * (height - right_y), b)
		_quad(surface, d, c, c + Vector3.UP * (height - right_y), d + Vector3.UP * (height - left_y))
	surface.generate_normals()
	return surface.commit()


func _ring(parts: Array[Transform3D], z: float,kind: StringName,height: float) -> void:
	var subdivisions := 9 if kind == &"lintel" else 16
	var prev := Vector3(-OPENING_HALF_WIDTH,_soffit(-OPENING_HALF_WIDTH,kind,height)+0.13,z)
	for i in range(1,subdivisions+1):
		var x := lerpf(-OPENING_HALF_WIDTH,OPENING_HALF_WIDTH,float(i)/subdivisions)
		var endpoint := Vector3(x,_soffit(x,kind,height)+0.13,z)
		var delta := endpoint-prev
		parts.append(Transform3D(Basis(Vector3.BACK,atan2(delta.y,delta.x)).scaled_local(
				Vector3(delta.length()*0.93,0.22,0.15)),(prev+endpoint)*0.5))
		prev = endpoint


func _gate_furniture(gate: Node3D,kind: StringName,depth: float) -> void:
	# Batches sit on the piers, outside the 3.6 m road aperture.
	var frame: Array[Transform3D] = []
	for s in [-1,1]:
		var x: float = s*1.83
		var length := minf(1.48,depth*0.39)*2.0*FRONT/depth
		for i in 6:
			var z := FRONT-(float(i)/5.0)*length
			frame.append(Geometry.box_transform(Vector3(x,1.03,z),Vector3(0.035,1.92,0.045)))
		for y in [0.26,1.70]:
			frame.append(Geometry.box_transform(Vector3(x,y,FRONT-length*0.5),Vector3(0.055,0.065,length)))
	Geometry.batch(gate,"FoldedGateLeaves",Facades.unit_box,Facades.wood if kind==&"lintel" else Facades.iron,frame)


func _soffit(x: float,kind: StringName = &"",height := INF) -> float:
	var w := OPENING_HALF_WIDTH
	if kind == &"lintel": return minf(3.35,height-0.28)
	if kind in [&"round",&"barrel"]:
		return minf(height-0.28,SPRING_HEIGHT+sqrt(maxf(0.0,w*w-x*x)))
	if kind == &"segmental":
		var rise := 0.72
		var radius := (w*w+rise*rise)/(2.0*rise)
		return minf(height-0.28,SPRING_HEIGHT+sqrt(maxf(0.0,radius*radius-x*x))-(radius-rise))
	return SPRING_HEIGHT + ARCH_RISE * sqrt(maxf(0, 1.0 - pow(x / OPENING_HALF_WIDTH, 2.0)))


func _quad(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for point: Vector3 in [a, b, c, a, c, d]:
		surface.add_vertex(point)


func build_rental_block(parent: Node3D, label: String, center: Vector2, yaw: float,
		floors: int, paving: Material) -> void:
	# The front arch faces local +Z. The rear arch opens onto a service lane.
	var block := Geometry.group(parent, label, Vector3(center.x, 0, center.y))
	block.rotation_degrees.y = yaw
	# Fixed dimensions are the full outer survey of side and end wings below.
	if Modules.allowed(block,Modules.rectangle(Vector2(2.0*(11.6+3.25),2.0*(12.0+3.25)))):
		block.set_meta(&"ap4_frontages",true)
	var facades := Facades.new()
	var height := 0.48 + floors * 2.65
	for side in [-1, 1]:
		_wing(facades, block, "SideWing", Vector2(side * 11.6, 0), -side * 90,
				Vector2(24, 6.5), floors, "#b7a58d")
		for end in [-1, 1]:
			_wing(facades, block, "StreetFront", Vector2(side * 5.82, end * 12.0), 0 if end > 0 else 180,
					Vector2(5.25, 6.5), floors, "#c1ab91")
	for end in [-1, 1]:
		_gate(block, "Passage", Vector3(0, 0.012, end * 12.0), 0 if end > 0 else 180, height)
	_paving(block, "InteriorCourt", Vector2.ZERO, Vector2(17.0, 31.0), paving)
	var lamp: Node3D = LAMP.instantiate()
	lamp.position = Vector3(5.8, 0.015, 4)
	block.add_child(lamp, true)
