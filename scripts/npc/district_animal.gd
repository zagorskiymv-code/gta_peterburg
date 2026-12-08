extends Node3D

const G = preload("res://scripts/world/district_geometry.gd")

enum Activity { WALK, SIT, LIE }

var _cat: bool
var _coat: StandardMaterial3D
var _markings: StandardMaterial3D
var _dark := G.solid_material(Color("#292220"))
var _body: Node3D
var _head: Node3D
var _tail: Node3D
var _legs: Array[Node3D] = []
var _shins: Array[Node3D] = []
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
	_body.position.y = 0.55 - 0.13 * _sit - 0.34 * _lie + 0.025 * sin(_phase * 2.0) * gait
	_body.rotation.x = -0.29 * _sit
	_head.rotation.x = 0.20 * _sit - 0.16 * _lie + sin(_phase) * 0.05
	_head.rotation.y = sin(_phase * 0.5) * 0.18 * (1.0 - gait)
	_tail.rotation.x = -0.62 * _sit + 0.72 * _lie
	_tail.rotation.y = sin(_phase) * (0.21 + 0.21 * gait)
	for index in _legs.size():
		var front := index < 2
		var cycle := _phase + (0.0 if index in [0, 3] else PI)
		_legs[index].rotation.x = 0.55 * sin(cycle) * gait + (0.20 if front else 1.12) * _sit + 1.13 * _lie
		_shins[index].rotation.x = -0.34 * maxf(cos(cycle), 0.0) * gait - (0.12 if front else 1.75) * _sit - 1.94 * _lie


func _build_animal() -> void:
	var model := G.group(self, "AnimalModel")
	model.scale = Vector3(0.65, 0.65, 0.72) if _cat else Vector3.ONE
	_body = G.group(model, "Torso", Vector3(0, 0.55, 0))
	_oval(_body, "Body", Vector3.ZERO, Vector3(0.36, 0.39, 0.84), _coat)
	_oval(_body, "Chest", Vector3(0, -0.03, -0.27), Vector3(0.34, 0.42, 0.37), _markings)
	_head = G.group(_body, "Head", Vector3(0, 0.19, -0.37))
	_oval(_head, "Skull", Vector3.ZERO, Vector3(0.29, 0.31, 0.32), _coat)
	var muzzle_depth := 0.14 if _cat else 0.27
	_oval(_head, "Muzzle", Vector3(0, -0.064, -0.14), Vector3(0.21, 0.15, muzzle_depth), _markings)
	_oval(_head, "Nose", Vector3(0, -0.035, -0.14 - muzzle_depth * 0.47), Vector3(0.09, 0.065, 0.046), _dark)
	for side in [-1, 1]:
		_oval(_head, "Eye", Vector3(side * 0.108, 0.04, -0.109), Vector3(0.044, 0.045, 0.049), _dark)
		if _cat:
			var ear := CylinderMesh.new()
			ear.top_radius = 0.0
			ear.bottom_radius = 0.079
			ear.height = 0.19
			ear.radial_segments = 3
			G.mesh_part(_head, "PointedEar", Vector3(side * 0.107, 0.177, 0.013), ear, _coat).rotation.z = -side * 0.22
		else:
			var ear := _oval(_head, "FloppyEar", Vector3(side * 0.139, 0.055, 0.055), Vector3(0.095, 0.255, 0.157), _markings)
			ear.rotation.z = side * 0.19
	_tail = G.group(_body, "Tail", Vector3(0, 0.065, 0.36))
	_tail_segment(_tail, Vector3.ZERO, Vector3(0, 0.19, 0.22), 0.085)
	_tail_segment(_tail, Vector3(0, 0.17, 0.20), Vector3(0, 0.44 if _cat else 0.33, 0.34), 0.065)

	for z in [-0.28, 0.28]:
		for side in [-1, 1]:
			var leg := G.group(_body, "Leg", Vector3(side * 0.12, -0.09, z))
			_oval(leg, "UpperLeg", Vector3(0, -0.09, 0), Vector3(0.135, 0.28, 0.16), _coat)
			var shin := G.group(leg, "Hock", Vector3(0, -0.20, 0))
			_oval(shin, "LowerLeg", Vector3(0, -0.11, 0), Vector3(0.084, 0.26, 0.092), _coat)
			_oval(shin, "Paw", Vector3(0, -0.207, -0.025), Vector3(0.101, 0.10, 0.149), _markings)
			_legs.append(leg)
			_shins.append(shin)


func _tail_segment(parent: Node3D, from: Vector3, to: Vector3, width: float) -> void:
	var direction := to - from
	var part := _oval(parent, "TailSegment", (from + to) * 0.5, Vector3(width, direction.length() + 0.05, width), _coat)
	part.rotation.x = atan2(direction.z, direction.y)


func _oval(parent: Node3D, title: String, at: Vector3, size: Vector3, material: Material) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	mesh.radial_segments = 12
	mesh.rings = 6
	var part := G.mesh_part(parent, title, at, mesh, material)
	part.scale = size
	return part
