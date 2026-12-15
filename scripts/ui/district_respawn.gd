extends Node

const SCREEN := preload("res://scenes/ui/death_screen.tscn")
const Fall = preload("res://scripts/player/character_fall.gd")
const VIEW_TIME := 1.48

@onready var player := $"../PlayerSpawn/Player"
@onready var spawn: Marker3D = $"../PlayerSpawn"
var walk_heading := INF
var screen: CanvasLayer
var _sequence: Tween
var _view: Camera3D
var _opening_transform: Transform3D
var _view_side := Vector3.BACK
var _view_probe := PhysicsShapeQueryParameters3D.new()
var _fall: Fall
var _use_floor := true
var _fading_out := false

func _ready() -> void:
	screen = SCREEN.instantiate()
	add_child(screen)
	player.died.connect(_show_death)
	var lens := SphereShape3D.new()
	lens.radius = 0.19
	_view_probe.shape = lens
	_view_probe.collision_mask = 1 | 8
	_view_probe.exclude = [player.get_rid()]

func _physics_process(_delta: float) -> void:
	if player.global_position.y < -15:
		player.die(&"fall")

func _show_death(reason: StringName) -> void:
	if _sequence:
		if not _fading_out:
			return
		_sequence.kill()
	_fading_out = false
	_use_floor = reason != &"water" and reason != &"fall"
	_start_view()
	var shade: ColorRect = screen.get_node("Shade")
	var words: Control = screen.get_node("Words")
	var title: Label = words.get_node("Lines/Title")
	var subtitle: Label = words.get_node("Lines/Subtitle")
	title.text = "УТОНУЛЪ" if reason == &"water" else "ПОГИБЪ"
	subtitle.text = "В следующий раз научитесь плавать" if reason == &"water" else ""
	shade.color.a = 0.0
	words.modulate.a = 0.0
	screen.show()
	_sequence = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_sequence.tween_method(_stage_fall, 0.0, VIEW_TIME, VIEW_TIME)
	_sequence.parallel().tween_property(words, "modulate:a", 1.0, 0.38).set_delay(1.02)
	_sequence.parallel().tween_property(shade, "color:a", 0.46, 0.52).set_delay(0.90)
	_sequence.tween_interval(1.15)
	_sequence.tween_property(shade, "color:a", 1.0, 0.32)
	_sequence.parallel().tween_property(words, "modulate:a", 0.0, 0.28)
	_sequence.tween_callback(_respawn)
	_sequence.tween_property(shade, "color:a", 0.0, 0.42)
	_sequence.tween_callback(_finish)


func _start_view() -> void:
	var source := get_viewport().get_camera_3d()
	if not is_instance_valid(source):
		return
	_view = Camera3D.new()
	_view.name = "DeathCamera"
	_view.fov = source.fov
	_view.near = source.near
	_view.far = source.far
	_view.environment = source.environment
	_view.attributes = source.attributes
	_view.cull_mask = source.cull_mask
	add_child(_view)
	_opening_transform = source.global_transform
	_view.global_transform = _opening_transform
	_view_side = (_opening_transform.origin - player.global_position).slide(Vector3.UP).normalized()
	if _view_side.is_zero_approx():
		_view_side = Vector3.BACK.rotated(Vector3.UP, player.camera_yaw)
	_view.make_current()


func _stage_fall(elapsed: float) -> void:
	var visual = player.character_visual
	# The existing transport death handler returns the rig to the player.
	if visual.get_parent() != player:
		return
	if _fall == null:
		_fall = Fall.new(player, visual, player.death_direction, _use_floor)
	_fall.sample(elapsed / Fall.DURATION)
	if _view == null:
		return
	var rise := smoothstep(0.08, VIEW_TIME, elapsed)
	var focus: Vector3 = visual.body.global_position + Vector3.UP * 0.42
	var destination := focus + _view_side * lerpf(3.1, 2.45, rise) + Vector3.UP * 5.2
	var desired := _opening_transform.origin.lerp(destination, rise)
	var safe := _camera_clearance(focus, desired)
	var position := _camera_clearance(_view.global_position, safe)
	var look := position - focus
	var orientation := _opening_transform.basis
	if look.length_squared() > 0.001:
		var up := -_view_side if absf(look.normalized().y) > 0.995 else Vector3.UP
		orientation = orientation.slerp(Basis.looking_at(-look, up), rise)
	_view.global_transform = Transform3D(orientation, position)


func _camera_clearance(from: Vector3, to: Vector3) -> Vector3:
	var motion := to - from
	if motion.length_squared() < 0.00001:
		return from
	_view_probe.transform.origin = from
	_view_probe.motion = motion
	var safe: float = player.get_world_3d().direct_space_state.cast_motion(_view_probe)[0]
	return from + motion * (maxf(safe - 0.02, 0.0) if safe < 1.0 else 1.0)

func face_spawn() -> void:
	if is_finite(walk_heading):
		player.rotation.y = walk_heading
		player.camera_yaw = walk_heading
		player._update_camera_pivot()
		player.reset_physics_interpolation()


func _respawn() -> void:
	player.revive_at(spawn.global_position + Vector3.UP * 0.05)
	face_spawn()
	if _view:
		_view.queue_free()
		_view = null
	_fall = null
	_fading_out = true


func _finish() -> void:
	screen.hide()
	_sequence = null
	_fading_out = false
