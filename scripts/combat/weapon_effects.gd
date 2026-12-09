extends Node3D

const EMPTY = preload("res://resources/weapons/audio/empty.wav")
const ROCK = preload("res://resources/weapons/audio/stone.wav")
const WOOD = preload("res://resources/weapons/audio/wood.wav")
const METAL = preload("res://resources/weapons/audio/metal.wav")
const MAX_EFFECTS := 16

var _flash_material: StandardMaterial3D
var _smoke_material: StandardMaterial3D
var _flash_meshes: Dictionary[float, QuadMesh] = {}
var _smoke_meshes: Dictionary[float, QuadMesh] = {}


func _ready() -> void:
	add_to_group(&"weapon_effects")
	_flash_material = _billboard(Color("#fff4d1"), Color(0.87, 0.44, 0.17, 0.0))
	_flash_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_smoke_material = _billboard(Color.WHITE, Color(1, 1, 1, 0))
	_smoke_material.vertex_color_use_as_albedo = true


static func play_at(source: Node3D, point: Vector3, sound: AudioStream, volume: float) -> void:
	var effects := source.get_tree().get_first_node_in_group(&"weapon_effects")
	if effects and sound:
		effects._sound(point, sound, volume)


static func muzzle(source: Node3D, point: Vector3, sound: AudioStream, rifle: bool) -> void:
	var effects := source.get_tree().get_first_node_in_group(&"weapon_effects")
	if effects:
		effects._sound(point, sound, -3.0 if rifle else -6.0)
		effects._puff(point, Vector3.UP, Color("#b5aaa0"), 5 if rifle else 3, 0.29)
		effects._flash(point, 0.26 if rifle else 0.18)


static func surface_hit(source: Node3D, point: Vector3, normal: Vector3, wood: bool, metal: bool) -> void:
	var effects := source.get_tree().get_first_node_in_group(&"weapon_effects")
	if effects:
		effects._sound(point, WOOD if wood else (METAL if metal else ROCK), -13.0)
		effects._puff(point, normal, Color("#ad8d68") if wood else Color("#aea69a"), 4, 0.14)


func _sound(point: Vector3, sound: AudioStream, volume: float) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var voice := AudioStreamPlayer3D.new()
	voice.stream = sound
	voice.volume_db = volume
	voice.unit_size = 6.0
	voice.max_distance = 74.0
	_place(voice, point)
	voice.play()
	voice.finished.connect(voice.queue_free, CONNECT_ONE_SHOT)


func _flash(point: Vector3, size: float) -> void:
	var effect := MeshInstance3D.new()
	effect.mesh = _sprite(size, _flash_material, _flash_meshes)
	_place(effect, point)
	effect.create_tween().tween_callback(effect.queue_free).set_delay(0.055)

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
