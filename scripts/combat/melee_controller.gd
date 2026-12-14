extends Node

const GameAudio = preload("res://scripts/audio/audio_manager.gd")

signal punch_landed(target: Node, zone: StringName, point: Vector3)
signal defended(point: Vector3, steel: bool)
signal attack_started(clip_index: int)
signal hit_landed(target: Node, attack: Attack)

const Attack = preload("res://scripts/combat/melee_attack.gd")
const HitDetector = preload("res://scripts/combat/melee_hit_detector.gd")
const Visual = preload("res://scripts/player/historical_character_visual.gd")

@export var combo: Array[Attack] = []

const WorldEffects = preload("res://scripts/combat/weapon_effects.gd")

const CLANG := preload("res://resources/weapons/audio/bind.wav")
const BIND_RADIUS := 0.115
var fencing := false
var guarding := false
var guard_energy := 1.0
var exhausted := false
var _guard_time := 0.0
var _guard_lock := 0.0
var _stance_hold := 0.0
var _impulse := Vector3.ZERO
var blade_heel := Vector3.INF
var blade_tip := Vector3.INF
var _previous_heel := Vector3.INF
var _deflection := 0.0
var _angular_speed := 0.0
var _blocked_phase := -1.0
var _cover_blend := 0.0
var _body_cover := 0.0
var _rebound := 0.0
var _stun := 0.0
var _cover_side := 0.0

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


func _ready() -> void:
	add_to_group(&"melee_controllers")


func is_attacking() -> bool:
	return _index >= 0


func is_recovering() -> bool:
	return is_attacking() and _elapsed >= combo[_index].hit_close


func remaining_duration() -> float:
	return combo[_index].duration() - _elapsed if is_attacking() else 0.0


func request_attack(direction: Vector3, opening := 0) -> void:
	if _stun > 0.0:
		return
	if not is_attacking():
		if not combo.is_empty():
			facing = direction
			_start_attack(clampi(opening, 0, combo.size() - 1))
		return
	var attack := combo[_index]
	if _index + 1 < combo.size() and _elapsed >= attack.chain_open and _elapsed <= attack.chain_close:
		_queued = true


func advance(delta: float, guard := false, ready := false) -> void:
	_stun = maxf(0, _stun - delta)
	_guard_lock = maxf(0, _guard_lock - delta)
	_stance_hold = maxf(0, _stance_hold - delta)
	guarding = guard and not exhausted and not is_attacking() and _guard_lock == 0 and _stun == 0
	_guard_time = _guard_time + delta if guarding else 0.0
	_cover_blend = move_toward(_cover_blend, 1.0 if guarding else 0.0, delta * 10.0)
	if not guarding and _guard_lock == 0:
		guard_energy = minf(1.0, guard_energy + delta * 0.38)
		if guard_energy >= 0.24:
			exhausted = false
	_rebound = move_toward(_rebound, 0.0, delta * 4.8)
	# Damped angular response, integrated in short steps even on slow frames.
	var remaining := minf(delta, 0.25)
	while remaining > 0:
		var dt := minf(remaining, 0.012)
		_angular_speed -= (175.0 * _deflection + 16.0 * _angular_speed) * dt
		_deflection += _angular_speed * dt
		remaining -= dt
	# Track the incoming arc while the guard is up. The wrist cannot catch up instantly.
	var lateral := 0.0
	var cover_height := 0.0
	if guarding:
		for other in get_tree().get_nodes_in_group(&"melee_controllers"):
			if other == self or other.fencing != fencing or not other.is_attacking() or other.is_recovering():
				continue
			var offset: Vector3 = other.get_parent().global_position - get_parent().global_position
			if facing.dot(offset.normalized()) <= 0.72:
				continue
			var clip: int = other.combo[other._index].clip_index
			if not fencing and other.damage_reason == &"unarmed" and offset.length_squared() < 1.65:
				# Drop the forearms into the incoming line before contact.
				if other.facing.dot(facing) < -0.56:
					cover_height = maxf(cover_height, 1.0 if clip == 1 else (0.55 if clip == 2 else 0.0))
			elif fencing and offset.length_squared() < 5.0 and clip == 6:
				lateral = -0.17
				break
	_body_cover = move_toward(_body_cover, cover_height, delta * (11.0 if cover_height > _body_cover else 6.0))
	_cover_side = move_toward(_cover_side, lateral, delta * 1.6)
	var in_stance := ready or guarding or fencing or is_attacking() or _stance_hold > 0
	stance_weight = move_toward(stance_weight, 1.0 if in_stance else 0.0,
			delta * (13.0 if in_stance else 7.0))
	if is_attacking():
		_previous_time = _elapsed
		_elapsed = minf(_elapsed + delta, combo[_index].duration())


func apply_animation(visual: Visual, flinch := Vector3.ZERO) -> void:
	if is_attacking():
		var attack := combo[_index]
		var phase := attack.clip_time(_elapsed)
		if _blocked_phase >= 0.0:
			# Return along the interrupted path. The recovery timer still runs,
			# so a blocked attack cannot be cancelled into another strike.
			var back := smoothstep(_blocked_phase, 0.90, phase)
			phase = _blocked_phase * (1.0 - back)
		visual.set_melee_pose(attack.clip_index, phase, stance_weight)
	else:
		if fencing:
			visual.set_melee_pose(5, 0.0, stance_weight)
		else:
			visual.set_melee_pose(7, _cover_blend * 0.32, stance_weight, _body_cover)
	visual.set_melee_reaction(flinch + Vector3(0.14, _deflection * 0.18, 0.08) * _rebound)


func resolve(attacker: CharacterBody3D, visual: Visual, only_target: CharacterBody3D = null, weapon_tip := Vector3.INF, blade_base := Vector3.INF) -> void:
	if not is_attacking():
		return
	var attack := combo[_index]
	var fist := weapon_tip if weapon_tip.is_finite() else visual.melee_fist_position(attack.hand)
	var first := maxf(_previous_time, attack.hit_open)
	var last := minf(_elapsed, attack.hit_close)
	if _previous_time < attack.hit_open and _elapsed >= attack.hit_open and fist.is_finite() and GameAudio.instance.audible(fist, 18.0):
		var swing_db := -13.0 if damage_reason == &"unarmed" else -8.0
		GameAudio.instance.play_event(&"swing", attacker, fist, swing_db, &"Combat")
	# The guard can intercept steel before it reaches a body capsule.
	if fencing and not _landed and _elapsed >= attack.hit_open - 0.07 and _previous_time < attack.hit_close \
			and _previous_fist.is_finite() and fist.is_finite():
		for other in get_tree().get_nodes_in_group(&"melee_controllers"):
			if other == self or not other.guarding or not other.fencing:
				continue
			var body := other.get_parent() as CharacterBody3D
			if not body or (only_target and body != only_target) or body.global_position.distance_squared_to(attacker.global_position) > 6.25:
				continue
			var ray := PhysicsRayQueryParameters3D.create(attacker.global_position + Vector3.UP * 1.25,
					body.global_position + Vector3.UP * 1.25, HitDetector.SOLID_LAYERS, [attacker.get_rid(), body.get_rid()])
			if attacker.get_world_3d().direct_space_state.intersect_ray(ray).is_empty() \
					and other.blocks(self, fist, _previous_fist, fist, attack.reaction_strength):
				_bounce()
				break
	if not _landed and first < last and _previous_fist.is_finite() and fist.is_finite():
		var from := _previous_fist.lerp(fist, inverse_lerp(_previous_time, _elapsed, first))
		var to := _previous_fist.lerp(fist, inverse_lerp(_previous_time, _elapsed, last)) + facing * reach_bonus
		var speed := _previous_fist.distance_to(fist) / (_elapsed - _previous_time)
		var strength := attack.reaction_strength * clampf(0.72 + speed * 0.07, 0.75, 1.32)
		var punch := damage_reason == &"unarmed"
		var health := _detector.find_target(attacker, facing, attack.reach + reach_bonus, from, to, only_target, punch)
		if health == null and blade_base.is_finite() and _previous_heel.is_finite():
			# Sample the entire rotating segment, clipping both endpoints to the contact window.
			var steps := clampi(ceili(from.distance_to(to) / HitDetector.FIST_RADIUS), 1, 24)
			for i in steps + 1:
				var u := float(i) / steps
				var t := inverse_lerp(_previous_time, _elapsed, lerpf(first, last, u))
				var heel := _previous_heel.lerp(blade_base, t)
				health = _detector.find_target(attacker, facing, attack.reach + reach_bonus, heel, from.lerp(to, u), only_target)
				if health:
					break
		var contact := _detector.contact_position
		var normal := _detector.contact_normal
		var zone := _detector.contact_zone
		var defender: Node
		if health:
			defender = health.get_parent().get_node_or_null("Melee")
			if not defender:
				defender = health.get_parent().get_node_or_null("Counterattack")
		if not fencing and defender and defender.blocks(self, contact, from, to, strength):
			_bounce()
		if fencing and not health and not _landed:
			var origin := attacker.global_position + Vector3.UP * 1.23
			var wall := PhysicsRayQueryParameters3D.create(origin, to, 1 | 8, [attacker.get_rid()])
			var hit := attacker.get_world_3d().direct_space_state.intersect_ray(wall)
			if not hit.is_empty():
				_bounce()
				_angular_speed = 13.0 if facing.cross(hit.normal).y >= 0.0 else -13.0
				WorldEffects.play_at(attacker, hit.position, CLANG, -13.0)
		var amount := damage
		if damage_reason == &"unarmed" and attack.clip_index == 2 and strength > 0.65 and defender:
			amount += 1
		if fencing and strength < 0.43:
			amount = maxi(1, damage - 1)
		if not _landed and health != null and health.apply_damage(amount, damage_reason, attacker, facing):
			# The first hit may have created the citizen's counterattack controller.
			if not defender:
				defender = health.get_parent().get_node_or_null("Counterattack")
			if punch and zone != &"":
				_rebound = minf(0.68, strength)
				if not health.is_dead():
					var victim := health.get_parent().get_node("CharacterVisual")
					victim.react_to_punch(zone, facing, contact, strength)
				punch_landed.emit(health.get_parent(), zone, contact)
			if defender and not health.is_dead():
				defender.absorb(facing, strength, zone)
			_stance_hold = 1.9 if punch else 0.76
			if attacker.is_inside_tree() and is_instance_valid(health):
				if health.get_parent().is_in_group(&"practice_target"):
					WorldEffects.surface_hit(attacker, contact, normal, true, false)
				else:
					get_tree().call_group(&"contact_effects", &"show_contact", health.get_parent(), contact,
							facing, strength, health.is_dead(), normal, damage_reason)
					if punch and zone != &"":
						var gain := clampf((strength - 0.45) * 9.0, -2.0, 3.0)
						GameAudio.instance.play_event(StringName("boxing/" + zone), attacker, contact, gain)
					elif strike_sound:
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
	_previous_heel = blade_base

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


func _bounce() -> void:
	if damage_reason == &"unarmed":
		_blocked_phase = combo[_index].clip_time(_elapsed)
	_landed = true
	_queued = false
	_rebound = 1.0
	_stance_hold = 1.4
	_impulse = -facing * 0.58


func absorb(direction: Vector3, strength: float, zone: StringName = &"") -> void:
	_impulse = direction * clampf(0.31 + strength * 1.55, 0.4, 1.9)
	if zone == &"chest":
		_impulse *= 1.15
	elif zone == &"abdomen":
		_impulse *= 0.56
		guard_energy = maxf(0, guard_energy - strength * 0.36)
	if damage_reason == &"unarmed":
		_stance_hold = 1.9
	_guard_lock = 0.15
	guarding = false
	_stun = (0.23 if zone == &"abdomen" else 0.08) + 0.13 * strength
	if is_attacking() and not is_recovering():
		_end_attack()


func apply_push(body: CharacterBody3D, delta: float) -> void:
	if _impulse.is_zero_approx():
		return
	var decay := exp(-10.0 * delta)
	var collision := body.move_and_collide(_impulse * (1.0 - decay) / 10.0)
	_impulse *= decay
	if collision or _impulse.length_squared() < 0.001:
		_impulse = Vector3.ZERO


func pose_blade(visual: Visual, model: Node3D, forward: Vector3) -> void:
	var wrist := visual.weapon_grip_transform()
	var aim := forward
	var lift := 0.28
	var sweep := 0.16
	if is_attacking():
		var clip := combo[_index]
		var phase := clip.clip_time(_elapsed)
		var weight := smoothstep(0.0, 0.33, phase) * (1.0 - smoothstep(0.65, 1.0, phase))
		var cut := smoothstep(0.36, 0.65, phase)
		sweep = lerpf(sweep, lerpf(-0.98, 1.12, cut) if clip.clip_index == 6 else 0.075, weight)
		lift = lerpf(lift, 0.42 - 0.74 * cut if clip.clip_index == 6 else 0.015, weight)
	aim = aim.rotated(Vector3.UP, sweep) + Vector3.UP * lift
	if guarding:
		var crossing := visual.global_position + forward * 0.73 + Vector3.UP * 1.30
		crossing += forward.cross(Vector3.UP) * _cover_side
		aim = aim.lerp((crossing - wrist.origin).normalized(), smoothstep(0, 0.105, _guard_time))
	aim = aim.rotated(Vector3.UP, _deflection) + Vector3.UP * absf(_deflection) * 0.48
	model.basis = wrist.basis.inverse() * Basis.looking_at(aim)
	var pose := wrist * model.transform
	blade_heel = pose * model.get_node("BladeHeel").position
	blade_tip = pose * model.get_node("BladeTip").position


func blocks(incoming: Node, point: Vector3, from: Vector3, to: Vector3, strength: float) -> bool:
	if not guarding or _guard_time < 0.055 or facing.dot(incoming.facing) > -0.56:
		return false
	var steel: bool = incoming.fencing
	if steel:
		if not fencing or not blade_heel.is_finite() or not incoming._previous_heel.is_finite():
			return false
		var nearest := INF
		var steps := clampi(ceili(from.distance_to(to) / 0.05), 1, 32)
		for i in steps + 1:
			var u := float(i) / steps
			var pair := Geometry3D.get_closest_points_between_segments(
					incoming._previous_heel.lerp(incoming.blade_heel, u), from.lerp(to, u), blade_heel, blade_tip)
			var gap := pair[0].distance_to(pair[1])
			if gap < nearest:
				nearest = gap
				point = pair[0].lerp(pair[1], 0.5)
		if nearest > BIND_RADIUS:
			return false
		var side := signf(facing.cross(blade_tip - blade_heel).y)
		var speed := clampf(from.distance_to(to) / maxf(0.001, incoming._elapsed - incoming._previous_time), 1.0, 11.0)
		incoming._angular_speed = (12.0 + speed) * (1.0 if side >= 0 else -1.0)
		_angular_speed = incoming._angular_speed * 0.46
		WorldEffects.play_at(get_parent(), point, CLANG, -6.0)
	elif incoming.damage_reason == &"unarmed":
		GameAudio.instance.play_event(&"boxing/block", get_parent(), point, strength * 3.0)
	else:
		return false
	_rebound = 1.0
	_impulse = -facing * strength * 0.8
	guard_energy -= (0.24 + strength * 0.24) * (0.5 if _guard_time < 0.22 else 1.0)
	if guard_energy <= 0:
		guard_energy = 0.0
		exhausted = true
		_guard_lock = 0.68
		guarding = false
	defended.emit(point, steel)
	return true


func restore_guard() -> void:
	guard_energy = 1.0
	exhausted = false
	_guard_lock = 0.0


func cancel(keep_stance := false) -> void:
	guarding = false
	_guard_time = 0.0
	_cover_blend = 0.0
	_body_cover = 0.0
	_cover_side = 0.0
	_stance_hold = 0.0
	blade_heel = Vector3.INF
	blade_tip = Vector3.INF
	_deflection = 0.0
	_angular_speed = 0.0
	_rebound = 0.0
	_stun = 0.0
	_impulse = Vector3.ZERO
	_end_attack()
	if not keep_stance:
		stance_weight = 0.0


func _start_attack(index: int) -> void:
	guarding = false
	_guard_time = 0.0
	_blocked_phase = -1.0
	_index = index
	_elapsed = 0.0
	_previous_time = 0.0
	_queued = false
	_landed = false
	_previous_fist = Vector3.INF
	_previous_heel = Vector3.INF
	attack_started.emit(combo[index].clip_index)


func _end_attack() -> void:
	_index = -1
	_elapsed = 0.0
	_previous_time = 0.0
	_queued = false
	_landed = false
	_previous_fist = Vector3.INF
	_previous_heel = Vector3.INF
