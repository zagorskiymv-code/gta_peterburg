@tool
extends Node3D

enum Paint { BLACK, BURGUNDY, GREEN, BLUE, CREAM }

const G = preload("res://scripts/world/district_geometry.gd")
const RigidBatches = preload("res://scripts/vehicles/victoria_rigid_batches.gd")
const Coachwork = preload("res://scripts/vehicles/racer_coachwork.gd")
const COLORS := [Color("#222328"), Color("#652a36"), Color("#304f42"), Color("#314965"), Color("#d6c49c")]
const DRIVER_SEAT := Vector3(-0.245, 1.245, 0.42)
const TRACK := 0.78
const FRONT_AXLE := -1.04
const REAR_AXLE := 1.02
const FRONT_RADIUS := 0.43
const REAR_RADIUS := 0.56
const SPOKE_COUNT := 12
const SPOKE_PITCH := TAU / SPOKE_COUNT
const TRUE_STEP := SPOKE_PITCH / 3.0
const STEP_MARGIN := SPOKE_PITCH / 10.0

const RACE_SEAT := Vector3(-0.245, 1.005, 0.53)
const RACE_FRONT_AXLE := -1.18
const RACE_REAR_AXLE := 1.06

@export var racing := false
var has_headlight_beams := true
var headlights_on := false
var brake_lights_on := false

# Shared geometry and fixed finishes only. Paint and the two lamp materials are
# mutable per vehicle and intentionally never enter the finish cache.
static var _fixed_finishes: Dictionary = {}
static var _rims: Dictionary = {}

var _racing_lacquer: ShaderMaterial
var _racing_ash: ShaderMaterial
var _lacquer := G.solid_material(COLORS[Paint.BURGUNDY])
var _trim := _fixed_finish(Color("#c29658"))
var _steel := _fixed_finish(Color("#3f3633"), 0.88, 0.72)
var _guards := _fixed_finish(Color("#37302d"), 0.88, 0.0, true)
var _leather := _fixed_finish(Color("#351f1c"), 0.62)
var _piping := _fixed_finish(Color("#6a4334"))
var _ash := _fixed_finish(Color("#82542f"))
var _rubber := _fixed_finish(Color("#232221"), 0.91)
var _brass := _fixed_finish(Color("#b68c4e"), 0.33, 0.62)
var _glass := G.solid_material(Color("#eed39a"))
var _brake_glass := G.solid_material(Color("#501315"))
var _headlight_beams: Array[SpotLight3D] = []
var _front: Array[Node3D] = []
var _axles: Array[Node3D] = []
var _radii: Array[float] = []
var _spokes: Array[Node3D] = []
var _bolts: Array[Node3D] = []
var _roll_frame := -1
var _frame_arc := PackedFloat64Array([0.0, 0.0, 0.0, 0.0])
var _tiller: Node3D
var _pivots: Array[Node3D] = []
var _body_parts: Array[Node3D] = []
var _body_poses: Array[Transform3D] = []


func _ready() -> void:
	_lacquer.roughness = 0.32
	_glass.emission_enabled = true
	_glass.emission = Color("#ffc279")
	_glass.emission_energy_multiplier = 0.0
	_brake_glass.emission_enabled = true
	_brake_glass.emission = Color("#ff291d")
	_brake_glass.emission_energy_multiplier = 0.0
	if racing:
		_racing_lacquer = Coachwork.material(COLORS[Paint.GREEN], 0, 0.32, 0.22)
		_racing_ash = Coachwork.material(Color("#795331"), 2, 0.54)
		Coachwork.build(self, _racing_lacquer, _racing_ash)
		_build_tiller(Vector3(-0.30, 0.86, -0.72))
	else:
		_build_body()
	for side: float in [-1.0, 1.0]:
		if racing:
			_lantern(Vector3(side * 0.49, 0.94, -1.32))
		var rear_mount := Vector3(side * 0.48, 0.73, 1.40) if racing else Vector3(side * 0.56, 0.88, 1.36)
		_brake_lantern(rear_mount)
	# Compact rigid parts before collecting the suspension transform targets.
	# The tiller, wheels, lights and externally referenced paint/lens nodes stay independent.
	var fixed_surfaces := [_steel, _brass, _ash, _trim, _piping, _leather, _lacquer]
	RigidBatches.compact(self, _tiller, fixed_surfaces)
	for node in get_children():
		var part := node as Node3D
		_body_parts.append(part)
		_body_poses.append(part.transform)
	var underframe := G.group(self, "FixedUnderframe")
	_build_chassis(underframe)
	for front in [true, false]:
		var z := front_axle() if front else rear_axle()
		var radius := (0.46 if front else 0.51) if racing else (FRONT_RADIUS if front else REAR_RADIUS)
		_cylinder(underframe, "Axle", Vector3(0, radius, z), 0.045, 1.56, _steel).rotation.z = PI / 2.0
		for side in [-1.0, 1.0]:
			_wheel(Vector3(side * TRACK, radius, z), radius, front)
			if not racing:
				_fender(underframe, side, radius, z)
	RigidBatches.compact(underframe, null, fixed_surfaces)


func set_paint(paint: Paint) -> void:
	_lacquer.albedo_color = COLORS[paint]
	if _racing_lacquer:
		_racing_lacquer.set_shader_parameter(&"tint", COLORS[paint])


func set_headlights(enabled: bool) -> void:
	headlights_on = enabled
	_glass.emission_energy_multiplier = 2.8 if enabled else 0.0
	for light in _headlight_beams:
		light.visible = enabled


func set_brake_lights(enabled: bool) -> void:
	if brake_lights_on == enabled:
		return
	brake_lights_on = enabled
	_brake_glass.emission_energy_multiplier = 3.2 if enabled else 0.0


func driver_seat() -> Vector3:
	return RACE_SEAT if racing else DRIVER_SEAT


func front_axle() -> float:
	return RACE_FRONT_AXLE if racing else FRONT_AXLE


func rear_axle() -> float:
	return RACE_REAR_AXLE if racing else REAR_AXLE


func wheelbase() -> float:
	return rear_axle() - front_axle()


func animate_running_gear(distance: float, steering: float, rear_locked := false) -> void:
	var rolling_wheels := _front.size() if rear_locked else _axles.size()
	for index in rolling_wheels:
		_roll(index, -distance / _radii[index])
	var curvature := tan(steering) / wheelbase()
	for pivot in _front:
		var wheel_angle := atan2(tan(steering), 1.0 + pivot.position.x * curvature)
		pivot.rotation.y = wheel_angle
	_tiller.rotation.y = steering * 0.7


func animate_suspension(attitude: Vector3, offsets: PackedFloat32Array, tyre_health: PackedFloat32Array) -> void:
	var pose := Transform3D(Basis.from_euler(Vector3(attitude.x, 0, attitude.z)), Vector3.UP * attitude.y)
	for index in _body_parts.size():
		_body_parts[index].transform = pose * _body_poses[index]
	for index in _pivots.size():
		var pivot := _pivots[index]
		pivot.position.y = _radii[index] + offsets[index]
		pivot.rotation.z = (1.0 - tyre_health[index]) * (0.16 if index % 2 else -0.16)


func animate_wheels(speeds: PackedFloat32Array, steering: float, lock: float, delta: float) -> void:
	animate_running_gear(0.0, steering)
	for index in _axles.size():
		var roll := speeds[index] * (1.0 - smoothstep(0.0, 0.55, lock) if index >= 2 else 1.0)
		_roll(index, -roll * delta / _radii[index])


# A regular twelve-spoke wheel appears to turn backwards past 15 degrees per
# displayed frame. Ease only its repeating detail towards 13 degrees. The tyre,
# felloe and hub still roll through the complete signed distance.
static func _spoke_step(arc: float) -> float:
	var excess := absf(arc) - TRUE_STEP
	if excess <= 0.0:
		return arc
	return signf(arc) * (TRUE_STEP + STEP_MARGIN * excess / (STEP_MARGIN + excess))


func _roll(index: int, arc: float) -> void:
	if arc == 0.0:
		return
	_axles[index].rotate_x(arc)
	# Several physics ticks can precede one render, and distant AI can deliver
	# multiple ticks of travel at once. Apply the limit once to the total.
	var frame := Engine.get_process_frames()
	if frame != _roll_frame:
		_roll_frame = frame
		_frame_arc.fill(0.0)
	var before := _frame_arc[index]
	var after := before + arc
	_frame_arc[index] = after
	if absf(before) <= TRUE_STEP and absf(after) <= TRUE_STEP:
		return
	var correction := _spoke_step(after) - _spoke_step(before) - arc
	var axis := _spokes[index].basis.y
	var offset := Basis(Vector3.RIGHT, atan2(axis.z, axis.y) + correction)
	_spokes[index].basis = offset
	_bolts[index].basis = offset


func _build_chassis(parent: Node3D) -> void:
	for side: float in [-1.0, 1.0]:
		G.box(parent, "ChassisRail", Vector3(side * 0.53, 0.53, 0.02), Vector3(0.083, 0.105, 2.67), _steel)
		for axle: float in [front_axle(), rear_axle()]:
			G.box(parent, "AxleSaddle", Vector3(side * 0.53, 0.48, axle), Vector3(0.13, 0.12, 0.19), _steel)
			for offset: float in [-0.058, 0.058]:
				_cylinder(parent, "SpringClamp", Vector3(side * 0.53, 0.49, axle + offset), 0.018, 0.17, _brass)
		_cylinder(parent, "BrakeLinkage", Vector3(side * 0.62, 0.48, 0.45), 0.014, 1.18, _steel).rotation.x = PI * 0.5
		_cylinder(parent, "BrakeDrum", Vector3(side * 0.69, 0.51 if racing else REAR_RADIUS, rear_axle()),
				0.19, 0.08, _steel).rotation.z = PI * 0.5
	_cylinder(parent, "SteeringTieRod", Vector3(0, 0.46 if racing else FRONT_RADIUS, front_axle() + 0.13),
			0.017, 1.38, _steel).rotation.z = PI * 0.5


func _build_body() -> void:
	G.box(self, "TimberFrame", Vector3(0, 0.61, 0.01), Vector3(1.34, 0.14, 2.60), _steel)
	G.beveled_panel(self, "PaintedBodyTub", Vector3(0, 0.82, 0.20), Vector3(1.30, 0.43, 1.95), 0.065, _lacquer)
	G.box(self, "Footboard", Vector3(0, 0.74, -1.06), Vector3(1.17, 0.13, 0.84), _ash)
	G.box(self, "FrontApron", Vector3(0, 0.87, -1.47), Vector3(1.20, 0.23, 0.085), _lacquer)
	G.box(self, "DashBoard", Vector3(0, 1.025, -0.94), Vector3(1.25, 0.44, 0.078), _lacquer)
	G.box(self, "DashBrassEdge", Vector3(0, 1.249, -0.94), Vector3(1.25, 0.027, 0.087), _trim)
	G.box(self, "RearLocker", Vector3(0, 0.97, 1.11), Vector3(1.18, 0.40, 0.49), _lacquer)
	G.box(self, "LockerLid", Vector3(0, 1.173, 1.11), Vector3(1.21, 0.06, 0.51), _steel)
	G.beveled_panel(self, "BenchCushion", Vector3(0, 1.10, 0.35), Vector3(1.22, 0.20, 0.62), 0.045, _leather)
	var seat := G.group(self, "BenchBack", Vector3(0, 1.35, 0.67))
	seat.rotation.x = 0.18
	G.beveled_panel(seat, "UpholsteredBack", Vector3.ZERO, Vector3(1.24, 0.47, 0.15), 0.035, _leather)
	G.box(seat, "TopPiping", Vector3(0, 0.234, -0.015), Vector3(1.23, 0.033, 0.13), _piping)
	var buttons: Array[Transform3D] = []
	for index in 7:
		var x := -0.51 + index * 0.17
		G.box(seat, "LeatherPleat", Vector3(x, 0.0, -0.078), Vector3(0.021, 0.40, 0.017), _piping)
		buttons.append(G.box_transform(Vector3(x, 0.067, -0.09), Vector3(0.033, 0.032, 0.017)))
	G.batch(seat, "TuftButtons", BoxMesh.new(), _leather, buttons)
	for side in [-1.0, 1.0]:
		var x: float = side * 0.65
		G.box(self, "SidePanelBead", Vector3(x, 0.95, 0.20), Vector3(0.018, 0.022, 1.75), _trim)
		G.box(self, "LowerWoodMolding", Vector3(x - side * 0.022, 0.68, 0.20), Vector3(0.038, 0.035, 1.76), _steel)
		for axle: float in [FRONT_AXLE, REAR_AXLE]:
			for leaf in 3:
				var spring := G.box(self, "LeafSpring", Vector3(side * 0.51, 0.47 + leaf * 0.027, axle),
						Vector3(0.069, 0.026, 0.57 - leaf * 0.12), _steel)
				spring.rotation.x = (0.15 if leaf == 0 else 0.06) * signf(axle)
		G.box(self, "KickStep", Vector3(side * 0.74, 0.51, -0.30), Vector3(0.27, 0.065, 0.57), _steel)
		G.box(self, "LeatherArmrest", Vector3(side * 0.57, 1.26, 0.43), Vector3(0.11, 0.11, 0.50), _leather)
		for offset in [0.22, 0.63]:
			G.box(self, "SeatIron", Vector3(side * 0.58, 1.16, offset), Vector3(0.047, 0.25, 0.055), _steel)
		_lantern(Vector3(side * 0.63, 1.28, -0.98))
	_cylinder(self, "ExposedRearPowerUnit", Vector3(0.18, 0.57, 0.89), 0.20, 0.60, _steel).rotation.z = PI / 2.0
	_cylinder(self, "Flywheel", Vector3(0.43, 0.55, 0.93), 0.245, 0.085, _ash).rotation.z = PI / 2.0
	_cylinder(self, "BrassTank", Vector3(0.0, 0.85, 1.38), 0.11, 0.76, _brass).rotation.z = PI / 2.0
	_build_tiller(Vector3(-0.31, 1.11, -0.81))


func _build_tiller(at: Vector3) -> void:
	_tiller = G.group(self, "SteeringTiller", at)
	_cylinder(_tiller, "TillerPost", Vector3(0, 0.19, 0), 0.024, 0.38, _brass)
	var lever := _cylinder(_tiller, "TillerReach", Vector3(0, 0.35, 0.34), 0.021, 0.71, _steel)
	lever.rotation.x = PI * 0.50
	_cylinder(_tiller, "WoodGrip", Vector3(0, 0.36, 0.69), 0.036, 0.24, _ash).rotation.z = PI / 2.0


func _wheel(at: Vector3, radius: float, front: bool) -> void:
	var pivot := G.group(self, "SteeringPivot" if front else "RearWheel", at)
	_pivots.append(pivot)
	var wheel := G.group(pivot, "WheelSpin")
	if front:
		_front.append(pivot)
	_axles.append(wheel)
	_radii.append(radius)
	if racing:
		Coachwork.attach_tyre(wheel, radius, front)
	else:
		var tire := _rim(radius - 0.072, radius, 40, 10)
		G.mesh_part(wheel, "SolidRubberTyre", Vector3.ZERO, tire, _rubber).rotation.z = PI / 2.0
	var felloe := _rim(radius - 0.102, radius - 0.040, 90 if racing else 40, 8)
	G.mesh_part(wheel, "PaintedFelloe", Vector3.ZERO, felloe, _lacquer).rotation.z = PI / 2.0
	var spokes: Array[Transform3D] = []
	var length := radius - 0.135
	for index in SPOKE_COUNT:
		var turn := Basis(Vector3.RIGHT, SPOKE_PITCH * index)
		spokes.append(Transform3D(turn.scaled_local(Vector3(0.036, length, 0.033)),
				turn * Vector3(0, length * 0.5 + 0.059, 0)))
	if racing:
		var spoke := CylinderMesh.new()
		spoke.top_radius = 0.41
		spoke.bottom_radius = 0.59
		spoke.height = 1.0
		spoke.radial_segments = 8
		G.batch(wheel, "TaperedAshSpokes", spoke, _racing_ash, spokes)
	else:
		G.batch(wheel, "AshSpokes", BoxMesh.new(), _ash, spokes)
	var batch := wheel.get_node("TaperedAshSpokes" if racing else "AshSpokes") as MultiMeshInstance3D
	if racing:
		batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_spokes.append(batch)
	_cylinder(wheel, "IronHub", Vector3.ZERO, 0.087, 0.15, _steel).rotation.z = PI / 2.0
	var outside := signf(at.x)
	_cylinder(wheel, "BrassHubCap", Vector3(outside * 0.084, 0, 0), 0.051, 0.034, _brass).rotation.z = PI / 2.0

	var bolts: Array[Transform3D] = []
	for index in 6:
		var angle := TAU * index / 6.0
		bolts.append(G.box_transform(Vector3(outside * 0.082, cos(angle) * 0.068, sin(angle) * 0.068),
				Vector3(0.021, 0.017, 0.017)))
	G.batch(wheel, "HubBolts", BoxMesh.new(), _brass, bolts)
	_bolts.append(wheel.get_node("HubBolts") as MultiMeshInstance3D)


func _fender(parent: Node3D, side: float, wheel_radius: float, z: float) -> void:
	var radius := wheel_radius + 0.075
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 24:
		var a := lerpf(-1.16, 1.06, i / 24.0)
		var b := lerpf(-1.16, 1.06, (i + 1) / 24.0)
		var start := Vector3(side * TRACK, wheel_radius + radius * cos(a), z + radius * sin(a))
		var finish := Vector3(side * TRACK, wheel_radius + radius * cos(b), z + radius * sin(b))
		var width := Vector3.RIGHT * 0.102
		for vertex in [start - width, finish - width, start + width, start + width, finish - width, finish + width]:
			surface.add_vertex(vertex)
	surface.generate_normals()
	G.mesh_part(parent, "SweptMudguard", Vector3.ZERO, surface.commit(), _guards)
	for angle in [-0.93, 0.87]:
		var top := Vector3(side * (TRACK - 0.082), wheel_radius + radius * cos(angle) - 0.014,
				z + radius * sin(angle))
		var anchor := Vector3(side * 0.56, 0.64, top.z)
		var support := _cylinder(parent, "MudguardStay", (anchor + top) * 0.5, 0.013, anchor.distance_to(top), _steel)
		support.basis = Basis(Vector3.FORWARD, atan2(top.x - anchor.x, top.y - anchor.y))


func _lantern(at: Vector3) -> void:
	var lamp := G.group(self, "BrassCarriageLantern", at)
	G.box(lamp, "LampBracket", Vector3(0, -0.15, 0.06), Vector3(0.046, 0.19, 0.09), _steel)
	G.box(lamp, "BrassCase", Vector3.ZERO, Vector3(0.161, 0.208, 0.125), _brass)
	G.box(lamp, "AmberLens", Vector3(0, 0.008, -0.066), Vector3(0.122, 0.143, 0.015), _glass)
	G.box(lamp, "LampBrow", Vector3(0, 0.092, -0.015), Vector3(0.18, 0.034, 0.158), _brass)
	_cylinder(lamp, "ChimneyVent", Vector3(0, 0.141, 0), 0.042, 0.080, _brass)
	_cylinder(lamp, "VentCap", Vector3(0, 0.187, 0), 0.058, 0.022, _brass)
	if has_headlight_beams:
		var beam := SpotLight3D.new()
		beam.name = "HeadlightBeam"
		beam.position = Vector3(0, 0.008, -0.10)
		beam.rotation_degrees.x = -6.0
		beam.light_color = Color("#ffe4b9")
		beam.light_energy = 5.2
		beam.spot_range = 36.0
		beam.spot_attenuation = 0.8
		beam.spot_angle = 28.0
		beam.visible = false
		lamp.add_child(beam)
		_headlight_beams.append(beam)


func _brake_lantern(at: Vector3) -> void:
	var lamp := G.group(self, "RearBrakeLantern", at)
	G.box(lamp, "BrassCase", Vector3.ZERO, Vector3(0.13, 0.14, 0.11), _brass)
	G.box(lamp, "RedLens", Vector3(0, 0.005, 0.06), Vector3(0.094, 0.098, 0.02), _brake_glass)


func _cylinder(parent: Node3D, title: String, center: Vector3, radius: float, height: float,
		material: Material) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 12
	return G.mesh_part(parent, title, center, mesh, material)


static func _fixed_finish(color: Color, roughness := 0.88, metallic := 0.0,
		double_sided := false) -> StandardMaterial3D:
	var key := [color, roughness, metallic, double_sided]
	if not _fixed_finishes.has(key):
		var material := G.solid_material(color)
		material.roughness = roughness
		material.metallic = metallic
		if double_sided:
			material.cull_mode = BaseMaterial3D.CULL_DISABLED
		_fixed_finishes[key] = material
	return _fixed_finishes[key]


static func _rim(inner: float, outer: float, rings: int, segments: int) -> TorusMesh:
	var key := [inner, outer, rings, segments]
	if not _rims.has(key):
		var mesh := TorusMesh.new()
		mesh.inner_radius = inner
		mesh.outer_radius = outer
		mesh.rings = rings
		mesh.ring_segments = segments
		_rims[key] = mesh
	return _rims[key]
