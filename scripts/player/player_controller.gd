extends CharacterBody3D

const GameAudio = preload("res://scripts/audio/audio_manager.gd")

signal died(reason: StringName)
signal combat_context_left

const HealthComponent = preload("res://scripts/combat/health_component.gd")
const MeleeController = preload("res://scripts/combat/melee_controller.gd")
const CharacterStep = preload("res://scripts/world/character_step.gd")
const Inventory = preload("res://scripts/items/weapon_inventory.gd")
const Firearm = preload("res://scripts/combat/firearm_controller.gd")
const Definition = preload("res://scripts/items/weapon_definition.gd")
const Equipment = preload("res://scripts/items/equipment_controller.gd")

var is_dead := false
var death_direction := Vector3.ZERO
var passenger_view := false
var interior_location := ""
var interior_entrance := Vector3.ZERO

const WALK_SPEED := 1.28
const SPRINT_SPEED := 4.05
const GROUND_ACCELERATION := 5.2
const GROUND_BRAKING := 9.0
const AIR_ACCELERATION := 2.0
const JUMP_SPEED := 4.2
const MOUSE_SENSITIVITY := 0.0025
const MIN_CAMERA_PITCH := -70.0
const MAX_CAMERA_PITCH := 30.0
const AIM_DISTANCE := 2.65
const AIM_SHOULDER_OFFSET := 0.58
const AIM_FOV := 55.0
const RIFLE_FOV := 58.0
const RIFLE_EYE_NEAR := 0.024
const HERO_PORTRAIT_LAYER := 20
const KNIFE_REACH_BONUS := 0.12
const FIST_REACH_BONUS := 0.055

@onready var camera_pivot: Node3D = $CameraPivot
@onready var spring_arm: SpringArm3D = $CameraPivot/SpringArm3D
# The arm positions the mount after collision. The camera can move relative to it.
@onready var _camera_mount: Node3D = $CameraPivot/SpringArm3D/CameraMount
@onready var _camera: Camera3D = _camera_mount.get_node("Camera3D")

@onready var _pivot_origin := camera_pivot.position
@onready var _camera_distance := spring_arm.spring_length
@onready var _camera_fov := _camera.fov
@onready var _camera_near := _camera.near
@onready var _camera_layers := _camera.cull_mask

@onready var character_visual := $CharacterVisual
@onready var health: HealthComponent = $Health
@onready var melee: MeleeController = $Melee
@onready var inventory: Inventory = $WeaponInventory
@onready var equipment: Equipment = $Equipment
@onready var _capsule_radius: float = $CollisionShape3D.shape.radius

var camera_yaw := 0.0
var camera_pitch := 0.0
var camera_pitch_limit := MAX_CAMERA_PITCH
var _interior_camera_clearance := INF
var _step_collision := KinematicCollision3D.new()
var _tread_probe := PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.ZERO, 1)
var _walk_camera := 0.65
var _camera_drift := Vector3.ZERO
var _camera_pullback := 0.0
var _push_time := 0.0
var _shoulder_query := PhysicsShapeQueryParameters3D.new()
var _shoulder_clearance := 1.0
var _switch_recovery := 0.0
var firearm := Firearm.new()
var _fist_combo: Array[MeleeController.Attack]
var _rifle_view := 0.0
var _rifle_eye_offset := Vector3.ZERO
var _rifle_eye_set := false


func _ready() -> void:
	add_to_group(&"pedestrian_camera")
	_fist_combo = melee.combo.duplicate()
	melee.reach_bonus = FIST_REACH_BONUS
	equipment.configure(inventory, character_visual)
	firearm.configure(inventory, equipment)
	equipment.weapon_attack_requested.connect(_on_weapon_attack)
	equipment.equipped_changed.connect(_on_equipment_changed)
	health.died.connect(_on_health_depleted)
	health.damage_taken.connect(_on_damage_taken)
	camera_yaw = rotation.y + camera_pivot.rotation.y
	camera_pitch = camera_pivot.rotation.x
	spring_arm.add_excluded_object(get_rid())
	_shoulder_query.shape = spring_arm.shape
	_shoulder_query.collision_mask = spring_arm.collision_mask
	_shoulder_query.exclude = [get_rid()]
	var portrait := character_visual.get_node_or_null("HeroSkeleton/Portrait") as Node3D
	if portrait:
		for part in portrait.find_children("*", "VisualInstance3D", true, false):
			part.layers = 1 << (HERO_PORTRAIT_LAYER - 1)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _input(event: InputEvent) -> void:
	if (event is InputEventKey or event is InputEventMouseButton) and _can_use_equipment() \
			and equipment.handle_selection(event):
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if is_dead:
		return
	if event.is_action_pressed(&"ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		interrupt_melee()
		firearm.cancel()
		_reset_rifle_view()
		_update_camera_pivot()
	elif event.is_action_pressed(&"reload_weapon") and _can_melee() and is_on_floor():
		firearm.reload(self)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"attack_primary"):
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		elif _can_melee() and _switch_recovery == 0.0 and is_on_floor() \
				and (not Input.is_action_pressed(&"sprint") or firearm.is_aiming or
					(equipment.equipped != null and equipment.equipped.is_firearm())):
			var facing := Vector3.FORWARD.rotated(Vector3.UP, camera_yaw)
			if not equipment.request_weapon_attack(facing):
				var opening := 1 if camera_pitch < deg_to_rad(-38) else (2 if camera_pitch < deg_to_rad(-25) else 0)
				melee.request_attack(facing, opening)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED \
			and _camera.is_current() and (is_physics_processing() or passenger_view):
		camera_yaw = wrapf(camera_yaw - event.screen_relative.x * MOUSE_SENSITIVITY, -PI, PI)
		camera_pitch = clampf(
			camera_pitch - event.screen_relative.y * MOUSE_SENSITIVITY,
			deg_to_rad(MIN_CAMERA_PITCH),
			deg_to_rad(camera_pitch_limit)
		)
		_update_camera_pivot()


func _physics_process(delta: float) -> void:
	if is_dead:
		return
	_switch_recovery = maxf(0.0, _switch_recovery - delta)
	var move_input := Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_backward")
	var direction := Vector3(move_input.x, 0.0, move_input.y).rotated(Vector3.UP, camera_yaw)
	var sprinting := Input.is_action_pressed(&"sprint")
	var allowed := _can_melee() and is_on_floor()
	var aiming := Input.is_action_pressed(&"aim_weapon")
	var guard := allowed and aiming and (equipment.is_unarmed() or melee.fencing)
	if guard:
		sprinting = false
	firearm.tick(self, delta, aiming and not melee.fencing, allowed)
	var rifle_requested := allowed and aiming and equipment.active_slot == Definition.Slot.RIFLE
	_rifle_view = move_toward(_rifle_view, 1.0 if rifle_requested else 0.0,
			delta * (4.8 if rifle_requested else 8.0))
	var aiming_with_knife := firearm.is_aiming and equipment.active_slot == Definition.Slot.KNIFE
	if aiming_with_knife:
		sprinting = false
	var speed := lerpf(SPRINT_SPEED, 2.85, firearm.aim) if sprinting else WALK_SPEED * lerpf(1.0, 0.53, firearm.aim)
	var grounded := is_on_floor()
	var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	var target := direction * speed * (0.48 if guard else 1.0)
	var acceleration := GROUND_ACCELERATION
	if target.length_squared() < horizontal.length_squared() or horizontal.dot(target) < 0.0:
		acceleration = GROUND_BRAKING
	if not grounded:
		acceleration = AIR_ACCELERATION
	elif not target.is_zero_approx() and horizontal.length_squared() > 0.8 * 0.8 \
			and horizontal.normalized().dot(target.normalized()) < 0.40:
		# Brake along the old heading before pushing off across it.
		target = Vector3.ZERO
		acceleration = GROUND_BRAKING
	elif not guard and not firearm.is_aiming and not melee.is_attacking() and horizontal.length_squared() <= 0.8 * 0.8 and not target.is_zero_approx() \
			and (-character_visual.global_basis.z).dot(target.normalized()) < 0.20:
		target = Vector3.ZERO
		acceleration = GROUND_BRAKING
	# Load the pushing leg without delaying the first movement tick. Retain the
	# existing braking authority through a pivot and all aerial controls.
	if grounded and acceleration == GROUND_ACCELERATION and not target.is_zero_approx():
		_push_time = minf(_push_time + delta, 0.12)
		acceleration *= lerpf(0.76, 1.0, smoothstep(0.0, 0.12, _push_time))
	else:
		_push_time = 0.0
	if grounded and target.is_zero_approx() and direction.is_zero_approx():
		acceleration *= lerpf(0.62, 1.0, smoothstep(0.0, 0.58, horizontal.length()))
	horizontal = horizontal.move_toward(target, acceleration * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.z

	if not grounded:
		velocity += get_gravity() * delta
	elif Input.is_action_just_pressed(&"jump"):
		GameAudio.instance.play_event(&"scuff", self, global_position, -9.0, &"Footsteps")
		velocity.y = JUMP_SPEED

	var start := global_position
	melee.apply_push(self, delta)
	var push := global_position - start
	var stepped := grounded and velocity.y <= 0.0 and _try_step_up(horizontal * delta)
	move_and_slide()
	if stepped:
		apply_floor_snap()
	var travel := global_position - start
	var facing := (travel - push).slide(Vector3.UP)
	if facing.length_squared() < pow(0.8 * delta, 2.0) and not direction.is_zero_approx():
		facing = direction
	if melee.is_attacking() and (not _can_melee() or not is_on_floor() or sprinting):
		interrupt_melee()
	if guard and not melee.is_attacking():
		melee.facing = Vector3.FORWARD.rotated(Vector3.UP, camera_yaw)
	melee.advance(delta, guard)
	melee.apply_animation(character_visual)
	var attack_facing := melee.is_attacking() or guard
	if attack_facing:
		facing = melee.facing
	var definition := equipment.equipped
	var point_weapon := allowed and (firearm.is_aiming or firearm.has_queued_shot() or rifle_requested)
	if not attack_facing and point_weapon:
		facing = Vector3.FORWARD.rotated(Vector3.UP, camera_yaw)
		attack_facing = true
	var reload_pose := 0.0
	if definition and firearm.reload_remaining > 0.0:
		reload_pose = sin(PI * (1.0 - firearm.reload_remaining / definition.reload_time))
	var rifle_action := firearm.rifle_action_pose()
	var arm_aim := _rifle_view if equipment.active_slot == Definition.Slot.RIFLE else firearm.aim
	character_visual.weapon_pose = [equipment.active_slot, firearm.pose_weight, arm_aim,
			camera_pitch if point_weapon else 0.0, firearm.recoil, reload_pose, melee.is_attacking(), rifle_action]
	character_visual.animate(delta, travel, facing,
			is_on_floor(), get_floor_normal() if is_on_floor() else Vector3.UP,
			velocity.y, sprinting, 1.0, true, attack_facing)
	equipment.animate_knife(delta)
	var tip := Vector3.INF
	var blade_base := Vector3.INF
	if melee.fencing and equipment.held_model():
		var forward: Vector3 = melee.facing if attack_facing else -character_visual.global_basis.z
		melee.pose_blade(character_visual, equipment.held_model(), forward)
		tip = melee.blade_tip
		blade_base = melee.blade_heel
	elif definition and not definition.strikes.is_empty():
		var knife_model := equipment.held_model()
		var blade := knife_model.get_node_or_null("BladeTip") as Marker3D if knife_model else null
		if blade:
			var wrist: Transform3D = character_visual.weapon_grip_transform()
			if melee.is_attacking():
				var ready_basis := equipment.knife_ready_basis(wrist.basis, melee.facing, firearm.aim)
				knife_model.basis = melee.blade_basis(wrist.basis, ready_basis)
				var blade_transform := wrist * knife_model.transform
				tip = blade_transform * blade.position
				var heel := knife_model.get_node_or_null("BladeHeel") as Marker3D
				if heel:
					blade_base = blade_transform * heel.position
			else:
				var ready: Vector3 = facing if point_weapon else -character_visual.global_basis.z
				equipment.align_knife(ready.normalized(), firearm.aim)
	melee.resolve(self, character_visual, null, tip, blade_base)
	_advance_walk_camera(delta, travel, grounded)
	_update_shoulder_clearance()
	_sample_rifle_eye(rifle_action, reload_pose)
	_update_camera_pivot()
	if definition and definition.is_firearm() and allowed:
		var view: Vector3 = -character_visual.global_basis.z.normalized()
		if point_weapon or _rifle_view > 0.0:
			view = Vector3.FORWARD.rotated(Vector3.RIGHT, camera_pitch).rotated(Vector3.UP, camera_yaw)
		firearm.orient_and_fire(self, _camera, view, character_visual.weapon_grip_transform().origin)
	var held := equipment.held_model()
	if held:
		character_visual.pose_held_item(held)


func _can_melee() -> bool:
	return _can_use_equipment() and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED


func _can_use_equipment() -> bool:
	return not is_dead and is_physics_processing() and can_process() and _camera.is_current() and equipment.selection_enabled()


func _on_weapon_attack(definition: Definition, direction: Vector3) -> void:
	if definition.is_firearm():
		firearm.request_shot()
	elif not definition.strikes.is_empty():
		melee.request_attack(direction)


func _on_equipment_changed(definition: Definition, _slot: int) -> void:
	if GameAudio.instance.audible(global_position, 20.0):
		GameAudio.instance.play_event(&"action", self, global_position + Vector3.UP, -10.0, &"World")
	_switch_recovery = maxf(_switch_recovery, melee.remaining_duration())
	interrupt_melee()
	firearm.weapon_changed()
	_reset_rifle_view()
	_update_camera_pivot()
	var blade := definition != null and not definition.strikes.is_empty()
	if blade and equipment.held_model() and equipment.held_model().has_node("BladeTip"):
		_switch_recovery = maxf(_switch_recovery, Equipment.KNIFE_TRANSITION)
	melee.combo = definition.strikes if blade else _fist_combo
	melee.damage = definition.damage if blade else 1
	melee.fencing = blade and definition.is_duel_blade()
	melee.reach_bonus = FIST_REACH_BONUS
	if blade:
		melee.reach_bonus = 0.0 if melee.fencing else KNIFE_REACH_BONUS
	melee.damage_reason = definition.id if melee.fencing else (&"knife" if blade else &"unarmed")
	melee.strike_sound = definition.shot_sound if blade else null


func interrupt_melee() -> void:
	if melee.is_attacking() and equipment.equipped and not equipment.equipped.strikes.is_empty():
		var model := equipment.held_model()
		if model and model.has_node("BladeTip"):
			model.basis = equipment.equipped.grip.basis
	melee.cancel()
	character_visual.set_melee_pose(0, 0.0, 0.0)


func can_be_combat_target() -> bool:
	return not is_dead and is_physics_processing() and can_process() and (collision_layer & 2) != 0


func leave_combat_context() -> void:
	_switch_recovery = 0.0
	interrupt_melee()
	firearm.cancel()
	_reset_rifle_view()
	character_visual.weapon_pose.clear()
	_update_camera_pivot()
	combat_context_left.emit()


func _notification(what: int) -> void:
	if (what == NOTIFICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT) and melee:
		interrupt_melee()
		firearm.cancel()
		_reset_rifle_view()
		_update_camera_pivot()


func _try_step_up(motion: Vector3) -> bool:
	return CharacterStep.try_step(self, motion, _capsule_radius, _step_collision, _tread_probe)


func walk_motion_strength() -> float:
	return _walk_camera


func set_walk_camera(value: float) -> void:
	_walk_camera = clampf(value, 0.0, 1.0)
	if _walk_camera == 0.0:
		_reset_walk_camera()
		_update_camera_pivot()


func _reset_walk_camera() -> void:
	_camera_drift = Vector3.ZERO
	_camera_pullback = 0.0


func _advance_walk_camera(delta: float, travel: Vector3, was_grounded: bool) -> void:
	# Filter the pivot *before* the spring-arm sweep: no unchecked rotation,
	# oscillation, FOV kick or displacement of the camera beyond the collision.
	if _walk_camera == 0.0 or passenger_view or not _camera.is_current() or travel.length_squared() > 1.0:
		_reset_walk_camera()
		return
	var horizontal := travel.slide(Vector3.UP) / delta
	var target := -horizontal.limit_length(SPRINT_SPEED) * 0.022
	var follow := 1.0 - exp(-delta * 9.0)
	var vertical := _camera_drift.y
	if was_grounded and is_on_floor():
		vertical -= clampf(travel.y, -0.17, 0.17)
	elif not was_grounded and is_on_floor():
		vertical -= 0.058 * character_visual._landing_strength
	_camera_drift = _camera_drift.lerp(target, follow)
	_camera_drift.y = clampf(vertical, -0.16, 0.16) * exp(-delta * 13.0)
	var pullback := smoothstep(0.45, SPRINT_SPEED, horizontal.length()) * 0.24
	_camera_pullback = lerpf(_camera_pullback, pullback, follow)
	if _camera_pullback < 0.0001:
		_camera_pullback = 0.0


func set_camera_pitch_limit(degrees: float = MAX_CAMERA_PITCH) -> void:
	camera_pitch_limit = degrees
	camera_pitch = minf(camera_pitch, deg_to_rad(degrees))
	_update_camera_pivot()


func set_interior_camera_clearance(distance: float) -> void:
	if distance == _interior_camera_clearance:
		return
	_interior_camera_clearance = distance
	_update_camera_pivot()


func get_game_camera() -> Camera3D:
	return _camera


func uses_rifle_sights() -> bool:
	return _rifle_view >= 0.72 and _rifle_eye_set


func _reset_rifle_view() -> void:
	_rifle_view = 0.0
	_rifle_eye_set = false


func _sample_rifle_eye(action_pose: float, reload_pose: float) -> void:
	if _rifle_view <= 0.0:
		_rifle_eye_set = false
		return
	# Keep the eye on the last sight line while the rifle recoils or leaves the shoulder.
	if _rifle_eye_set and _rifle_view >= 1.0 and (firearm.recoil > 0.0 or action_pose > 0.0 or reload_pose > 0.0):
		return
	var rifle := equipment.held_model()
	var eye := rifle.get_node_or_null("SightEye") as Marker3D if rifle else null
	if eye:
		var sight_basis := Basis(Vector3.UP, camera_yaw) * Basis(Vector3.RIGHT, camera_pitch)
		var wrist: Transform3D = character_visual.weapon_grip_transform()
		var offset := wrist.origin + sight_basis * eye.position - global_position
		_rifle_eye_offset = offset.rotated(Vector3.UP, -camera_yaw)
		_rifle_eye_set = true


func _shoulder_aim() -> float:
	return 0.0 if equipment.active_slot == Definition.Slot.RIFLE else firearm.aim


func _camera_anchor() -> Vector3:
	var upward_view := smoothstep(deg_to_rad(44.0), deg_to_rad(66.0), camera_pitch)
	return _pivot_origin + Vector3.UP * (0.66 * upward_view + _shoulder_aim() * 0.10)


func _shoulder_offset() -> Vector3:
	return Vector3.RIGHT.rotated(Vector3.UP, camera_yaw - rotation.y) * (_shoulder_aim() * AIM_SHOULDER_OFFSET)


func _update_shoulder_clearance() -> void:
	_shoulder_clearance = 1.0
	if _shoulder_aim() <= 0.0 or not _shoulder_query.shape:
		return
	_shoulder_query.transform = Transform3D(Basis.IDENTITY, to_global(_camera_anchor()))
	_shoulder_query.motion = global_basis * _shoulder_offset()
	var sweep := get_world_3d().direct_space_state.cast_motion(_shoulder_query)
	if not sweep.is_empty():
		_shoulder_clearance = sweep[0]


func _update_camera_pivot() -> void:
	var upward_view := smoothstep(deg_to_rad(44.0), deg_to_rad(66.0), camera_pitch)
	var weight := _walk_camera
	if is_finite(_interior_camera_clearance) or passenger_view or not is_physics_processing() \
			or _shoulder_aim() > 0.0 or _rifle_view > 0.0:
		weight = 0.0
	camera_pivot.position = _camera_anchor() + _shoulder_offset() * _shoulder_clearance
	camera_pivot.position += (global_basis.inverse() * _camera_drift) * weight
	var distance := lerpf(_camera_distance + _camera_pullback * weight, AIM_DISTANCE, _shoulder_aim())
	spring_arm.spring_length = minf(lerpf(distance, 0.45, upward_view), _interior_camera_clearance)
	var fov := lerpf(_camera_fov, AIM_FOV, _shoulder_aim())
	var kick: float = equipment.equipped.recoil * firearm.recoil * 0.32 if equipment.equipped else 0.0
	camera_pivot.rotation = Vector3(camera_pitch + kick, camera_yaw - rotation.y, 0.0)
	_camera.cull_mask = _camera_layers
	if not _rifle_eye_set:
		_camera.transform = Transform3D.IDENTITY
		_camera.fov = fov
		_camera.near = _camera_near
		return
	var blend := smoothstep(0.0, 1.0, _rifle_view)
	var eye := global_position + _rifle_eye_offset.rotated(Vector3.UP, camera_yaw)
	_camera.position = _camera_mount.to_local(eye) * blend
	_camera.fov = lerpf(fov, RIFLE_FOV, blend)
	_camera.near = lerpf(_camera_near, RIFLE_EYE_NEAR, blend)
	if _rifle_view > 0.62:
		_camera.set_cull_mask_value(HERO_PORTRAIT_LAYER, false)


func die(reason: StringName) -> void:
	if is_dead:
		return
	is_dead = true
	if is_in_group(&"district_explorer"):
		GameAudio.instance.music.cue(&"defeat")
	equipment.set_suspended(&"death", true)
	leave_combat_context()
	velocity = Vector3.ZERO
	if not health.is_dead():
		health.apply_damage(health.get_current_health(), reason)
	died.emit(reason)


func _on_health_depleted(reason: StringName, _source: Node, _direction: Vector3) -> void:
	if not is_dead:
		die(reason)


func _on_damage_taken(_amount: int, reason: StringName, source: Node, direction: Vector3) -> void:
	var impact := direction.slide(Vector3.UP)
	if impact.is_zero_approx() and source is Node3D:
		impact = (global_position - source.global_position).slide(Vector3.UP)
	if health.is_dead():
		death_direction = impact.normalized()
	elif is_physics_processing():
		character_visual.react_to_damage(impact, reason == &"firearm")


func respawn_at(destination: Vector3) -> void:
	_push_time = 0.0
	_reset_walk_camera()
	leave_combat_context()
	global_position = destination
	velocity = Vector3.ZERO
	character_visual.reset_locomotion()
	reset_physics_interpolation()


func revive_at(destination: Vector3) -> void:
	if not is_dead:
		return
	melee.restore_guard()
	health.restore_full()
	if health.is_dead():
		return
	character_visual.clear_blood_and_restore_head()
	respawn_at(destination)
	character_visual.leave_seat()
	death_direction = Vector3.ZERO
	_camera.make_current()
	is_dead = false
	equipment.set_suspended(&"death", false)


func map_position() -> Vector3:
	return global_position if interior_location.is_empty() else interior_entrance
