extends Node3D

var _query := PhysicsRayQueryParameters3D.new()

const GameAudio = preload("res://scripts/audio/audio_manager.gd")

const G = preload("res://scripts/world/district_geometry.gd")
const SectionMesh = preload("res://scripts/world/section_mesh.gd")
const CoatSurface = preload("res://materials/characters/animal_coat.gdshader")
const FurAtlas := preload("res://resources/textures/characters/fur_albedo.png")
const PetRig = preload("res://scripts/npc/pet_rig.gd")
const Gait = preload("res://scripts/npc/pet_gait.gd")

enum Activity { WALK, SIT, LIE }

static var _oval_mesh: SphereMesh
static var _bodies: Dictionary = {}
static var _tails: Dictionary = {}
static var _heads: Dictionary = {}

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
var _ankles: Array[Node3D] = []
var _eyes: Array[Node3D] = []
var _paws: Array[Node3D] = []
var _rng := RandomNumberGenerator.new()
var _home: Vector3
var _target: Vector3
var _radius: float
var _activity := Activity.SIT
var _next_rest := Activity.LIE
var _remaining := 0.0
var _phase := 0.0
var _voice_rest := -1.0
var _look_turn := 0.0
var _speed := 0.0
var _idle_time := 0.0
var _gait_blend := 0.0
var _sit := 0.0
var _lie := 0.0
var _grounded := false
var _floor_normal := Vector3.UP
var _rig: PetRig
var _animation_time := 0.0
var _animation_travel := 0.0
var _animation_turn := 0.0


func configure(at: Vector3, cat: bool, coat: Color, markings: Color, radius: float, seed_value: int) -> void:
	position = at
	_home = at
	_cat = cat
	_radius = radius
	_rng.seed = seed_value
	rotation.y = _rng.randf_range(-PI, PI)
	_idle_time = fposmod(seed_value * 0.71, TAU)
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
	_voice_rest = 15.0 + fposmod(seed_value * 0.71, 45.0)
	_build_animal()
	_animate(0.0, 0.0, 0.0)


func _physics_process(delta: float) -> void:
	if not _grounded:
		var ground := _ground_at(_home)
		if ground.is_empty():
			queue_free()
			return
		_home.y = ground.position.y
		global_position = _home
		_floor_normal = ground.normal
		_grounded = true

	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var camera_distance := camera.global_position.distance_squared_to(global_position)
	if camera_distance > 95.0 * 95.0:
		return

	_remaining -= delta
	if _remaining <= 0.0:
		_choose_activity()
	var before := global_position
	var yaw := rotation.y
	if _activity == Activity.WALK:
		_walk(delta)
	else:
		_speed = 0.0
	_animation_time += delta
	_animation_travel += Vector2(global_position.x - before.x, global_position.z - before.z).length()
	_animation_turn += angle_difference(yaw, rotation.y)
	var stride := 4 if camera_distance > 70.0 * 70.0 else (2 if camera_distance > 36.0 * 36.0 else 1)
	if stride == 1 or posmod(Engine.get_physics_frames() + get_instance_id(), stride) == 0:
		_animate(_animation_time, _animation_travel, _animation_turn)
		_animation_time = 0.0
		_animation_travel = 0.0
		_animation_turn = 0.0
	_voice_rest -= delta
	if _voice_rest <= 0.0:
		var audio := GameAudio.instance
		_voice_rest = audio.rng.randf_range(25.0, 64.0) if _cat else audio.rng.randf_range(36.0, 85.0)
		if _cat and _activity == Activity.LIE and audio.audible(_head.global_position, 6.5):
			audio.play_event(&"purr", self, _head.global_position)
		elif _activity != Activity.LIE and audio.audible(_head.global_position, 22.0 if _cat else 42.0):
			audio.play_event(&"cat" if _cat else &"dog", self, _head.global_position)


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


func _walk(delta: float) -> void:
	var offset := _target - global_position
	offset.y = 0.0
	if offset.length_squared() < 0.09:
		_remaining = 0.0
		return
	var direction := offset.normalized()
	if _sit + _lie > 0.22:
		return
	rotation.y = rotate_toward(rotation.y, atan2(-direction.x, -direction.z), delta * 3.6)
	if -basis.z.dot(direction) < 0.98:
		return

	var pace := (0.77 if _cat else 1.07) * smoothstep(0.20, 0.66, offset.length())
	_speed = move_toward(_speed, pace, delta * 3.8)
	var candidate := global_position + direction * delta * _speed
	var ground := _ground_at(candidate)
	if ground.is_empty() or absf(ground.position.y - global_position.y) > 0.13 \
			or _blocked(direction, 0.43 if _cat else 0.62):
		_remaining = 0.0
		return
	candidate.y = ground.position.y
	_floor_normal = ground.normal
	global_position = candidate


func _blocked(direction: Vector3, reach: float) -> bool:
	var start := global_position + Vector3.UP * (0.20 if _cat else 0.32)
	return not _ray(start, start + direction * reach, 7).is_empty()


func _ground_at(at: Vector3) -> Dictionary:
	return _ray(at + Vector3.UP * 0.45, at - Vector3.UP * 0.45, 1)


func _ray(from: Vector3, to: Vector3, mask: int) -> Dictionary:
	_query.from = from
	_query.to = to
	_query.collision_mask = mask
	return get_world_3d().direct_space_state.intersect_ray(_query)


func _animate(delta: float, travel: float, turn: float) -> void:
	_sit = move_toward(_sit, float(_activity == Activity.SIT), delta * 2.4)
	_lie = move_toward(_lie, float(_activity == Activity.LIE), delta * 2.1)
	var turning_step := absf(turn) * 0.095 * (1.0 - maxf(_sit, _lie))
	var stride := Gait.CAT_STRIDE if _cat else Gait.DOG_STRIDE
	var ground_travel := travel / (_rig.global_basis.z.length() if _grounded else 1.0)
	var previous_phase := _phase
	_phase = fposmod(_phase + maxf(ground_travel, turning_step) / stride, 1.0)
	var gait_target := 1.0 if travel > 0.0001 else (0.37 if turning_step > 0.0001 else 0.0)
	_gait_blend = move_toward(_gait_blend, gait_target, delta * (6.0 if _cat else 4.5))
	_idle_time = fposmod(_idle_time + delta * 1.9, TAU)
	var gait := _gait_blend
	var wave := sin(_phase * TAU)
	var rest_weight := maxf(_sit, _lie)
	var normal := (_rig.global_basis.transposed() * _floor_normal).normalized() if _grounded else Vector3.UP
	var grade := atan2(normal.z, maxf(normal.y, 0.6))
	var standing := 0.508 if _cat else 0.512
	_body.position.y = standing - (0.194 if _cat else 0.174) * _sit - (0.282 if _cat else 0.267) * _lie
	_body.position.y += (0.005 if _cat else 0.009) * sin(_phase * TAU * 2.0) * gait
	_body.position.y += 0.003 * sin(_idle_time) * (1.0 - gait)
	_body.rotation.x = (0.48 if _cat else 0.39) * _sit + grade * 0.6 * (1.0 - rest_weight)
	_body.rotation.z = wave * (0.025 if _cat else 0.034) * gait
	_head.rotation.x = -0.38 * _sit - 0.13 * _lie + wave * 0.036 * gait + sin(_idle_time) * 0.026
	var steering := clampf(turn / maxf(delta, 0.001) * 0.095, -0.32, 0.32)
	_look_turn = lerpf(_look_turn, steering, 1.0 - exp(-10.0 * delta))
	_head.rotation.y = _look_turn + sin(_idle_time) * 0.12 * (1.0 - gait)
	_tail.rotation.x = (-0.38 if _cat else -0.21) * _sit + 0.67 * _lie
	var tail_wave := sin(_idle_time * (1.0 if _cat else 2.0))
	_tail.rotation.y = 0.76 * _sit + 0.70 * _lie + tail_wave * (0.14 if _cat else 0.23) + wave * 0.12 * gait
	var blink := 1.0 - 0.94 * smoothstep(0.972, 1.0, cos(_idle_time))
	for eye in _eyes:
		eye.scale.y = blink
	var ear_motion := Vector2.ZERO
	for i in 2:
		var twitch := smoothstep(0.86, 1.0, sin(_idle_time + i * 2.7))
		ear_motion[i] = (0.32 if _cat else -0.17) * twitch + wave * gait * (0.05 if _cat else 0.21)
	var torso_inverse := _body.transform.affine_inverse()
	var audible := _grounded and travel > 0.0001 and GameAudio.instance.audible(global_position, 10.0)
	for index in _legs.size():
		var front := index < 2
		var hip := _legs[index].position
		var step := Gait.foot_at(_cat, index, _phase) * gait
		var rest_z := (-0.075 if front else -0.27) * _sit
		rest_z += (-0.374 if front else -0.205) * _lie
		var z := hip.z + step.x + rest_z
		var height := clampf(-(normal.x * hip.x + normal.z * z) / maxf(normal.y, 0.6), -0.12, 0.12)
		var foot := Vector3(hip.x, 0.057 + step.y + height, z)
		_pose_leg(index, torso_inverse * foot - hip, -1.0 if front else 1.0, grade, step.y)
		if audible and step.y <= 0.0001 and Gait.foot_at(_cat, index, previous_phase).y > 0.0001:
			GameAudio.instance.play_event(&"paw", self, _rig.to_global(foot), -13.0 if _cat else -8.0, &"Animals")
	_rig.sync_pose(wave * (0.047 if _cat else 0.030) * gait, -0.09 + 0.32 * _lie,
			tail_wave * (0.17 if _cat else 0.22), ear_motion)


func _pose_leg(index: int, reach: Vector3, bend: float, pitch: float, lift: float) -> void:
	# Solve to the wrist/hock, then roll the short distal segment through swing.
	const UPPER := 0.20
	const LOWER := 0.11
	const DISTAL := 0.097
	var distal_pitch := atan2(-reach.z, -reach.y) + bend * (0.27 + lift * 4.5)
	distal_pitch = lerpf(distal_pitch, 0.08 if index < 2 else 1.19, _sit)
	distal_pitch = lerpf(distal_pitch, 1.40 if index < 2 else 1.03, _lie)
	var ankle_angle := pitch - _body.rotation.x + distal_pitch
	reach -= Vector3(0, -DISTAL * cos(ankle_angle), -DISTAL * sin(ankle_angle))
	var distance := clampf(Vector2(reach.y, reach.z).length(), UPPER - LOWER + 0.001, UPPER + LOWER - 0.001)
	var hip_angle := acos(clampf((UPPER * UPPER + distance * distance - LOWER * LOWER) /
			(2.0 * UPPER * distance), -1.0, 1.0))
	var knee_angle := acos(clampf((distance * distance - UPPER * UPPER - LOWER * LOWER) /
			(2.0 * UPPER * LOWER), -1.0, 1.0))
	_legs[index].rotation.x = atan2(-reach.z, -reach.y) + bend * hip_angle
	_shins[index].rotation.x = -bend * knee_angle
	_ankles[index].rotation.x = ankle_angle - _shins[index].rotation.x - _legs[index].rotation.x
	_paws[index].rotation.x = pitch - _body.rotation.x - ankle_angle - lift * 2.4


func _build_animal() -> void:
	var model := G.group(self, "AnimalModel")
	model.scale = Vector3(0.65, 0.65, 0.72) if _cat else Vector3.ONE
	_body = G.group(model, "Torso", Vector3(0, 0.55, 0))
	var fur := ShaderMaterial.new()
	fur.shader = CoatSurface
	fur.set_shader_parameter(&"fur_albedo", FurAtlas)
	fur.set_shader_parameter(&"fur_tile", 1 if _cat else 2)
	fur.set_shader_parameter(&"coat_pattern", _idle_time)
	fur.set_shader_parameter(&"coat", _coat.albedo_color)
	fur.set_shader_parameter(&"marking", _markings.albedo_color)
	fur.set_shader_parameter(&"stripes", 0.32 if _striped else 0.0)
	fur.set_shader_parameter(&"countershade", 0.64 if _cat else 0.36)
	if not _bodies.has(_cat):
		var waist := 0.125 if _cat else 0.132
		_bodies[_cat] = SectionMesh.build([
			Vector4(-0.49, 0.10, 0.002, 0.002), Vector4(-0.41, 0.07, 0.107, 0.123),
			Vector4(-0.31, 0.015, 0.162, 0.188), Vector4(-0.19, -0.012, 0.172, 0.18 if _cat else 0.202),
			Vector4(0.04, 0.025, waist, 0.145), Vector4(0.16, 0.022, 0.145, 0.148),
			Vector4(0.27, 0.006, 0.168, 0.174), Vector4(0.38, 0.025, 0.119, 0.135),
			Vector4(0.438, 0.046, 0.002, 0.002)])
	_head = G.group(_body, "Head", Vector3(0, 0.19, -0.37))
	if not _heads.has(_cat):
		var sections: Array[Vector4]
		if _cat:
			sections = [
				Vector4(-0.219, -0.039, 0.001, 0.003), Vector4(-0.204, -0.043, 0.039, 0.032),
				Vector4(-0.174, -0.023, 0.074, 0.062), Vector4(-0.134, 0.001, 0.106, 0.099),
				Vector4(-0.081, 0.009, 0.135, 0.117), Vector4(-0.016, 0.011, 0.138, 0.122),
				Vector4(0.06, 0.012, 0.114, 0.100), Vector4(0.133, 0.01, 0.001, 0.002),
			]
		else:
			sections = [
				Vector4(-0.304, -0.045, 0.002, 0.003), Vector4(-0.285, -0.056, 0.054, 0.040),
				Vector4(-0.241, -0.060, 0.073, 0.052), Vector4(-0.193, -0.044, 0.087, 0.070),
				Vector4(-0.141, -0.004, 0.117, 0.106), Vector4(-0.080, 0.012, 0.139, 0.132),
				Vector4(-0.016, 0.016, 0.146, 0.132), Vector4(0.072, 0.018, 0.113, 0.10),
				Vector4(0.146, 0.013, 0.002, 0.002),
			]
		_heads[_cat] = SectionMesh.build(sections)
	var face_fur := fur.duplicate() as ShaderMaterial
	face_fur.set_shader_parameter(&"stripes", 0.07 if _striped else 0.0)
	face_fur.set_shader_parameter(&"countershade", 0.71 if _cat else 0.48)
	G.mesh_part(_head, "SkullAndMuzzle", Vector3.ZERO, _heads[_cat], face_fur)
	_oval(_head, "Nose", Vector3(0, -0.025 if _cat else -0.032, -0.208 if _cat else -0.291),
			Vector3(0.045, 0.029, 0.034) if _cat else Vector3(0.077, 0.052, 0.048), _dark)
	var inner_ear := G.solid_material(_coat.albedo_color.lerp(Color("#94746c"), 0.44))
	inner_ear.roughness = 0.9
	var iris := G.solid_material(Color("#9ba956") if _cat else Color("#794325"))
	iris.roughness = 0.19
	var glint := G.solid_material(Color("#eee2c9"))
	var muzzle := face_fur.duplicate() as ShaderMaterial
	muzzle.set_shader_parameter(&"coat", _coat.albedo_color.lerp(_markings.albedo_color, 0.39))
	var ear_fur := face_fur.duplicate() as ShaderMaterial
	ear_fur.set_shader_parameter(&"coat", _coat.albedo_color.darkened(0.31))
	ear_fur.set_shader_parameter(&"countershade", 0.09)
	var whiskers: Array[Transform3D] = []
	for side: int in [-1, 1]:
		var eye_at := Vector3(side * 0.069, 0.032, -0.164) if _cat else Vector3(side * 0.084, 0.034, -0.158)
		var eye := G.group(_head, "Eye", eye_at)
		eye.rotation.y = -side * 0.59
		_eyes.append(eye)
		_oval(eye, "Lid", Vector3.ZERO, Vector3(0.054, 0.037, 0.024), _dark)
		_oval(eye, "Iris", Vector3(0, 0, -0.005), Vector3(0.043, 0.032, 0.022), iris)
		_oval(eye, "Pupil", Vector3(0, 0, -0.013),
				Vector3(0.011, 0.028, 0.009) if _cat else Vector3(0.026, 0.025, 0.011), _dark)
		_oval(eye, "Catchlight", Vector3(0.005, 0.006, -0.017), Vector3.ONE * 0.006, glint)
		var pad := Vector3(side * 0.025, -0.051, -0.196) if _cat else Vector3(side * 0.034, -0.065, -0.258)
		_oval(_head, "Muzzle", pad, Vector3(0.064, 0.046, 0.046) if _cat else Vector3(0.078, 0.063, 0.084), muzzle)
		if _cat:
			for i in range(-1, 2):
				var start := pad + Vector3(side * 0.014, i * 0.005, -0.014)
				var strand := Vector3(side * 0.143, i * 0.028, -0.027 + i * 0.013)
				var axes := Basis.looking_at(strand).scaled_local(Vector3(0.0016, 0.0016, strand.length()))
				whiskers.append(Transform3D(axes, start + strand * 0.5))
		var root := G.group(_head, "LeftEar" if side < 0 else "RightEar",
				Vector3(side * 0.09, 0.092, 0.009) if _cat else Vector3(side * 0.112, 0.101, 0.043))
		if _cat:
			var ear := CylinderMesh.new()
			ear.top_radius = 0.0
			ear.bottom_radius = 0.070
			ear.height = 0.165
			ear.radial_segments = 8
			var outer := G.mesh_part(root, "PointedEar", Vector3(side * 0.012, 0.066, 0), ear, face_fur)
			outer.rotation.z = -side * 0.22
			outer.scale.z = 0.63
			var lining := G.mesh_part(outer, "InnerEar", Vector3(0, -0.013, -0.030), ear, inner_ear)
			lining.scale = Vector3(0.69, 0.65, 0.76)
		else:
			var ear := _oval(root, "FloppyEar", Vector3(side * 0.032, -0.074, -0.046),
					Vector3(0.069, 0.224, 0.152), ear_fur)
			ear.rotation.z = side * 0.19
	G.batch(_head, "Whiskers", _oval_mesh, glint, whiskers)
	_tail = G.group(_body, "Tail", Vector3(0, 0.065, 0.36))
	if not _tails.has(_cat):
		_tails[_cat] = SectionMesh.build([
			Vector4(-0.035, 0, 0.034, 0.034), Vector4(0.04, 0.025, 0.047, 0.046),
			Vector4(0.14, 0.107, 0.044, 0.043), Vector4(0.25, 0.22, 0.036, 0.04),
			Vector4(0.35, 0.34 if _cat else 0.23, 0.029, 0.038),
			Vector4(0.43, 0.41 if _cat else 0.19, 0.019, 0.027),
			Vector4(0.46, 0.415 if _cat else 0.16, 0.001, 0.002)], 10)

	var leg_fur := fur.duplicate() as ShaderMaterial
	leg_fur.set_shader_parameter(&"stripes", 0.14 if _striped else 0.0)
	leg_fur.set_shader_parameter(&"countershade", 0.18)
	var paw_fur := leg_fur.duplicate() as ShaderMaterial
	paw_fur.set_shader_parameter(&"coat", _coat.albedo_color.lerp(_markings.albedo_color, 0.27))
	var toes: Array[Transform3D] = []
	for digit in range(-1, 2):
		var toe := Vector3(digit * 0.024, -0.036, -0.058 + absf(digit) * 0.006)
		var scale_xz := 0.86 if _cat else 1.0
		toes.append(G.box_transform(toe * Vector3(scale_xz, 1, scale_xz), Vector3(0.034, 0.04, 0.058)))
	var leg_spacing := 0.25 if _cat else 0.28
	for z in [-leg_spacing, leg_spacing]:
		for side in [-1, 1]:
			var leg := G.group(_body, "Leg", Vector3(side * (0.109 if _cat else 0.12), -0.09, z))
			var shin := G.group(leg, "Lower", Vector3(0, -0.20, 0))
			var ankle := G.group(shin, "Distal", Vector3(0, -0.11, 0))
			_ankles.append(ankle)
			var paw := G.group(ankle, "PawJoint", Vector3(0, -0.097, 0))
			_oval(paw, "Paw", Vector3(0, -0.020, -0.019),
					Vector3(0.073, 0.064, 0.101) if _cat else Vector3(0.092, 0.068, 0.121), paw_fur)
			G.batch(paw, "Toes", _oval_mesh, paw_fur, toes)
			_legs.append(leg)
			_shins.append(shin)
			_paws.append(paw)
	_rig = PetRig.new()
	_rig.name = "PetSkeleton"
	model.add_child(_rig)
	_rig.build(_cat, _body, _head, _tail, _legs, _shins, _ankles, _paws, _bodies[_cat], _tails[_cat], fur, leg_fur)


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
