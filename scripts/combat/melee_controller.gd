extends Node

const GameAudio = preload("res://scripts/audio/audio_manager.gd")

signal attack_started(clip_index: int)
signal hit_landed(target: Node, attack: Attack)

const Attack = preload("res://scripts/combat/melee_attack.gd")
const HitDetector = preload("res://scripts/combat/melee_hit_detector.gd")
const Visual = preload("res://scripts/player/historical_character_visual.gd")

@export var combo: Array[Attack] = []

const WorldEffects = preload("res://scripts/combat/weapon_effects.gd")

var damage := 1
var reach_bonus := 0.0
var damage_reason: StringName = &"unarmed"
var strike_sound: AudioStream
var facing := Vector3.FORWARD
var stance_weight := 0.0
var _index := -1
var _elapsed := 0.0
var _previous_time := 0.0
var _queued := false
var _landed := false
var _previous_fist := Vector3.INF
var _detector := HitDetector.new()


func is_attacking() -> bool:
	return _index >= 0


func is_recovering() -> bool:
	return is_attacking() and _elapsed >= combo[_index].hit_close


func remaining_duration() -> float:
	return combo[_index].duration() - _elapsed if is_attacking() else 0.0


func request_attack(direction: Vector3) -> void:
	if not is_attacking():
		if not combo.is_empty():
			facing = direction
			_start_attack(0)
		return
	var attack := combo[_index]
	if _index + 1 < combo.size() and _elapsed >= attack.chain_open and _elapsed <= attack.chain_close:
		_queued = true


func advance(delta: float, guard := false) -> void:
	var in_stance := guard or is_attacking()
	stance_weight = move_toward(stance_weight, 1.0 if in_stance else 0.0,
			delta * (13.0 if in_stance else 7.0))
	if is_attacking():
		_previous_time = _elapsed
		_elapsed = minf(_elapsed + delta, combo[_index].duration())


func apply_animation(visual: Visual) -> void:
	if is_attacking():
		var attack := combo[_index]
		visual.set_melee_pose(attack.clip_index, attack.clip_time(_elapsed), stance_weight)
	else:
		visual.set_melee_pose(0, 0.0, stance_weight)


func resolve(attacker: CharacterBody3D, visual: Visual, only_target: CharacterBody3D = null, weapon_tip := Vector3.INF, blade_base := Vector3.INF) -> void:
	if not is_attacking():
		return
	var attack := combo[_index]
	var fist := weapon_tip if weapon_tip.is_finite() else visual.melee_fist_position(attack.hand)
	var first := maxf(_previous_time, attack.hit_open)
	var last := minf(_elapsed, attack.hit_close)
	if _previous_time < attack.hit_open and _elapsed >= attack.hit_open and fist.is_finite() and GameAudio.instance.audible(fist, 18.0):
		GameAudio.instance.play_event(&"swing", attacker, fist, -8.0, &"Combat")
	if not _landed and first < last and _previous_fist.is_finite() and fist.is_finite():
		var from := _previous_fist.lerp(fist, inverse_lerp(_previous_time, _elapsed, first))
		var to := _previous_fist.lerp(fist, inverse_lerp(_previous_time, _elapsed, last)) + facing * reach_bonus
		var health := _detector.find_target(attacker, facing, attack.reach + reach_bonus, from, to, only_target)
		if health == null and blade_base.is_finite():
			health = _detector.find_target(attacker, facing, attack.reach + reach_bonus, blade_base, to, only_target)
		var contact := _detector.contact_position
		var normal := _detector.contact_normal
		if health != null and health.apply_damage(damage, damage_reason, attacker, facing):
			if attacker.is_inside_tree() and is_instance_valid(health):
				if health.get_parent().is_in_group(&"practice_target"):
					WorldEffects.surface_hit(attacker, contact, normal, true, false)
				else:
					get_tree().call_group(&"contact_effects", &"show_contact", health.get_parent(), contact,
							facing, attack.reaction_strength, health.is_dead(), normal, damage_reason)
					if strike_sound:
						WorldEffects.play_at(attacker, contact, strike_sound, -13.0)
					else:
						GameAudio.instance.play_event(&"body", attacker, contact, attack.reaction_strength * 3.5, &"Combat", 16)
			if not is_attacking():
				return
			_landed = true
			hit_landed.emit(health.get_parent(), attack)
			if not is_attacking():
				return
	_previous_fist = fist

	if _elapsed >= attack.duration():
		if _queued:
			_start_attack(_index + 1)
		else:
			_end_attack()


## Gives the weapon prop the same swing that is sampled by the hit detector.
func blade_basis(wrist: Basis, rest: Basis) -> Basis:
	if not is_attacking():
		return rest
	var attack := combo[_index]
	var progress := attack.clip_time(_elapsed)
	var sweep := smoothstep(0.22, 0.62, progress)
	var slash := attack.clip_index == 3
	var angle := lerpf(-0.43, 0.49, sweep) if slash else 0.09
	var direction := facing.rotated(Vector3.UP, angle) + Vector3.UP * 0.07
	var weight := smoothstep(0.12, 0.35, progress) * (1.0 - smoothstep(0.65, 1.0, progress))
	return rest.slerp(wrist.inverse() * Basis.looking_at(direction), weight)


func cancel(keep_stance := false) -> void:
	_end_attack()
	if not keep_stance:
		stance_weight = 0.0


func _start_attack(index: int) -> void:
	_index = index
	_elapsed = 0.0
	_previous_time = 0.0
	_queued = false
	_landed = false
	_previous_fist = Vector3.INF
	attack_started.emit(combo[index].clip_index)


func _end_attack() -> void:
	_index = -1
	_elapsed = 0.0
	_previous_time = 0.0
	_queued = false
	_landed = false
	_previous_fist = Vector3.INF
