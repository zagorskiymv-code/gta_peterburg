extends RefCounted

const Player = preload("res://scripts/player/player_controller.gd")
const Melee = preload("res://scripts/combat/melee_controller.gd")
const Visual = preload("res://scripts/player/historical_character_visual.gd")
const Profile = preload("res://scripts/npc/citizen_combat_profile.gd")
const CharacterStep = preload("res://scripts/world/character_step.gd")

enum State { IDLE, ALERT, APPROACH, FIGHT, ATTACK, RECOVERY, RETURN, DISABLED }

const PROBE_INTERVAL := 0.14
const RETURN_TOLERANCE := 0.16
const REACTION_LENGTH := 0.24
const TRAIL_SPACING := 0.48
const STRIKE_ALIGNMENT := 0.94
const SOLID_LAYERS := 1 | 8

const Definition = preload("res://scripts/items/weapon_definition.gd")
var _weapon: Definition
var _model: Node3D
var _block_left := 0.0
var _block_delay := 0.0
var state := State.IDLE
var target: Player
var melee := Melee.new()
var facing := Vector3.ZERO
var needs_route_recovery := false

var _actor: CharacterBody3D
var _profile: Profile
var _anchor := Vector3.ZERO
var _trail: Array[Vector3] = []
var _strike_index := 0
var _alert_left := 0.0
var _recovery_left := 0.0
var _reaction_left := 0.0
var _reaction_side := 0.0
var _unseen_time := 0.0
var _blocked_for := 0.0
var _sight_left := 0.0
var _walk_left := 0.0
var _visible := false
var _walk_clear := false
var _step_ahead := false
var _capsule_radius: float
var _walk_direction := Vector3.ZERO
var _last_motion := Vector3.ZERO
var _ray := PhysicsRayQueryParameters3D.new()
var _obstacle := KinematicCollision3D.new()


func _init(actor: CharacterBody3D, profile: Profile, capsule_radius: float) -> void:
	_actor = actor
	_profile = profile
	_capsule_radius = capsule_radius
	melee.name = "Counterattack"
	actor.add_child(melee)


func is_active() -> bool:
	return state != State.IDLE and state != State.DISABLED


func arm(weapon: Definition, visual: Visual) -> void:
	if _weapon == weapon or not weapon or not weapon.is_duel_blade():
		return
	if _model:
		_model.queue_free()
	_weapon = weapon
	_model = weapon.model.instantiate()
	visual.right_hand_equipment_socket().add_child(_model)
	melee.fencing = true
	melee.damage = weapon.damage
	melee.damage_reason = weapon.id
	melee.strike_sound = weapon.shot_sound


func provoke(player: Player, direction: Vector3, flinch := true) -> void:
	if target != player:
		if state != State.RETURN:
			_anchor = _actor.global_position
			_trail.clear()
		target = player
		player.combat_context_left.connect(disengage)
		_sight_left = 0.0
		_walk_left = 0.0
		_unseen_time = 0.0
		_blocked_for = 0.0
		_alert_left = _profile.alert_time
		state = State.ALERT
	_reaction_left = REACTION_LENGTH if flinch else 0.0
	_reaction_side = clampf(direction.dot(_actor.global_basis.x), -1.0, 1.0)
	if melee.is_attacking():
		melee.cancel(true)
		_recovery_left = _profile.recovery_delay
		state = State.RECOVERY


func plan(delta: float) -> Vector3:
	_reaction_left = maxf(0.0, _reaction_left - delta)
	_block_delay = maxf(0.0, _block_delay - delta)
	_block_left = maxf(0.0, _block_left - delta)
	_sight_left -= delta
	_walk_left -= delta
	if state == State.RETURN:
		return _return_motion(delta)
	if not is_instance_valid(target) or not target.can_be_combat_target():
		disengage()
		return Vector3.ZERO

	var offset := target.global_position - _actor.global_position
	var horizontal := offset.slide(Vector3.UP)
	var distance := horizontal.length()
	if offset.length_squared() > _profile.chase_radius * _profile.chase_radius \
			or _actor.global_position.distance_squared_to(_anchor) > _profile.chase_radius * _profile.chase_radius:
		disengage()
		return Vector3.ZERO
	facing = melee.facing if melee.is_attacking() else horizontal.normalized()
	if _sight_left <= 0.0:
		_sight_left = PROBE_INTERVAL
		_visible = absf(offset.y) <= 0.85 and _has_line_of_sight()
	_unseen_time = 0.0 if _visible else _unseen_time + delta
	if _unseen_time >= _profile.lost_sight_time:
		disengage()
		return Vector3.ZERO

	if melee.is_attacking():
		state = State.RECOVERY if melee.is_recovering() else State.ATTACK
		return Vector3.ZERO
	if state == State.ALERT:
		_alert_left -= delta
		if _alert_left > 0.0:
			return Vector3.ZERO
		state = State.FIGHT
	var fight_radius := _weapon.range_m + 0.19 if _weapon else _profile.fight_distance
	if _visible and _reaction_left == 0 and distance <= fight_radius and target.melee.is_attacking() \
			and not target.melee.is_recovering() and _block_delay == 0 and (-_actor.global_basis.z).dot(facing) > 0.83:
		_block_left = 0.48 if _weapon and _weapon.slot == Definition.Slot.SWORD else 0.39
		_block_delay = 1.35
	if _block_left > 0:
		state = State.FIGHT
		return Vector3.ZERO
	if state == State.RECOVERY:
		_recovery_left -= delta
		if _recovery_left > 0.0:
			return Vector3.ZERO
		state = State.FIGHT
	if not _visible:
		return Vector3.ZERO

	var approach_stop := _weapon.range_m * 0.82 if _weapon else minf(_profile.approach_stop, fight_radius)
	if distance > fight_radius:
		state = State.APPROACH
	elif state != State.APPROACH or distance <= approach_stop:
		state = State.FIGHT
	if state == State.APPROACH:
		return _steer(facing, distance - approach_stop * 0.9, _profile.approach_speed, delta)

	var moves := _weapon.strikes if _weapon else _profile.strikes
	var strike := moves[_strike_index % moves.size()]
	# The wider fight radius is for entering guard. Start the clip only when
	# the trajectory of its fist can plausibly reach the target's capsule.
	var strike_distance := minf(fight_radius, strike.reach * (0.81 if _weapon else 0.91))
	if distance > strike_distance:
		return _steer(facing, distance - strike_distance * 0.93, _profile.guard_speed, delta)
	_blocked_for = 0.0
	_last_motion = Vector3.ZERO
	if _reaction_left == 0.0 and _actor.is_on_floor() and (-_actor.global_basis.z).dot(facing) >= STRIKE_ALIGNMENT:
		_sight_left = PROBE_INTERVAL
		_visible = _has_line_of_sight()
		if not _visible:
			return Vector3.ZERO
		melee.combo.assign([strike])
		melee.request_attack(facing)
		_strike_index += 1
		state = State.ATTACK
	return Vector3.ZERO


func animate(visual: Visual, delta: float) -> void:
	if not melee.is_attacking():
		melee.facing = facing
	melee.advance(delta, _block_left > 0 and state == State.FIGHT, is_active() and state != State.RETURN)
	var weight := smoothstep(0.0, REACTION_LENGTH, _reaction_left)
	if visual.punch_zone != &"":
		weight *= 0.24
	melee.apply_animation(visual, Vector3(0.21, _reaction_side * 0.24, -_reaction_side * 0.085) * weight)


func try_step(motion: Vector3) -> bool:
	return _step_ahead and _actor.is_on_floor() and _actor.velocity.y <= 0.0 \
			and CharacterStep.try_step(_actor, motion, _capsule_radius, _obstacle)


func after_motion(visual: Visual) -> void:
	if not is_instance_valid(target):
		return
	if _model and not facing.is_zero_approx():
		melee.pose_blade(visual, _model, facing)
	var last := _anchor if _trail.is_empty() else _trail[-1]
	if last.distance_squared_to(_actor.global_position) > TRAIL_SPACING * TRAIL_SPACING:
		_trail.append(_actor.global_position)
		if _trail.size() * TRAIL_SPACING > _profile.chase_radius * 1.6:
			disengage()
			return
	if melee.is_attacking():
		if not _actor.is_on_floor() or not target.can_be_combat_target():
			disengage()
			return
		melee.resolve(_actor, visual, target, melee.blade_tip, melee.blade_heel)
		if is_instance_valid(target) and not melee.is_attacking():
			_recovery_left = _profile.recovery_delay
			state = State.RECOVERY
		elif melee.is_recovering():
			state = State.RECOVERY


func disengage() -> void:
	if state == State.IDLE or state == State.DISABLED or state == State.RETURN:
		return
	_clear_target()
	melee.cancel(true)
	state = State.RETURN
	facing = Vector3.ZERO
	_walk_left = 0.0
	_blocked_for = 0.0
	_last_motion = Vector3.ZERO


func disable() -> void:
	_clear_target()
	_trail.clear()
	melee.cancel()
	state = State.DISABLED


func _clear_target() -> void:
	_block_left = 0.0
	_block_delay = 0.0
	if _model:
		_model.queue_free()
		_model = null
		_weapon = null
		melee.fencing = false
		melee.damage = 1
		melee.damage_reason = &"unarmed"
		melee.strike_sound = null
	if is_instance_valid(target):
		target.combat_context_left.disconnect(disengage)
	target = null


func _return_motion(delta: float) -> Vector3:
	var destination := _anchor if _trail.is_empty() else _trail[-1]
	var offset := (destination - _actor.global_position).slide(Vector3.UP)
	while offset.length_squared() <= RETURN_TOLERANCE * RETURN_TOLERANCE and not _trail.is_empty():
		_trail.pop_back()
		_walk_left = 0.0
		destination = _anchor if _trail.is_empty() else _trail[-1]
		offset = (destination - _actor.global_position).slide(Vector3.UP)
	if offset.length_squared() <= RETURN_TOLERANCE * RETURN_TOLERANCE:
		if melee.stance_weight == 0.0 and _reaction_left == 0.0:
			state = State.IDLE
		return Vector3.ZERO
	return _steer(offset.normalized(), offset.length(), _profile.guard_speed, delta)


func _steer(direction: Vector3, remaining: float, speed: float, delta: float) -> Vector3:
	if _walk_left <= 0.0:
		_walk_left = PROBE_INTERVAL
		_walk_direction = direction
		_walk_clear = _can_walk(direction, remaining)
	var moved := _actor.get_position_delta().dot(_last_motion.normalized())
	var walkable := _walk_clear and _walk_direction.dot(direction) > 0.84
	if walkable and (moved > 0.002 or _last_motion.is_zero_approx()):
		_blocked_for = 0.0
	else:
		_blocked_for += delta
	if _blocked_for >= _profile.blocked_time:
		if state == State.RETURN:
			needs_route_recovery = true
			_trail.clear()
			_reaction_left = 0.0
			melee.cancel()
			state = State.IDLE
		else:
			disengage()
		return Vector3.ZERO
	_last_motion = direction * minf(speed, remaining / delta) if walkable else Vector3.ZERO
	return _last_motion


func _can_walk(direction: Vector3, remaining: float) -> bool:
	_step_ahead = false
	if not _actor.is_on_floor():
		return false
	var step := direction * minf(0.34, remaining)
	if _actor.test_move(_actor.global_transform, step, _obstacle, 0.01) \
			and _obstacle.get_normal().dot(Vector3.UP) < cos(_actor.floor_max_angle):
		_step_ahead = CharacterStep.height_at(_actor, step, _capsule_radius, _obstacle) > 0.0
		if not _step_ahead:
			return false
	var ahead := _actor.global_position + step
	_ray.from = ahead + Vector3.UP * 0.30
	_ray.to = ahead - Vector3.UP * 0.29
	_ray.collision_mask = 1
	_ray.exclude = [_actor.get_rid()]
	var floor_hit := _actor.get_world_3d().direct_space_state.intersect_ray(_ray)
	return not floor_hit.is_empty() and floor_hit.normal.dot(Vector3.UP) >= cos(_actor.floor_max_angle)


func _has_line_of_sight() -> bool:
	_ray.from = _actor.global_position + Vector3.UP * 1.25
	_ray.to = target.global_position + Vector3.UP * 1.25
	_ray.collision_mask = SOLID_LAYERS
	_ray.exclude = [_actor.get_rid(), target.get_rid()]
	return _actor.get_world_3d().direct_space_state.intersect_ray(_ray).is_empty()
