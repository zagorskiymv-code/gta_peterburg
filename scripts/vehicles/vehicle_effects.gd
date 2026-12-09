extends Node3D

const Surface = preload("res://scripts/vehicles/vehicle_surface.gd")
const Dynamics = preload("res://scripts/vehicles/vehicle_dynamics.gd")
const Suspension = preload("res://scripts/vehicles/vehicle_suspension.gd")
const Damage = preload("res://scripts/vehicles/vehicle_damage.gd")
const MARK_COUNT := 144

var _tires: Array[CPUParticles3D] = []
var _exhaust: CPUParticles3D
var _sparks: CPUParticles3D
var _marks: MultiMesh
var _mark := 0
var _last_points: Array[Vector3] = [Vector3.INF, Vector3.INF]
var _impact := 0.0


func _ready() -> void:
	for index in 2:
		_tires.append(_emitter(22, 0.55, 0.1))
	_exhaust = _emitter(20, 1.1, 0.09)
	_exhaust.position = Vector3(0.52, 0.49, 1.22)
	_sparks = _emitter(18, 0.23, 0.025)
	_sparks.one_shot = true
	_sparks.color = Color("#ffc76b")
	_sparks.gravity = Vector3.DOWN * 9.81
	_sparks.initial_velocity_min = 1.4
	_sparks.initial_velocity_max = 4.0
	var instance := MultiMeshInstance3D.new()
	instance.top_level = true
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	instance.global_transform = Transform3D.IDENTITY
	_marks = MultiMesh.new()
	_marks.transform_format = MultiMesh.TRANSFORM_3D
	var patch := BoxMesh.new()
	patch.size = Vector3(0.09, 0.007, 1.0)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.14, 0.12, 0.10, 0.53)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.roughness = 1.0
	patch.material = material
	_marks.mesh = patch
	_marks.instance_count = MARK_COUNT
	_marks.visible_instance_count = 0
	instance.multimesh = _marks


func update_effects(road: Suspension, dynamics: Dynamics, damage: Damage,
		wetness: float, speed: float, running: bool, load: float) -> void:
	for index in 2:
		var wheel := index + 2
		var point := road.points[wheel]
		var kind := road.kinds[wheel]
		var grounded := road.contacts[wheel] > 0.5
		var loose := kind in [Surface.Kind.DIRT, Surface.Kind.MUD, Surface.Kind.SAND, Surface.Kind.GRASS, Surface.Kind.SNOW]
		var sliding := dynamics.tire_slip[wheel] > 0.23
		var emitter := _tires[index]
		emitter.global_position = point + Vector3.UP * 0.035
		emitter.emitting = grounded and speed > 1.4 and (wetness > 0.28 or loose or sliding)
		emitter.color = Color(0.60, 0.69, 0.73, 0.48) if wetness > 0.28 else Color(0.62, 0.50, 0.37, 0.36)
		emitter.speed_scale = clampf(speed * 0.24 + dynamics.tire_slip[wheel], 0.45, 2.6)
		if grounded and sliding and speed > 2.0 and not loose and kind != Surface.Kind.ICE:
			_draw_mark(index, point, road.normal)
		else:
			_last_points[index] = Vector3.INF
	_exhaust.emitting = running or damage.engine < 0.40
	_exhaust.color = Color(0.15, 0.14, 0.13, 0.67) if damage.engine < 0.40 else Color(0.63, 0.61, 0.58, 0.23)
	_exhaust.speed_scale = 0.55 + load * 0.72 + (1.0 - damage.engine) * 0.72
	if damage.impact_pulse > maxf(0.55, _impact + 0.12):
		_sparks.global_position = global_position + Vector3.UP * 0.23 + dynamics.planar_velocity.normalized()
		_sparks.restart()
		_sparks.emitting = true
	_impact = damage.impact_pulse


func _draw_mark(index: int, point: Vector3, normal: Vector3) -> void:
	var previous := _last_points[index]
	if not previous.is_finite() or previous.distance_to(point) > 1.4:
		_last_points[index] = point
		return
	var distance := previous.distance_to(point)
	if distance < 0.20:
		return
	var along := previous.direction_to(point).slide(normal).normalized()
	if along.is_zero_approx():
		return
	var pose := Basis(normal.cross(along), normal, along).scaled_local(Vector3(1, 1, distance))
	_marks.set_instance_transform(_mark, Transform3D(pose, (point + previous) * 0.5 + normal * 0.012))
	_marks.visible_instance_count = maxi(_marks.visible_instance_count, _mark + 1)
	_mark = (_mark + 1) % MARK_COUNT
	_last_points[index] = point


func _emitter(limit: int, duration: float, radius: float) -> CPUParticles3D:
	var emitter := CPUParticles3D.new()
	emitter.amount = limit
	emitter.lifetime = duration
	emitter.emitting = false
	emitter.local_coords = false
	emitter.direction = Vector3(0, 0.8, 0.6)
	emitter.spread = 32.0
	emitter.gravity = Vector3.UP * 0.6
	emitter.initial_velocity_min = 0.3
	emitter.initial_velocity_max = 1.2
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 5
	mesh.rings = 2
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh.material = material
	emitter.mesh = mesh
	add_child(emitter)
	return emitter
