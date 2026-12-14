extends Node3D

const DROP = preload("res://resources/combat/impact_drop.svg")
const STAIN = preload("res://resources/combat/impact_stain.svg")

const MAX_BURSTS := 8
const MAX_LOW_BURSTS := 4
const MAX_STAINS := 10
const VISIBLE_DISTANCE_SQUARED := 24.0 * 24.0
const BURST_LIFETIME := 0.39
const STAIN_LIFETIME := 7.0

enum Quality { OFF, LOW, FULL }

var quality := Quality.FULL
var _bursts: Array[CPUParticles3D] = []
var _stains: Array[MeshInstance3D] = []
var _drop_mesh: QuadMesh
var _stain_mesh: QuadMesh
var _clothing_stain_mesh: QuadMesh
var _bruise_mesh: QuadMesh
var _stain_material: StandardMaterial3D
var _particle_fade: Gradient
var _floor_ray := PhysicsRayQueryParameters3D.new()
var _can_render := false


func _ready() -> void:
	add_to_group(&"contact_effects")
	_can_render = DisplayServer.get_name() != "headless"
	_floor_ray.collision_mask = 1


func set_quality(value: int) -> void:
	var next := clampi(value, Quality.OFF, Quality.FULL) as Quality
	if next == quality:
		return
	quality = next
	if quality != Quality.FULL:
		for burst in _bursts.duplicate():
			_remove_burst(burst)
		for stain in _stains.duplicate():
			_remove_stain(stain)
	if quality == Quality.OFF:
		get_tree().call_group(&"humanoid_hit_visual", &"clear_blood_marks")


func show_contact(target: CharacterBody3D, at: Vector3, direction: Vector3, strength: float, lethal: bool,
		normal := Vector3.ZERO, kind: StringName = &"unarmed") -> void:
	if not _can_render or quality == Quality.OFF or not is_instance_valid(target) or not at.is_finite():
		return
	var camera := get_viewport().get_camera_3d()
	if kind != &"firearm" and kind != &"headshot" and camera != null and camera.global_position.distance_squared_to(at) > VISIBLE_DISTANCE_SQUARED:
		return
	var travel := direction.normalized() if not direction.is_zero_approx() else Vector3.FORWARD
	var outward := normal.normalized() if not normal.is_zero_approx() else -travel
	var power := clampf(strength + (0.25 if lethal else 0.0), 0.0, 1.0)
	if _drop_mesh == null:
		_build_resources()
	_launch_burst(at, travel, outward, power, kind, lethal)
	_mark_character(target, at, outward, power, kind)
	if lethal and quality == Quality.FULL:
		_mark_floor(target, at + travel * 0.21, power)


func _build_resources() -> void:
	var drop_material := _material(DROP, Color("#a61823"))
	drop_material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	drop_material.vertex_color_use_as_albedo = true
	_drop_mesh = QuadMesh.new()
	_drop_mesh.size = Vector2(0.066, 0.079)
	_drop_mesh.material = drop_material
	_stain_material = _material(STAIN, Color(0.29, 0.092, 0.070, 0.82))
	_stain_mesh = QuadMesh.new()
	_stain_mesh.size = Vector2(0.33, 0.26)
	_clothing_stain_mesh = QuadMesh.new()
	_clothing_stain_mesh.size = Vector2(0.18, 0.17)
	_clothing_stain_mesh.material = _material(STAIN, Color(0.43, 0.035, 0.057, 0.94))

	_bruise_mesh = QuadMesh.new()
	_bruise_mesh.size = Vector2(0.086, 0.066)
	_bruise_mesh.material = _material(STAIN, Color(0.25, 0.067, 0.10, 0.91))

	_particle_fade = Gradient.new()
	_particle_fade.offsets = PackedFloat32Array([0.0, 0.32, 1.0])
	_particle_fade.colors = PackedColorArray([Color(1, 1, 1, 0.82), Color(1, 1, 1, 0.67), Color(1, 1, 1, 0)])


func _material(texture: Texture2D, tint: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_texture = texture
	material.albedo_color = tint
	material.roughness = 0.94
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material


func _launch_burst(at: Vector3, travel: Vector3, outward: Vector3, power: float, kind: StringName, lethal: bool) -> void:
	var limit := MAX_BURSTS if quality == Quality.FULL else MAX_LOW_BURSTS
	if _bursts.size() >= limit:
		_remove_burst(_bursts.front())
	var burst := CPUParticles3D.new()
	burst.name = "ContactSpray"
	burst.emitting = false
	burst.one_shot = true
	var headshot := kind == &"headshot"
	var firearm_hit := headshot or kind == &"firearm"
	var blade_hit := kind == &"knife"
	burst.direction = (travel * 0.22 + outward * 0.78 + Vector3.UP * 0.28).normalized()
	burst.spread = 180.0 if headshot else (64.0 if firearm_hit or blade_hit else 49.0)
	burst.gravity = Vector3(0, -9.0, 0)
	burst.initial_velocity_min = 1.45 if headshot else 0.9
	burst.initial_velocity_max = 6.3 if headshot else lerpf(2.6, 4.1, power)
	burst.angle_min = -170.0
	burst.angle_max = 170.0
	burst.scale_amount_min = 0.48
	burst.scale_amount_max = 2.45 if headshot else (1.85 if firearm_hit else 1.55)
	burst.color_ramp = _particle_fade
	burst.explosiveness = 0.97
	var count := 96 if headshot else (58 if firearm_hit else (46 if blade_hit else 34))
	if kind == &"unarmed" and not lethal:
		count = 5 + roundi(power * 8)
		burst.scale_amount_min = 0.07
		burst.scale_amount_max = 0.24
		burst.initial_velocity_min = 0.32
		burst.initial_velocity_max = 1.4 + power
		burst.gravity = Vector3(0, -4.6, 0)
	burst.amount = count if quality == Quality.FULL else mini(22, roundi(float(count) / 3.0))
	burst.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	burst.emission_sphere_radius = 0.10 if headshot else 0.046
	burst.lifetime = BURST_LIFETIME
	burst.visibility_aabb = AABB(Vector3(-2.2, -2.0, -2.2), Vector3(4.4, 4.0, 4.4))
	burst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	burst.mesh = _drop_mesh
	add_child(burst)
	burst.global_position = at + outward * 0.027
	_bursts.append(burst)
	burst.emitting = true
	get_tree().create_timer(BURST_LIFETIME + 0.14, false).timeout.connect(_expire_burst.bind(burst.get_instance_id()))


func _expire_burst(id: int) -> void:
	_remove_burst(instance_from_id(id) as CPUParticles3D)


func _remove_burst(burst: CPUParticles3D) -> void:
	if is_instance_valid(burst):
		_bursts.erase(burst)
		burst.hide()
		burst.queue_free()


func _mark_character(target: CharacterBody3D, at: Vector3, outward: Vector3, power: float, kind: StringName) -> void:
	var visual := target.get_node_or_null("CharacterVisual")
	if not visual or not visual.has_method(&"stick_blood_mark"):
		return
	var stain := MeshInstance3D.new()
	stain.name = "BloodMark"
	stain.mesh = _bruise_mesh if kind == &"unarmed" else _clothing_stain_mesh
	stain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var scale_factor := lerpf(0.85, 1.38, power)
	if kind == &"headshot":
		scale_factor = 1.62
	visual.stick_blood_mark(stain, at, outward, scale_factor)


func _mark_floor(target: CharacterBody3D, at: Vector3, power: float) -> void:
	_floor_ray.from = at + Vector3.UP * 0.1
	_floor_ray.to = Vector3(at.x, target.global_position.y - 0.36, at.z)
	_floor_ray.exclude = [target.get_rid()]
	var floor_hit := get_world_3d().direct_space_state.intersect_ray(_floor_ray)
	if floor_hit.is_empty() or floor_hit.normal.y < 0.72:
		return
	if _stains.size() >= MAX_STAINS:
		_remove_stain(_stains.front())
	var stain := MeshInstance3D.new()
	stain.name = "ContactStain"
	stain.mesh = _stain_mesh
	stain.material_override = _stain_material
	stain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(stain)
	var basis := Basis.looking_at(-floor_hit.normal, Vector3.FORWARD)
	var scale_factor := lerpf(0.72, 1.0, power)
	stain.global_transform = Transform3D(basis.scaled(Vector3.ONE * scale_factor),
			floor_hit.position + floor_hit.normal * 0.012)
	_stains.append(stain)
	var fade := stain.create_tween()
	fade.tween_interval(STAIN_LIFETIME)
	fade.tween_property(stain, "transparency", 1.0, 0.85)
	fade.tween_callback(_remove_stain.bind(stain))


func _remove_stain(stain: MeshInstance3D) -> void:
	if is_instance_valid(stain):
		_stains.erase(stain)
		stain.hide()
		stain.queue_free()
