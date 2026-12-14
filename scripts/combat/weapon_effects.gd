extends Node3D

const GameAudio = preload("res://scripts/audio/audio_manager.gd")

const EMPTY = preload("res://resources/weapons/audio/empty.wav")
const ROCK = preload("res://resources/weapons/audio/stone.wav")
const WOOD = preload("res://resources/weapons/audio/wood.wav")
const METAL = preload("res://resources/weapons/audio/metal.wav")
const MAX_EFFECTS := 16

var _flash_material: StandardMaterial3D
var _smoke_material: StandardMaterial3D
var _flash_meshes: Dictionary[float, QuadMesh] = {}
var _smoke_meshes: Dictionary[float, QuadMesh] = {}
var _rifle_flame := QuadMesh.new()
var _tracer_mesh := BoxMesh.new()


func _ready() -> void:
	add_to_group(&"weapon_effects")
	_flash_material = _billboard(Color("#fff4d1"), Color(0.87, 0.44, 0.17, 0.0))
	_flash_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_smoke_material = _billboard(Color.WHITE, Color(1, 1, 1, 0))
	_smoke_material.vertex_color_use_as_albedo = true
	_rifle_flame.size = Vector2(0.21, 0.54)
	var tracer_material := StandardMaterial3D.new()
	tracer_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tracer_material.albedo_color = Color(1.65, 0.83, 0.29)
	_tracer_mesh.material = tracer_material


static func play_at(source: Node3D, point: Vector3, sound: AudioStream, volume: float) -> void:
	var effects := source.get_tree().get_first_node_in_group(&"weapon_effects")
	if effects and sound:
		effects._sound(point, sound, volume)


static func muzzle(source: Node3D, point: Vector3, sound: AudioStream, rifle: bool,
		direction := Vector3.FORWARD) -> void:
	var effects := source.get_tree().get_first_node_in_group(&"weapon_effects")
	if effects:
		effects._sound(point, sound, -3.0 if rifle else -6.0)
		if source.is_in_group(&"district_explorer"):
			GameAudio.instance.music.cue(&"combat")
			var simulation := source.get_tree().get_first_node_in_group(&"city_simulation")
			if simulation:
				simulation.report_discharge(source)
		if GameAudio.instance.audible(point, 35.0):
			GameAudio.instance.play_event(&"action", source, point, -13.0, &"Combat", 15)
			var camera := source.get_viewport().get_camera_3d()
			var inside := camera != null and camera.is_in_group(&"interior_camera")
			GameAudio.instance.play_event(&"room_tail" if inside else &"report_tail", source, point,
					-9.0 if rifle else -12.0, &"Combat", 16)
		effects._puff(point, (direction + Vector3.UP * 0.55).normalized() if rifle else Vector3.UP,
				Color("#b5aaa0"), 5 if rifle else 3, 0.29)
		if rifle:
			effects._rifle_discharge(point, direction)
		else:
			effects._flash(point, 0.18)


static func surface_hit(source: Node3D, point: Vector3, normal: Vector3, wood: bool, metal: bool, material := &"cobble") -> void:
	var effects := source.get_tree().get_first_node_in_group(&"weapon_effects")
	if effects:
		if not wood and not metal and material in [&"dirt", &"mud", &"grass", &"sand", &"puddle"]:
			GameAudio.instance.play_event(&"puddle_hit" if material == &"puddle" else &"soil_hit",
					source, point, 0.0, &"Combat", 14)
		else:
			effects._sound(point, WOOD if wood else (METAL if metal else ROCK), -13.0)
		effects._puff(point, normal, Color("#ad8d68") if wood else Color("#aea69a"), 4, 0.14)


static func tracer(source: Node3D, start: Vector3, end: Vector3, rifle: bool) -> void:
	var effects := source.get_tree().get_first_node_in_group(&"weapon_effects")
	if effects and start.distance_squared_to(end) > 0.025:
		effects._tracer(start, end, rifle)


func _tracer(start: Vector3, end: Vector3, rifle: bool) -> void:
	var streak := MeshInstance3D.new()
	streak.name = "BulletTracer"
	streak.mesh = _tracer_mesh
	streak.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_place(streak, start)
	var distance := start.distance_to(end)
	var direction := (end - start) / distance
	var orientation := Basis.looking_at(direction)
	var length := minf(3.0 if rifle else 1.7, distance)
	var width := 0.023 if rifle else 0.018
	var slide := func(head: float) -> void:
		var tip := minf(head, distance)
		var tail := maxf(head - length, 0.0)
		var span := maxf(tip - tail, 0.001)
		streak.global_transform = Transform3D(orientation.scaled_local(Vector3(width, width, span)),
				start + direction * (tip + tail) * 0.5)
	var initial := minf(length * 0.35, distance)
	slide.call(initial)
	var timeline := streak.create_tween()
	timeline.tween_method(slide, initial, distance + length, clampf(distance / 240.0, 0.055, 0.20))
	timeline.tween_callback(streak.queue_free)


func _sound(point: Vector3, sound: AudioStream, volume: float) -> void:
	GameAudio.instance.play_stream(sound, point, volume)


func _flash(point: Vector3, size: float) -> void:
	var effect := MeshInstance3D.new()
	effect.mesh = _sprite(size, _flash_material, _flash_meshes)
	_place(effect, point)
	effect.create_tween().tween_callback(effect.queue_free).set_delay(0.055)


func _rifle_discharge(point: Vector3, direction: Vector3) -> void:
	var effect := Node3D.new()
	effect.name = "RifleDischarge"
	_place(effect, point)
	effect.global_basis = Basis.looking_at(direction)
	var flame_material := ShaderMaterial.new()
	flame_material.shader = preload("res://materials/rifle_muzzle_flame.gdshader")
	for angle in [0.23, 1.80]:
		var flame := MeshInstance3D.new()
		flame.mesh = _rifle_flame
		flame.material_override = flame_material
		flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		flame.rotation.x = PI * 0.5
		flame.rotate_z(angle)
		flame.position.z = -_rifle_flame.size.y * 0.44
		effect.add_child(flame)
	var glow := MeshInstance3D.new()
	glow.mesh = _sprite(0.30, _flash_material, _flash_meshes)
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glow.position.z = -0.07
	effect.add_child(glow)
	var light := OmniLight3D.new()
	light.light_color = Color("#ffc18c")
	light.light_energy = 1.1
	light.omni_range = 2.3
	light.position.z = -0.14
	effect.add_child(light)
	var fade := effect.create_tween().set_parallel()
	fade.tween_method(func(value: float) -> void:
		flame_material.set_shader_parameter(&"intensity", value), 1.0, 0.0, 0.073)
	fade.tween_property(glow, "scale", Vector3.ONE * 0.08, 0.075).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	fade.tween_property(light, "light_energy", 0.0, 0.07)
	fade.chain().tween_callback(effect.queue_free)


func _puff(point: Vector3, direction: Vector3, tint: Color, count: int, size: float) -> void:
	var particles := CPUParticles3D.new()
	particles.emitting = false
	particles.one_shot = true
	particles.amount = count
	particles.lifetime = 0.42
	particles.explosiveness = 0.88
	particles.direction = direction
	particles.spread = 38.0
	particles.initial_velocity_min = 0.22
	particles.initial_velocity_max = 0.63
	particles.gravity = Vector3.UP * 0.18
	particles.color = tint
	particles.color_ramp = Gradient.new()
	particles.color_ramp.colors = PackedColorArray([Color(1, 1, 1, 0.24), Color(1, 1, 1, 0)])
	particles.mesh = _sprite(size, _smoke_material, _smoke_meshes)
	_place(particles, point)
	particles.emitting = true
	particles.create_tween().tween_callback(particles.queue_free).set_delay(0.60)


func _billboard(center: Color, edge: Color) -> StandardMaterial3D:
	var texture := GradientTexture2D.new()
	texture.gradient = Gradient.new()
	texture.gradient.colors = PackedColorArray([center, edge])
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2.ONE * 0.5
	texture.fill_to = Vector2(1.0, 0.5)
	var material := StandardMaterial3D.new()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.albedo_texture = texture
	return material


func _sprite(size: float, material: Material, cache: Dictionary[float, QuadMesh]) -> QuadMesh:
	if not cache.has(size):
		var mesh := QuadMesh.new()
		mesh.size = Vector2.ONE * size
		mesh.material = material
		cache[size] = mesh
	return cache[size]


func _place(effect: Node3D, point: Vector3) -> void:
	if get_child_count() >= MAX_EFFECTS:
		var oldest := get_child(0)
		remove_child(oldest)
		oldest.queue_free()
	add_child(effect)
	effect.global_position = point
