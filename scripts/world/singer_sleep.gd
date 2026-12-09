extends Node3D

const G = preload("res://scripts/world/district_geometry.gd")
const Surfaces = preload("res://scripts/world/district_surfaces.gd")
const Atmosphere = preload("res://scripts/world/district_atmosphere.gd")
const Period = preload("res://scripts/ui/period_theme.gd")
const Player = preload("res://scripts/player/player_controller.gd")

const REACH := 1.36
const INTERACTION_POINT := Vector3(-0.44, 0.02, 1.17)
const MATTRESS_HEIGHT := 0.68

var sleeping := false
var _player: Player
var _atmosphere: Atmosphere
var _prompt: Label3D
var _view: Camera3D
var _game_view: Camera3D
var _hud: CanvasLayer
var _hud_was_visible := false
var _fade: ColorRect
var _caption: Label
var _sequence: Tween
var _old_visual := Transform3D.IDENTITY
var _start_view := Transform3D.IDENTITY
var _near_view := Transform3D.IDENTITY
var _far_view := Transform3D.IDENTITY


func configure(player: Player, atmosphere: Atmosphere) -> void:
	_player = player
	_atmosphere = atmosphere
	_game_view = player.get_node("CameraPivot/SpringArm3D/Camera3D")
	_build_bed()
	_prompt = Label3D.new()
	_prompt.text = "F — спать до утра"
	_prompt.position = Vector3(-0.28, 1.72, 0.52)
	_prompt.pixel_size = 0.0038
	_prompt.font_size = 44
	_prompt.font = Period.typeface()
	_prompt.modulate = Color("#f8e6bf")
	_prompt.outline_size = 9
	_prompt.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	add_child(_prompt)
	_prompt.hide()

	var overlay := CanvasLayer.new()
	overlay.layer = 20
	add_child(overlay)
	_fade = ColorRect.new()
	_fade.color = Color(0.025, 0.018, 0.017, 1.0)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(_fade)
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_caption = Label.new()
	_caption.text = "Следующее утро"
	_caption.add_theme_font_override("font", Period.typeface())
	_caption.add_theme_font_size_override("font_size", 32)
	_caption.add_theme_color_override("font_color", Period.CREAM)
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.add_child(_caption)
	_caption.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade.hide()
	_player.died.connect(_on_player_died)


func refresh_prompt(in_room: bool) -> void:
	_prompt.visible = in_room and _can_sleep()


func try_sleep() -> bool:
	if not _can_sleep():
		return false
	sleeping = true
	_prompt.hide()
	_hud = _atmosphere.get_parent().get_node_or_null("DistrictHUD") as CanvasLayer
	_hud_was_visible = _hud != null and _hud.visible
	if _hud_was_visible:
		_hud.hide()
	_player.equipment.set_suspended(&"sleep", true)
	_player.leave_combat_context()
	_player.velocity = Vector3.ZERO
	_player.set_physics_process(false)
	var visual := _player.character_visual as Node3D
	_old_visual = visual.transform
	_player.character_visual.pose_sleep()
	var facing := global_basis * Basis(Vector3.UP, PI) * Basis(Vector3.RIGHT, PI * 0.5)
	var lying := Transform3D(facing.scaled_local(visual.global_basis.get_scale()),
			to_global(Vector3(0, MATTRESS_HEIGHT + 0.17, 0.89)))
	_start_view = _game_view.global_transform
	_near_view = _shot(Vector3(-1.26, 1.74, 1.63), Vector3(0, 0.91, -0.01))
	_far_view = _shot(Vector3(-2.30, 2.45, 2.39), Vector3(-0.18, 0.85, 0.06))
	_view = Camera3D.new()
	_view.fov = _game_view.fov
	_view.environment = _game_view.environment
	_view.add_to_group(&"interior_camera")
	add_child(_view)
	_view.global_transform = _start_view
	_view.make_current()

	_fade.modulate.a = 0.0
	_caption.modulate.a = 0.0
	_fade.show()
	_sequence = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_sequence.tween_method(_sample_view, 0.0, 1.0, 0.65)
	_sequence.parallel().tween_property(visual, "global_transform", lying, 0.62)
	_sequence.tween_method(_sample_view, 1.0, 2.0, 1.05)
	_sequence.parallel().tween_property(_fade, "modulate:a", 1.0, 0.60).set_delay(0.45)
	_sequence.tween_callback(_advance_day)
	_sequence.tween_property(_caption, "modulate:a", 1.0, 0.18)
	_sequence.tween_interval(0.6)
	_sequence.tween_property(_fade, "modulate:a", 0.0, 0.68)
	_sequence.tween_callback(_finish)
	return true


func _can_sleep() -> bool:
	return not sleeping and _player._can_use_equipment() and _player.is_on_floor() 			and _player.global_position.distance_squared_to(to_global(INTERACTION_POINT)) <= REACH * REACH


func _shot(local_eye: Vector3, local_focus: Vector3) -> Transform3D:
	return Transform3D(Basis.IDENTITY, to_global(local_eye)).looking_at(to_global(local_focus), Vector3.UP)


func _sample_view(progress: float) -> void:
	_view.global_transform = _start_view.interpolate_with(_near_view, progress) if progress <= 1.0 			else _near_view.interpolate_with(_far_view, progress - 1.0)


func _advance_day() -> void:
	_atmosphere.sleep_until_morning()
	_restore_visual()
	_game_view.make_current()


func _restore_visual() -> void:
	_player.character_visual.leave_seat()
	_player.character_visual.transform = _old_visual
	_player.character_visual.reset_physics_interpolation()


func _finish() -> void:
	if not sleeping:
		return
	sleeping = false
	if not _player.is_dead:
		_game_view.make_current()
	if is_instance_valid(_view):
		_view.queue_free()
	_view = null
	_fade.hide()
	if _hud_was_visible and is_instance_valid(_hud):
		_hud.show()
	_player.equipment.set_suspended(&"sleep", false)
	_player.set_physics_process(true)


func _on_player_died(_reason: StringName) -> void:
	if sleeping:
		_sequence.kill()
		_restore_visual()
		_finish()


func _build_bed() -> void:
	var timber := Surfaces.make(Color("#62412d"), Surfaces.Finish.WOOD)
	var linen := G.solid_material(Color("#d1c5ae"))
	var quilt := G.solid_material(Color("#536453"))
	var seams := G.solid_material(Color("#7c7860"))
	G.box(self, "BedFrame", Vector3(0, 0.34, 0), Vector3(1.21, 0.24, 2.09), timber, true)
	G.box(self, "Mattress", Vector3(0, 0.55, 0), Vector3(1.14, 0.24, 1.99), linen)
	G.box(self, "PatchworkCover", Vector3(0, MATTRESS_HEIGHT, 0.22), Vector3(1.17, 0.035, 1.52), quilt)
	for side: float in [-1.0, 1.0]:
		G.box(self, "CoverDrop", Vector3(side * 0.57, 0.59, 0.25), Vector3(0.036, 0.18, 1.47), quilt)
		for end: float in [-1.0, 1.0]:
			var height := 1.24 if end < 0 else 0.81
			G.box(self, "CornerPost", Vector3(side * 0.61, height * 0.5, end * 1.04), Vector3(0.10, height, 0.10), timber)
			var finial := SphereMesh.new()
			finial.radius = 0.068
			finial.height = 0.12
			finial.radial_segments = 10
			finial.rings = 4
			G.mesh_part(self, "TurnedFinial", Vector3(side * 0.61, height, end * 1.04), finial, timber)
	G.box(self, "Headboard", Vector3(0, 0.92, -1.03), Vector3(1.18, 0.38, 0.10), timber)
	G.box(self, "Footboard", Vector3(0, 0.58, 1.03), Vector3(1.18, 0.31, 0.10), timber)
	for row in 6:
		G.box(self, "QuiltStitching", Vector3(0, MATTRESS_HEIGHT + 0.018, -0.47 + row * 0.235),
				Vector3(1.11, 0.005, 0.017), seams)
	var pillow := SphereMesh.new()
	pillow.radius = 0.5
	pillow.height = 1.0
	pillow.radial_segments = 18
	pillow.rings = 8
	G.mesh_part(self, "LinenPillow", Vector3(0, 0.71, -0.74), pillow, linen).scale = Vector3(0.70, 0.16, 0.44)
