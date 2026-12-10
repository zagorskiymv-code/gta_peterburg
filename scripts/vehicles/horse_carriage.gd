extends Node3D

const GameAudio = preload("res://scripts/audio/audio_manager.gd")

const G = preload("res://scripts/world/district_geometry.gd")
const SectionMesh = preload("res://scripts/world/section_mesh.gd")
const Horse = preload("res://scripts/vehicles/horse_visual.gd")
const Wardrobe = preload("res://scripts/npc/citizen_wardrobe.gd")
const Citizen = preload("res://scripts/npc/citizen_npc.gd")
const TrafficAgent = preload("res://scripts/systems/traffic_agent.gd")
const DRIVER := preload("res://scenes/npc/citizen_npc.tscn")

static var _coach_body: ArrayMesh
static var _mudguards: Dictionary = {}

var livery := 0
var _wood := G.solid_material(Color("#644533"))
var _iron := G.solid_material(Color("#2e2f31"))
var _leather := G.solid_material(Color("#482b28"))
var _brass := G.solid_material(Color("#bf975c"))
var _paint: StandardMaterial3D
var _horse: Horse
var _coachman: Citizen
var _wheels: Array[Node3D] = []
var _wheel_radius: Array[float] = []
var _reins: Array[MeshInstance3D] = []
var _shafts: Array[MeshInstance3D] = []
var _previous := Vector3.ZERO
var _heading := 0.0
var _bend := 0.0
var _audio_creak := 0.0
var _visual_time := 0.0
var _visual_travel := 0.0
@onready var _agent := get_parent() as TrafficAgent


func _ready() -> void:
	var colors := ["#354541", "#694030", "#343f54", "#4b3035"]
	_paint = G.solid_material(Color(colors[livery % colors.size()]))
	_paint.roughness = 0.43
	_wood.roughness = 0.78
	_iron.metallic = 0.64
	_iron.roughness = 0.65
	_leather.roughness = 0.75
	_brass.metallic = 0.70
	_brass.roughness = 0.48
	var coach := G.group(self, "OpenCoach")
	G.box(coach, "SprungUnderframe", Vector3(0, 0.53, 1.20), Vector3(1.36, 0.15, 2.33), _iron)
	if _coach_body == null:
		_coach_body = SectionMesh.build([
			Vector4(0.963, 0.80, 0.001, 0.001), Vector4(0.985, 0.797, 0.60, 0.145),
			Vector4(1.08, 0.786, 0.686, 0.209), Vector4(1.52, 0.777, 0.700, 0.230),
			Vector4(1.95, 0.778, 0.695, 0.236), Vector4(2.16, 0.788, 0.662, 0.216),
			Vector4(2.24, 0.802, 0.579, 0.185), Vector4(2.28, 0.81, 0.001, 0.001)], 24)
	G.mesh_part(coach, "PassengerBox", Vector3.ZERO, _coach_body, _paint)
	G.box(coach, "PassengerFloor", Vector3(0, 0.75, 0.97), Vector3(1.31, 0.09, 1.24), _wood)
	G.box(coach, "PassengerBench", Vector3(0, 1.03, 1.84), Vector3(1.27, 0.19, 0.61), _leather)
	var back := G.box(coach, "PaddedRearBackrest", Vector3(0, 1.26, 2.10), Vector3(1.36, 0.47, 0.16), _leather)
	back.rotation.x = 0.15
	G.box(coach, "FoldedLeatherHood", Vector3(0, 1.39, 2.20), Vector3(1.37, 0.21, 0.24), _iron)
	for index in 4:
		G.box(coach, "HoodFold", Vector3(0, 1.33 + index * 0.041, 2.32),
				Vector3(1.39 - index * 0.045, 0.018, 0.035), _leather)
	G.box(coach, "CoachmanBox", Vector3(0, 0.93, 0.63), Vector3(1.16, 0.55, 0.50), _paint)
	G.box(coach, "CoachmanCushion", Vector3(0, 1.24, 0.64), Vector3(1.16, 0.15, 0.48), _leather)
	G.box(coach, "CoachmanBack", Vector3(0, 1.38, 0.89), Vector3(1.17, 0.32, 0.09), _paint)
	G.box(coach, "Footboard", Vector3(0, 0.99, 0.03), Vector3(1.20, 0.12, 0.59), _wood)
	G.box(coach, "LeatherDash", Vector3(0, 1.09, -0.21), Vector3(1.25, 0.29, 0.10), _iron)

	for side: float in [-1.0, 1.0]:
		G.box(coach, "Pinstripe", Vector3(side * 0.673, 0.888, 1.60), Vector3(0.024, 0.010, 1.06), _brass)
		G.box(coach, "PassengerStep", Vector3(side * 0.75, 0.49, 1.14), Vector3(0.23, 0.07, 0.43), _iron)
		G.box(coach, "BenchSide", Vector3(side * 0.655, 1.05, 1.76), Vector3(0.10, 0.25, 0.68), _paint)
		G.box(coach, "LampCase", Vector3(side * 0.60, 1.25, -0.12), Vector3(0.16, 0.23, 0.13), _brass)
		G.box(coach, "LampGlass", Vector3(side * 0.60, 1.26, -0.19), Vector3(0.115, 0.15, 0.024),
				G.solid_material(Color("#e2bb77")))
		_wheel(Vector3(side * 0.79, 0.40, 0.47), 0.40)
		_wheel(Vector3(side * 0.79, 0.55, 1.97), 0.55)
		G.mesh_part(coach, "FrontSplashGuard", Vector3(side * 0.79, 0.40, 0.47), _mudguard(0.47), _iron)
		G.mesh_part(coach, "RearSplashGuard", Vector3(side * 0.79, 0.55, 1.97), _mudguard(0.62), _iron)
		var rail := G.box(coach, "StepHanger", Vector3(side * 0.665, 0.56, 1.14),
				Vector3(0.044, 0.28, 0.054), _iron)
		rail.rotation.z = side * 0.28
		_shafts.append(G.box(self, "WoodenShaft", Vector3.ZERO, Vector3.ONE, _wood))
		_reins.append(G.box(self, "LeatherRein", Vector3.ZERO, Vector3.ONE, _iron))

	_horse = Horse.new()
	_horse.name = "HarnessHorse"
	_horse.coat_index = livery
	_horse.harnessed = true
	_horse.position.z = -1.41
	add_child(_horse)
	_coachman = DRIVER.instantiate()
	_coachman.name = "Coachman"
	_coachman.outfit = Wardrobe.Outfit.COACHMAN
	add_child(_coachman)
	_coachman.seat_in(get_parent() as PhysicsBody3D, Vector3(-0.10, 1.34, 0.66))
	_previous = global_position
	_heading = global_rotation.y
	_links()


func _physics_process(delta: float) -> void:
	var distance := _previous.distance_to(global_position)
	var yaw := angle_difference(_heading, global_rotation.y)
	var turn := clampf(yaw / maxf(distance, 0.05) * 0.42, -0.14, 0.14)
	_bend = lerpf(_bend, turn, 1.0 - exp(-delta * 6.0))
	_visual_time += delta
	_visual_travel += distance
	if not is_instance_valid(_agent) or _agent.visual_update_due() or _coachman.visual.is_damage_reacting():
		_horse.rotation.y = _bend
		_horse.animate_gait(_visual_time, _visual_travel)
		if not _coachman.health.is_dead():
			_coachman.visual.pose_seated(_bend, _visual_time)
		for index in _wheels.size():
			_wheels[index].rotate_x(-_visual_travel / _wheel_radius[index])
		_links()
		_visual_time = 0.0
		_visual_travel = 0.0

	var speed := minf(distance / maxf(delta, 0.001), 12.0)
	if GameAudio.instance.audible(global_position, 55.0):
		GameAudio.instance.set_loop(&"wheel", self, minf(speed * 0.027, 0.22), 0.75 + speed * 0.064)
		if speed > 0.65 and _audio_creak <= 0.0:
			GameAudio.instance.play_event(&"creak", self, global_position, -13.0 + speed, &"Vehicles")
			_audio_creak = GameAudio.instance.rng.randf_range(0.9, 2.3)
	_audio_creak -= delta
	_previous = global_position
	_heading = global_rotation.y


func _links() -> void:
	for index in 2:
		var side := -1.0 if index == 0 else 1.0
		_beam(_shafts[index], Vector3(side * 0.48, 0.62, 0.33),
				to_local(_horse.shaft_attachment(index).global_position), 0.057)
		var grip := _coachman.visual.rein_grip(index) as Marker3D
		_beam(_reins[index], to_local(grip.global_position),
				to_local(_horse.bit_attachment(index).global_position), 0.013)


func _beam(part: MeshInstance3D, a: Vector3, b: Vector3, width: float) -> void:
	part.transform = Transform3D(Basis.looking_at((b - a).normalized()).scaled_local(
			Vector3(width, width, a.distance_to(b))), (a + b) * 0.5)


func _mudguard(radius: float) -> ArrayMesh:
	if not _mudguards.has(radius):
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		for index in 12:
			var a := lerpf(-1.07, 1.07, float(index) / 12.0)
			var b := lerpf(-1.07, 1.07, float(index + 1) / 12.0)
			var u := Vector3(0, cos(a), sin(a))
			var v := Vector3(0, cos(b), sin(b))
			var lip := Vector3.RIGHT * 0.115
			var top_a := u * radius
			var top_b := v * radius
			var edge_a := u * (radius - 0.036)
			var edge_b := v * (radius - 0.036)
			surface.add_triangle_fan(PackedVector3Array([top_a - lip, top_a + lip, top_b + lip, top_b - lip]))
			surface.add_triangle_fan(PackedVector3Array([edge_a - lip, top_a - lip, top_b - lip, edge_b - lip]))
			surface.add_triangle_fan(PackedVector3Array([edge_a + lip, edge_b + lip, top_b + lip, top_a + lip]))
		surface.generate_normals()
		_mudguards[radius] = surface.commit()
	return _mudguards[radius]


func _wheel(at: Vector3, radius: float) -> void:
	var pivot := G.group(self, "Wheel", at)
	var ring := TorusMesh.new()
	ring.inner_radius = radius - 0.033
	ring.outer_radius = radius
	ring.rings = 22
	ring.ring_segments = 5
	G.mesh_part(pivot, "IronTyre", Vector3.ZERO, ring, _iron).rotation.z = PI * 0.5
	var felloe := TorusMesh.new()
	felloe.inner_radius = radius - 0.077
	felloe.outer_radius = radius - 0.014
	felloe.rings = 22
	felloe.ring_segments = 5
	G.mesh_part(pivot, "WoodenFelloe", Vector3.ZERO, felloe, _wood).rotation.z = PI * 0.5
	var spokes: Array[Transform3D] = []
	var length := radius - 0.084
	for index in 12:
		var turn := Basis(Vector3.RIGHT, TAU * index / 12.0)
		spokes.append(Transform3D(turn.scaled_local(Vector3(0.028, length, 0.028)),
				turn * Vector3(0, length * 0.5 + 0.040, 0)))
	G.batch(pivot, "WoodSpokes", BoxMesh.new(), _wood, spokes)
	var hub := CylinderMesh.new()
	hub.radial_segments = 10
	hub.top_radius = 0.083
	hub.bottom_radius = 0.083
	hub.height = 0.145
	G.mesh_part(pivot, "Hub", Vector3.ZERO, hub, _brass).rotation.z = PI * 0.5
	_wheels.append(pivot)
	_wheel_radius.append(radius)
