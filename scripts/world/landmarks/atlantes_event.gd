extends Node3D

const Guard := preload("res://scripts/world/landmarks/atlas_guard.gd")
const Player := preload("res://scripts/player/player_controller.gd")
const Audio := preload("res://scripts/audio/audio_manager.gd")
const CRASH := preload("res://resources/audio/world/portico_collapse.ogg")
const DROP := 3.28
const FALL_START := 1.03
const IMPACT := FALL_START + 0.82
const CENTER := Vector3(0, 4.9, 11.61)

var guards: Array[Guard] = []
var elapsed := 0.0
var player: Player
var statues: MultiMeshInstance3D
var roof: Node3D
var slab: CollisionShape3D
var impacted := false
var _next_hit := 0.0
var _camera: Camera3D
var _shake := Vector2.ZERO
var _ended := 0.0

func setup(placements: Array[Transform3D], canopy: Node3D, figures: MultiMeshInstance3D) -> void:
	set_physics_process(false)
	roof = canopy
	statues = figures
	for placement in placements:
		var guard := Guard.new()
		guard.name = "Atlas%d" % (guards.size() + 1)
		guard.setup(placement, guards.size(), _wake)
		add_child(guard)
		guards.append(guard)
	var body := StaticBody3D.new()
	body.name = "FallenPortico"
	slab = CollisionShape3D.new()
	slab.disabled = true
	var box := BoxShape3D.new()
	box.size = Vector3(12.26, 1.1, 4.62)
	slab.shape = box
	slab.position = CENTER - Vector3.UP * DROP
	body.add_child(slab)
	add_child(body)


func _wake(source: Player) -> void:
	if is_physics_processing():
		return
	player = source
	statues.hide()
	for guard in guards:
		guard.awaken(statues.material_override)
	Audio.instance.play_event(&"body", self, to_global(CENTER), 1, &"Combat", 20, 0.42)
	set_physics_process(true)


func _physics_process(dt: float) -> void:
	elapsed += dt
	if not is_instance_valid(player) or player.is_dead or _ended > 0.0:
		_ended += dt
		_clear_shake()
		if _ended > 2.0:
			_reset()
		return
	var proximity := player.global_position.distance_to(to_global(CENTER))
	if elapsed > 3.5 and proximity > 58:
		_reset()
		return
	if elapsed >= FALL_START:
		_fall(proximity)
	for guard in guards:
		if guard.advance(elapsed, dt, player, guards, elapsed >= _next_hit):
			_next_hit = elapsed + 0.65


func _fall(distance: float) -> void:
	var since := elapsed - IMPACT
	if since < 0:
		var progress := pow((elapsed - FALL_START) / (IMPACT - FALL_START), 2)
		var tilt := sin(PI * progress)
		var basis := Basis(Vector3.RIGHT, 0.12 * tilt) * Basis(Vector3.BACK, 0.063 * tilt)
		roof.transform = Transform3D(basis, CENTER - basis * CENTER - Vector3.UP * DROP * progress)
		return
	if not impacted:
		impacted = true
		Audio.instance.play_stream(CRASH, to_global(CENTER - Vector3.UP * DROP), 2, 35)
		_debris()
	if since < 0.45:
		roof.transform = Transform3D(Basis.IDENTITY, Vector3.UP * (absf(sin(17 * since)) * 0.22 * exp(-7 * since) - DROP))
	else:
		roof.position.y = -DROP
	# Leave an escape if the triggering player was already under the portico.
	var local := to_local(player.global_position) - CENTER
	if slab.disabled and (absf(local.x) > 6.55 or absf(local.z) > 2.72):
		slab.disabled = false
	_clear_shake()
	if since < 0.92:
		_camera = get_viewport().get_camera_3d()
		if _camera:
			var weight := player.walk_motion_strength() * (1.0 - smoothstep(8, 43, distance))
			_shake = Vector2(sin(48 * since), cos(61 * since)) * (0.29 * weight * exp(-4.1 * since))
			_camera.h_offset += _shake.x
			_camera.v_offset += _shake.y


func _clear_shake() -> void:
	if is_instance_valid(_camera) and _shake != Vector2.ZERO:
		_camera.h_offset -= _shake.x
		_camera.v_offset -= _shake.y
	_shake = Vector2.ZERO


func _debris() -> void:
	for dust in [true, false]:
		var burst := CPUParticles3D.new()
		burst.one_shot = true
		burst.explosiveness = 0.92
		burst.amount = 88 if dust else 62
		burst.lifetime = 1.65 if dust else 1.0
		burst.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		burst.emission_box_extents = Vector3(6.15, 0.2, 1.25)
		burst.position = Vector3(0, 1.27, 13.27)
		burst.direction = Vector3(0, 1, 0.65)
		burst.spread = 76
		burst.initial_velocity_min = 0.7 if dust else 2.1
		burst.initial_velocity_max = 2.6 if dust else 5.5
		burst.gravity = Vector3(0, -0.4 if dust else -14.0, 0)
		burst.angular_velocity_max = 480
		burst.scale_amount_min = 0.28
		burst.scale_amount_max = 1.15
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color("#ad9678")
		if dust:
			var ball := SphereMesh.new()
			ball.radial_segments = 10
			ball.rings = 5
			burst.mesh = ball
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.vertex_color_use_as_albedo = true
			burst.color_ramp = Gradient.new()
			burst.color_ramp.colors = [Color(1,1,1,0.27), Color(1,1,1,0)]
			burst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		else:
			var chip := BoxMesh.new()
			chip.size = Vector3(0.24, 0.13, 0.16)
			burst.mesh = chip
		burst.material_override = mat
		burst.finished.connect(burst.queue_free)
		add_child(burst)
		burst.restart()


func _reset() -> void:
	_clear_shake()
	slab.disabled = true
	roof.transform = Transform3D.IDENTITY
	for guard in guards:
		guard.sleep()
	statues.show()
	impacted = false
	elapsed = 0
	_ended = 0
	_next_hit = 0
	player = null
	set_physics_process(false)


func _exit_tree() -> void:
	_clear_shake()
