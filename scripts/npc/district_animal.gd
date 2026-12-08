extends Node3D

const G = preload("res://scripts/world/district_geometry.gd")
const SectionMesh = preload("res://scripts/world/section_mesh.gd")
const CoatSurface = preload("res://materials/characters/animal_coat.gdshader")

enum Activity { WALK, SIT, LIE }

static var _oval_mesh: SphereMesh
static var _bodies: Dictionary = {}
static var _tails: Dictionary = {}

var _cat: bool
var _striped: bool
var _coat: StandardMaterial3D
var _markings: StandardMaterial3D
var _dark := G.solid_material(Color("#292220"))
var _body: Node3D
var _head: Node3D
var _tail: Node3D
var _legs: Array[Node3D] = []
var _shins: Array[Node3D] = []
var _paws: Array[Node3D] = []
var _rng := RandomNumberGenerator.new()
var _home: Vector3
var _target: Vector3
var _radius: float
var _activity := Activity.SIT
var _next_rest := Activity.LIE
var _remaining := 0.0
var _phase := 0.0
var _sit := 0.0
var _lie := 0.0
var _grounded := false


func configure(at: Vector3, cat: bool, coat: Color, markings: Color, radius: float, seed_value: int) -> void:
	position = at
	_home = at
	_cat = cat
	_radius = radius
	_rng.seed = seed_value
	rotation.y = _rng.randf_range(-PI, PI)
	_coat = G.solid_material(coat)
	_markings = G.solid_material(markings)
	_coat.roughness = 0.88
	_markings.roughness = 0.92
	_dark.roughness = 0.67
	_striped = cat and seed_value % 3 != 0 and coat.get_luminance() > 0.095
	if seed_value % 2 == 0:
		_activity = Activity.LIE
		_next_rest = Activity.SIT
	_sit = float(_activity == Activity.SIT)
	_lie = float(_activity == Activity.LIE)
	_remaining = _rng.randf_range(0.8, 3.5)
	_build_animal()
	_animate(0.0, false)


func _physics_process(delta: float) -> void:
	if not _grounded:
		var ground := _ground_at(_home)
		if ground.is_empty():
			queue_free()
			return
		_home.y = ground.position.y
		global_position = _home
		_grounded = true

	var camera := get_viewport().get_camera_3d()
	if camera == null or camera.global_position.distance_squared_to(global_position) > 95.0 * 95.0:
		return

	_remaining -= delta
	if _remaining <= 0.0:
		_choose_activity()
	var walking := _activity == Activity.WALK and _walk(delta)
	_animate(delta, walking)


func _choose_activity() -> void:
	if _activity == Activity.WALK:
		_activity = _next_rest
		_next_rest = Activity.LIE if _next_rest == Activity.SIT else Activity.SIT
		_remaining = _rng.randf_range(4.0, 10.0)
		return

	for attempt in 8:
		var angle := _rng.randf_range(0.0, TAU)
		var target := _home + Vector3(cos(angle), 0, sin(angle)) * _rng.randf_range(_radius * 0.35, _radius)
		var offset := target - global_position
		offset.y = 0.0
		if offset.length_squared() < 0.65 * 0.65:
			continue
		var distance := minf(offset.length(), 1.15)
		var direction := offset.normalized()
		if _blocked(direction, distance) or _ground_at(global_position + direction * distance).is_empty():
			continue
		_target = target
		_activity = Activity.WALK
		_remaining = _rng.randf_range(4.0, 9.0)
		return
	_remaining = 1.0


func _walk(delta: float) -> bool:
	var offset := _target - global_position
	offset.y = 0.0
	if offset.length_squared() < 0.09:
		_remaining = 0.0
		return false
	var direction := offset.normalized()
	rotation.y = rotate_toward(rotation.y, atan2(-direction.x, -direction.z), delta * 5.2)
	if -basis.z.dot(direction) < 0.88 or _sit + _lie > 0.22:
		return false

	var candidate := global_position + direction * delta * (0.77 if _cat else 1.07)
	var ground := _ground_at(candidate)
	if ground.is_empty() or absf(ground.position.y - global_position.y) > 0.13 \
			or _blocked(direction, 0.43 if _cat else 0.62):
		_remaining = 0.0
		return false
	candidate.y = ground.position.y
	global_position = candidate
	return true


func _blocked(direction: Vector3, reach: float) -> bool:
	var start := global_position + Vector3.UP * (0.20 if _cat else 0.32)
	return not _ray(start, start + direction * reach, 7).is_empty()


func _ground_at(at: Vector3) -> Dictionary:
	return _ray(at + Vector3.UP * 0.45, at - Vector3.UP * 0.45, 1)


func _ray(from: Vector3, to: Vector3, mask: int) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to, mask)
	return get_world_3d().direct_space_state.intersect_ray(query)


func _animate(delta: float, walking: bool) -> void:
	_sit = move_toward(_sit, float(_activity == Activity.SIT), delta * 2.4)
	_lie = move_toward(_lie, float(_activity == Activity.LIE), delta * 2.1)
	_phase = fposmod(_phase + delta * (12.0 if walking else 2.0), TAU)
	var gait := float(walking)
	_body.position.y = 0.534 - 0.179 * _sit - 0.291 * _lie + 0.012 * sin(_phase * 2.0) * gait
	_body.rotation.x = 0.42 * _sit
	_body.rotation.z = sin(_phase) * 0.029 * gait
	_head.rotation.x = -0.33 * _sit - 0.16 * _lie + sin(_phase) * 0.05
	_head.rotation.y = sin(_phase) * 0.18 * (1.0 - gait)
	_tail.rotation.x = -0.30 * _sit + 0.57 * _lie
	_tail.rotation.y = 0.75 * _sit + 0.85 * _lie + sin(_phase) * (0.15 + 0.24 * gait)
	var torso_inverse := _body.transform.affine_inverse()
	for index in _legs.size():
		var front := index < 2
		var cycle := _phase + (0.0 if index in [0, 3] else PI)
		var hip := _legs[index].position
		var foot := Vector3(hip.x, 0.057 + 0.057 * maxf(0.0, cos(cycle)) * gait,
				hip.z - 0.08 * sin(cycle) * gait
				+ (-0.075 if front else -0.15) * _sit + (-0.20 if front else -0.03) * _lie)
		_pose_leg(index, torso_inverse * foot - hip, -1.0 if front else 1.0)


func _pose_leg(index: int, reach: Vector3, bend: float) -> void:
	const UPPER := 0.20
	const LOWER := 0.207
	var distance := clampf(Vector2(reach.y, reach.z).length(), 0.045, UPPER + LOWER - 0.001)
	var hip_angle := acos(clampf((UPPER * UPPER + distance * distance - LOWER * LOWER) /
			(2.0 * UPPER * distance), -1.0, 1.0))
	var knee_angle := acos(clampf((distance * distance - UPPER * UPPER - LOWER * LOWER) /
			(2.0 * UPPER * LOWER), -1.0, 1.0))
	_legs[index].rotation.x = atan2(-reach.z, -reach.y) + bend * hip_angle
	_shins[index].rotation.x = -bend * knee_angle
	_paws[index].rotation.x = -_shins[index].rotation.x - _legs[index].rotation.x - _body.rotation.x


func _build_animal() -> void:
	var model := G.group(self, "AnimalModel")
	model.scale = Vector3(0.65, 0.65, 0.72) if _cat else Vector3.ONE
	_body = G.group(model, "Torso", Vector3(0, 0.55, 0))
	var fur := ShaderMaterial.new()
	fur.shader = CoatSurface
	fur.set_shader_parameter(&"coat", _coat.albedo_color)
	fur.set_shader_parameter(&"marking", _markings.albedo_color)
	fur.set_shader_parameter(&"stripes", 0.32 if _striped else 0.0)
	fur.set_shader_parameter(&"countershade", 0.64 if _cat else 0.36)
	if not _bodies.has(_cat):
		var waist := 0.125 if _cat else 0.14
		_bodies[_cat] = SectionMesh.build([
			Vector4(-0.49, 0.10, 0.002, 0.002), Vector4(-0.41, 0.07, 0.107, 0.123),
			Vector4(-0.31, 0.015, 0.162, 0.188), Vector4(-0.19, 0.0, 0.172, 0.18),
			Vector4(0.04, 0.009, waist, 0.145), Vector4(0.16, 0.022, 0.145, 0.148),
			Vector4(0.27, 0.006, 0.168, 0.174), Vector4(0.38, 0.025, 0.119, 0.135),
			Vector4(0.438, 0.046, 0.002, 0.002)])
	G.mesh_part(_body, "ContinuousTorso", Vector3.ZERO, _bodies[_cat], fur)
	_head = G.group(_body, "Head", Vector3(0, 0.19, -0.37))
	_oval(_head, "Skull", Vector3.ZERO, Vector3(0.29, 0.275 if _cat else 0.31, 0.32), _coat)
	var muzzle_depth := 0.14 if _cat else 0.27
	_oval(_head, "Muzzle", Vector3(0, -0.064, -0.14), Vector3(
			0.168 if _cat else 0.21, 0.111 if _cat else 0.15, muzzle_depth), _markings)
	_oval(_head, "Nose", Vector3(0, -0.035, -0.14 - muzzle_depth * 0.47),
			Vector3(0.071, 0.045, 0.044) if _cat else Vector3(0.09, 0.065, 0.046), _dark)
	var inner_ear := G.solid_material(_coat.albedo_color.lerp(Color("#94746c"), 0.44))
	inner_ear.roughness = 0.9
	for side in [-1, 1]:
		_oval(_head, "Eye", Vector3(side * 0.097, 0.035, -0.116), Vector3(0.031, 0.027, 0.036), _dark)
		if _cat:
			var ear := CylinderMesh.new()
			ear.top_radius = 0.0
			ear.bottom_radius = 0.070
			ear.height = 0.165
			ear.radial_segments = 3
			var outer := G.mesh_part(_head, "PointedEar", Vector3(side * 0.102, 0.158, 0.009), ear, _coat)
			outer.rotation.z = -side * 0.22
			outer.scale.z = 0.63
			var lining := G.mesh_part(outer, "InnerEar", Vector3(0, -0.013, -0.030), ear, inner_ear)
			lining.scale = Vector3(0.69, 0.65, 0.76)
		else:
			var ear := _oval(_head, "FloppyEar", Vector3(side * 0.139, 0.055, 0.055), Vector3(0.095, 0.255, 0.157), _markings)
			ear.rotation.z = side * 0.19
	_tail = G.group(_body, "Tail", Vector3(0, 0.065, 0.36))
	if not _tails.has(_cat):
		_tails[_cat] = SectionMesh.build([
			Vector4(-0.035, 0, 0.034, 0.034), Vector4(0.04, 0.025, 0.047, 0.046),
			Vector4(0.14, 0.107, 0.044, 0.043), Vector4(0.25, 0.22, 0.036, 0.04),
			Vector4(0.35, 0.34 if _cat else 0.23, 0.029, 0.038),
			Vector4(0.43, 0.41 if _cat else 0.19, 0.019, 0.027),
			Vector4(0.46, 0.415 if _cat else 0.16, 0.001, 0.002)], 10)
	G.mesh_part(_tail, "Tail", Vector3.ZERO, _tails[_cat], fur)

	for z in [-0.28, 0.28]:
		for side in [-1, 1]:
			var leg := G.group(_body, "Leg", Vector3(side * 0.12, -0.09, z))
			_oval(leg, "UpperLeg", Vector3(0, -0.09, 0),
					Vector3(0.119, 0.28, 0.145) if z < 0 else Vector3(0.161, 0.286, 0.20), _coat)
			var shin := G.group(leg, "Hock", Vector3(0, -0.20, 0))
			_oval(shin, "LowerLeg", Vector3(0, -0.11, 0), Vector3(0.084, 0.26, 0.092), _coat)
			var paw := G.group(shin, "PawJoint", Vector3(0, -0.207, 0))
			_oval(paw, "Paw", Vector3(0, -0.014, -0.025), Vector3(0.101, 0.08, 0.134), _markings)
			_legs.append(leg)
			_shins.append(shin)
			_paws.append(paw)


func _oval(parent: Node3D, title: String, at: Vector3, size: Vector3, material: Material) -> MeshInstance3D:
	if _oval_mesh == null:
		_oval_mesh = SphereMesh.new()
		_oval_mesh.radius = 0.5
		_oval_mesh.height = 1.0
		_oval_mesh.radial_segments = 12
		_oval_mesh.rings = 6
	var part := G.mesh_part(parent, title, at, _oval_mesh, material)
	part.scale = size
	return part
