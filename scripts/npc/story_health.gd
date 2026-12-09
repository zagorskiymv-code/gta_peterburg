extends "res://scripts/combat/health_component.gd"

const Fall = preload("res://scripts/player/character_fall.gd")
const Visual = preload("res://scripts/player/historical_character_visual.gd")

@export var controlled_by_chase := false

var _actor: CharacterBody3D
var _visual: Visual
var _vulnerable := false
var _collision_layer: int
var _motion: Tween
var _fall: Fall
var _impact := Vector3.ZERO
var _last_sample := 0.0


func _ready() -> void:
	_actor = get_parent() as CharacterBody3D
	_visual = _actor.get_node("CharacterVisual")
	_collision_layer = _actor.collision_layer
	add_to_group(&"story_damage_policy")
	damage_taken.connect(_on_damage_taken)
	died.connect(_on_died)


func set_vulnerable(value: bool) -> void:
	_vulnerable = value


func accepts_damage() -> bool:
	return _vulnerable and can_process() and _actor.is_visible_in_tree() and super.accepts_damage()


func reset_for_retry() -> void:
	_stop_motion()
	_fall = null
	_visual.leave_seat()
	_visual.clear_blood_and_restore_head()
	_actor.velocity = Vector3.ZERO
	_actor.set_deferred("collision_layer", _collision_layer)
	restore_full()


func _on_damage_taken(_amount: int, reason: StringName, source: Node, direction: Vector3) -> void:
	_impact = direction
	if _impact.slide(Vector3.UP).is_zero_approx() and source is Node3D:
		_impact = _actor.global_position - source.global_position
	if is_dead():
		return
	_visual.react_to_damage(_impact, reason == &"firearm")
	if not controlled_by_chase:
		_stop_motion()
		_last_sample = 0.0
		_motion = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
		_motion.tween_method(_sample_reaction, 0.0, Visual.DAMAGE_REACTION_TIME, Visual.DAMAGE_REACTION_TIME)


func _sample_reaction(time: float) -> void:
	var delta := time - _last_sample
	_last_sample = time
	if delta > 0.0:
		_visual.animate(delta, Vector3.ZERO, Vector3.ZERO, true, Vector3.UP, 0.0, false)


func _on_died(_reason: StringName, _source: Node, _direction: Vector3) -> void:
	_vulnerable = false
	_stop_motion()
	_actor.velocity = Vector3.ZERO
	_actor.set_deferred("collision_layer", 0)
	_motion = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_motion.tween_method(_sample_fall, 0.0, 1.0, Fall.DURATION)


func _sample_fall(progress: float) -> void:
	if _fall == null:
		_fall = Fall.new(_actor, _visual, _impact, true)
	_fall.sample(progress)


func _stop_motion() -> void:
	if _motion:
		_motion.kill()
		_motion = null
