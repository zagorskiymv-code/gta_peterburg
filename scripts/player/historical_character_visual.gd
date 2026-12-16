extends Node3D

const GameAudio = preload("res://scripts/audio/audio_manager.gd")

enum Pose { IDLE, WALK, RUN, JUMP, FALL, LAND }

const Appearance = preload("res://scripts/player/human_appearance.gd")
const Detail = preload("res://scripts/player/character_detail.gd")
const HeroAnimation = preload("res://scripts/player/hero_animation.gd")
const HeroRig = preload("res://scripts/player/hero_rig.gd")
const HeroCostume = preload("res://scripts/player/hero_costume.gd")
const BoxingMotion = preload("res://scripts/player/boxing_motion.gd")
const FootPlacement = preload("res://scripts/player/human_foot_placement.gd")
const Materials = preload("res://scripts/player/character_materials.gd")

const HIP_HEIGHT := 0.934
const HERO_STANDING_HIP := 0.949
const THIGH := 0.425
const SHIN := 0.420
const ANKLE_HEIGHT := 0.108
const TURN_SPEED := 12.0
const HIP_HALF_WIDTH := 0.108
const STANDING_HALF_WIDTH := 0.084
const WALK_HALF_WIDTH := 0.068
const RUN_HALF_WIDTH := 0.073
const DAMAGE_REACTION_TIME := 0.37
# A small resting toe-out, as seen in the CMU standing clips 82_08 and 140_06.
const STANDING_TOE_OUT := deg_to_rad(9.0)
const WALK_TOE_OUT := deg_to_rad(4.0)
const RUN_TOE_OUT := deg_to_rad(2.0)

const MAX_BLOOD_MARKS := 6
const HEAD_CENTER := Vector3(0, 0.181, -0.006)
const HEAD_RADIUS := 0.114

@onready var body: Node3D = $Body
@onready var head: Node3D = $Body/UpperBody/Head
@onready var arms: Array[Node3D] = [$Body/UpperBody/LeftArmPivot, $Body/UpperBody/RightArmPivot]
@onready var elbows: Array[Node3D] = [$Body/UpperBody/LeftArmPivot/Elbow, $Body/UpperBody/RightArmPivot/Elbow]
@onready var legs: Array[Node3D] = [$Body/LeftLegPivot, $Body/RightLegPivot]
@onready var knees: Array[Node3D] = [$Body/LeftLegPivot/Knee, $Body/RightLegPivot/Knee]
@onready var ankles: Array[Node3D] = [$Body/LeftLegPivot/Knee/Ankle, $Body/RightLegPivot/Knee/Ankle]

@onready var upper_body: Node3D = $Body/UpperBody

@export_range(8.0, 12.0, 0.5) var run_lean_degrees := 10.0
@export_range(0.06, 0.15, 0.005) var run_foot_lift := 0.115
@export var use_hero_rig := false
@export var redesigned_hero := false
@export var hero_wears_hat := false
@export var enable_melee_animation := false

var pose := Pose.IDLE
var phase := 0.0
var breath := 0.0
var movement_blend := 0.0
var run_blend := 0.0
var lean := 0.0
var previous_speed := 0.0
var airborne_blend := 0.0
var falling_blend := 0.0
var landing_time := 0.0
var air_time := 0.0
var _landing_strength := 0.0
var feet: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var _idle_time := 0.0
var _blink_time := 0.0
var _blink_period := 3.6
var appearance: Appearance = Appearance.create(0, Color("#c48c6f"), Color("#504033"), 0, 0)
var _portrait: MeshInstance3D
var _eyes: MeshInstance3D
var _portrait_tier := 0
var _portrait_root: Node3D
var _blink_frame := 0
const Cloth = preload("res://scripts/player/cloth_drape.gd")
var _cloth: Cloth
var _sleeve_rigs: Array[Skeleton3D] = []
var _rein_grips: Array[Marker3D] = [null, null]
# Only occupied traffic vehicles opt in. All other poses stay on the normal rig path.
var cache_driver_pose := false
var _driver_steering := INF
const GaitProfile = preload("res://scripts/npc/gait_profile.gd")
var gait_profile: GaitProfile
var carry_arm := -1
var _walk_extension := 1.0
var character_lod := 0
var _attention_yaw := 0.0
var _presence_clock := 0.0
var _presence_offset := 0.0
var _cuff_countdown := 0.0
var _cuff_index := 0
var _eye_offset := Vector2.ZERO
var _hero_rig: HeroRig
var _hero_motion: HeroAnimation
var shoe_gain_db := 0.0
var shoe_pitch := 1.0
var body_mass_scale := 1.0
var _audio_step_gain := 0.0
var _hard_turn := false
var _breath_delay := 0.0
var _foot_placement := FootPlacement.new()
var _braking := 0.0
var _balance := preload("res://scripts/player/human_balance.gd").new()
var _knee_poles := Vector2.ZERO
var _predicted_landing: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _landing_sound := false
var _pending_scuff := 0.0
var _gait_offsets: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _ankle_axes: Array[Basis] = [Basis.IDENTITY, Basis.IDENTITY]
var _boxing := BoxingMotion.new()
var _melee_weight := 0.0
var _melee_clip := 0
var _melee_time := 0.0
var _melee_reaction := Vector3.ZERO
var _damage_direction := Vector3.ZERO
var punch_zone: StringName
var _punch_side := 0.0
var _punch_force := 0.0
var _damage_elapsed := DAMAGE_REACTION_TIME
var _damage_weight := 0.0
var _firearm_hit := false
var _blood_marks: Array[MeshInstance3D] = []
var _hidden_head_parts: Array[Node3D] = []
var _neck_cap: MeshInstance3D
var weapon_pose: Array = []
const Slot = preload("res://scripts/items/weapon_definition.gd").Slot
const WeaponPose = preload("res://scripts/player/weapon_pose.gd")


func _ready() -> void:
	Detail.apply(self)
	for arm in arms:
		_sleeve_rigs.append(arm.get_node("SleeveRig"))
	if redesigned_hero:
		_portrait = HeroCostume.fit(self, hero_wears_hat)
		_eyes = head.get_node("IrisAndSclera")
	else:
		_portrait = head.get_node("Skull")
		_eyes = head.get_node("PortraitDetails")
	_portrait_root = head
	if get_parent() is CharacterBody3D:
		add_to_group(&"humanoid_hit_visual")
	_blink_period = 3.15 + float(abs(hash(str(get_path()))) % 125) * 0.01
	_blink_time = fposmod(float(get_instance_id()) * .113, _blink_period)
	if use_hero_rig:
		enable_skeletal_visual()


func enable_skeletal_visual() -> void:
	if _hero_rig:
		return
	_hero_rig = HeroRig.new()
	_hero_rig.name = "HeroSkeleton" if use_hero_rig else "HumanoidSkeleton"
	add_child(_hero_rig)
	_portrait_root = _hero_rig.build(self, use_hero_rig)
	_hero_motion = HeroAnimation.new()
	_hero_motion.name = "HeroMotion" if use_hero_rig else "HumanoidMotion"
	_hero_motion.enable_melee = enable_melee_animation
	add_child(_hero_motion)
	if redesigned_hero:
		body.position.y = HERO_STANDING_HIP
	_pose_standing_feet()
	_sync_hero_rig()


func configure_portrait(profile: int, skin: Color, hair: Color, portrait_seed := 0,
		outfit := 0) -> void:
	appearance = Appearance.create(profile, skin, hair, portrait_seed, outfit)
	Detail.configure_face(_portrait_root, appearance)
	var skin_material := Materials.anatomical_skin(appearance.skin, appearance.age)
	for elbow in elbows:
		for part in ["Hand", "Thumb", "AnatomicalHand"]:
			elbow.get_node(part).material_override = skin_material
	if _hero_rig:
		_hero_rig.set_hand_material(skin_material)
	_blink_period = 3.1 + posmod(appearance.seed_value, 151) * .01
	_blink_time = fposmod(float(posmod(appearance.seed_value, 809)) * .113, _blink_period)
	_blink_frame = 0


func apply_stature() -> void:
	appearance.fit(self)
	body_mass_scale = appearance.relative_mass


func set_portrait_lod(tier: int) -> void:
	_portrait_tier = clampi(tier, 0, 3)
	# The mesh's baked index LOD remains screen-size driven even for a static
	# driver. Keep the same shape at every distance; drop only fine motion.
	if _portrait_tier >= 2:
		_eyes.position = Vector3.ZERO
		_portrait.set_blend_shape_value(0, 0.)
		_blink_frame = 0
		if not redesigned_hero:
			_portrait.set_blend_shape_value(1, 0.)


func pose_expression(gaze: Vector2, speech: float) -> void:
	if _portrait_tier >= 2 or not _hidden_head_parts.is_empty():
		return
	# Tiny conjugate movements within the sockets, never a head-sized pivot.
	var xy := gaze.limit_length(1.)
	_eyes.position = Vector3(xy.x * .0019, xy.y * .00115, 0.)
	if not redesigned_hero:
		var mouth := clampf(speech, 0., 1.)
		if _portrait_tier == 1:
			mouth = snappedf(mouth, .25)
		if absf(_portrait.get_blend_shape_value(1) - mouth) > .005:
			_portrait.set_blend_shape_value(1, mouth)


func rein_grip(index: int) -> Marker3D:
	if _rein_grips[index] == null:
		var elbow := elbows[index]
		var grip := Marker3D.new()
		grip.name = "LeftReinGrip" if index == 0 else "RightReinGrip"
		grip.position = elbow.get_node("Hand").position
		elbow.add_child(grip)
		_rein_grips[index] = grip
	return _rein_grips[index]


func set_idle_phase(phase_offset: float) -> void:
	breath = fposmod(phase_offset, TAU)


func is_motion_settled() -> bool:
	return pose == Pose.IDLE and movement_blend <= 0.01 and not _foot_placement.settling \
			and not (_damage_elapsed < DAMAGE_REACTION_TIME)


func is_damage_reacting() -> bool:
	return _damage_elapsed < DAMAGE_REACTION_TIME


func seed_presence(offset: float) -> void:
	_presence_offset = offset
	_presence_clock = 19.0 * offset
	_cuff_countdown = 4.1 + 7.3 * offset
	_cuff_index = int(offset >= 0.5)
	_blink_time = _blink_period * offset
	phase = offset
	set_idle_phase(offset * TAU)


func _focus(delta: float, yaw: float, pitch: float, speech: float) -> void:
	var response := gait_profile.response if gait_profile else 1.0
	var limit := clampf(yaw, -0.68, 0.68)
	var lag := limit - _attention_yaw
	_attention_yaw = move_toward(_attention_yaw, limit, delta * 2.5 * response)
	# Absolute neck targets: the skeletal solver already eased last frame's
	# head, so accumulating another yaw here would feed back at high frame rates.
	head.rotation.y = _attention_yaw + _balance.turn * 0.18 - (upper_body.rotation.y + body.rotation.y) * 0.48
	head.rotation.x = pitch - upper_body.rotation.x * 0.32
	if character_lod < 2:
		var glance := sin(_presence_clock * 3.73) * sin(_presence_clock * 1.67)
		var target := Vector2(clampf(-lag * 2.2 + 0.17 * glance, -1.0, 1.0),
				clampf(pitch * 2.4 + 0.05 * cos(_presence_clock * 2.1), -1.0, 1.0))
		_eye_offset = _eye_offset.lerp(target, 1.0 - exp(-delta * 28.0))
		pose_expression(_eye_offset, speech)


func pose_attention(delta: float, look_yaw: float, talking: bool) -> void:
	_presence_clock += delta
	var pitch := 0.0
	if character_lod < 2:
		var quiet := (1.0 - movement_blend) * (1.0 - airborne_blend)
		var shift := sin(_presence_clock * 0.83) * quiet
		upper_body.rotation.z -= shift * 0.021
		upper_body.rotation.x += 0.009 * quiet * sin(breath)
		upper_body.rotation.y += shift * 0.027
		pitch = quiet * (0.013 * sin(_presence_clock * 1.19) - 0.009)
		if talking:
			pitch += 0.055 * sin(_presence_clock * 4.3)
		elif character_lod == 0 and gait_profile and gait_profile.kind != GaitProfile.Kind.PARADE:
			if quiet > 0.91:
				_cuff_countdown -= delta
			if _cuff_countdown < 0.0:
				_cuff_index = 1 - _cuff_index
				_cuff_countdown = 9.5 + 4.5 * (1.0 + sin(_presence_clock + _presence_offset))
			if _cuff_countdown < 1.48:
				# Ease the hand up the coat front, then release the cloth.
				var touch := smoothstep(0.0, 0.52, _cuff_countdown) * (1.0 - smoothstep(0.86, 1.48, _cuff_countdown)) * quiet
				var side := -1.0 if _cuff_index == 0 else 1.0
				var arm := arms[_cuff_index]
				arm.rotation.x = lerpf(arm.rotation.x, 0.18, touch)
				arm.rotation.z = lerpf(arm.rotation.z, -side * 0.125, touch)
				_bend_elbow(_cuff_index, lerpf(elbows[_cuff_index].rotation.x, 1.74, touch))
				pitch -= 0.105 * touch
	_focus(delta, look_yaw, pitch, 0.0)
	_sync_hero_rig()


func reset_locomotion() -> void:
	if _cloth:
		_cloth.reset()
	pose = Pose.IDLE
	phase = 0.0
	movement_blend = 0.0
	run_blend = 0.0
	lean = 0.0
	previous_speed = 0.0
	airborne_blend = 0.0
	falling_blend = 0.0
	landing_time = 0.0
	air_time = 0.0
	_landing_strength = 0.0
	_braking = 0.0
	punch_zone = &""
	_damage_elapsed = DAMAGE_REACTION_TIME
	_damage_weight = 0.0
	_foot_placement.reset()
	_balance.reset()
	_knee_poles = Vector2.ZERO
	body.rotation = Vector3.ZERO
	_hard_turn = false
	_landing_sound = false
	_pending_scuff = 0.0
	_breath_delay = 0.0


func head_hit_center() -> Vector3:
	return head.to_global(HEAD_CENTER)


func head_hit_radius() -> float:
	return HEAD_RADIUS * head.global_basis.y.length()


func remove_head() -> void:
	if not _hidden_head_parts.is_empty():
		return
	for node in _portrait_root.get_children():
		var part := node as Node3D
		if part is MeshInstance3D and part in _blood_marks:
			_blood_marks.erase(part)
			part.hide()
			part.queue_free()
		elif part and part.visible and part.name != &"Neck":
			part.hide()
			_hidden_head_parts.append(part)
	var cut := SphereMesh.new()
	cut.radius = 0.047
	cut.height = 0.026
	cut.radial_segments = 10
	cut.rings = 4
	var blood := StandardMaterial3D.new()
	blood.albedo_color = Color("#681518")
	blood.roughness = 0.78
	cut.material = blood
	_neck_cap = MeshInstance3D.new()
	_neck_cap.mesh = cut
	_neck_cap.position = Vector3(0, 0.076 if redesigned_hero else 0.097, 0)
	_portrait_root.add_child(_neck_cap)


func clear_blood_marks() -> void:
	for mark in _blood_marks:
		mark.hide()
		mark.queue_free()
	_blood_marks.clear()


func clear_blood_and_restore_head() -> void:
	clear_blood_marks()
	for part in _hidden_head_parts:
		if is_instance_valid(part):
			part.show()
	_hidden_head_parts.clear()
	if is_instance_valid(_neck_cap):
		_neck_cap.hide()
		_neck_cap.queue_free()
	_neck_cap = null


func stick_blood_mark(mark: MeshInstance3D, at: Vector3, normal: Vector3, size: float) -> void:
	var anchor: Node3D = upper_body
	var point := upper_body.to_local(at)
	var outward := (upper_body.global_basis.inverse() * normal).slide(Vector3.UP).normalized()
	if outward.is_zero_approx():
		outward = Vector3.FORWARD
	var head_distance := at.distance_to(head_hit_center())
	if head_distance < head_hit_radius() * 1.18 and _hidden_head_parts.is_empty():
		anchor = _portrait_root
		outward = (at - head_hit_center()).normalized()
		point = anchor.to_local(head_hit_center() + outward * head_hit_radius() * 0.98)
		outward = (anchor.global_basis.inverse() * outward).normalized()
	elif point.y < -0.07 or (absf(point.x) > 0.23 and point.y < 0.45):
		var side := 0 if point.x < 0.0 else 1
		var leg_hit := point.y < -0.07
		anchor = legs[side] if leg_hit else arms[side]
		var joint := knees[side] if leg_hit else elbows[side]
		point = anchor.to_local(at)
		if point.y < joint.position.y:
			anchor = joint
			point = anchor.to_local(at)
		outward = (anchor.global_basis.inverse() * normal).slide(Vector3.UP).normalized()
		if outward.is_zero_approx():
			outward = Vector3.FORWARD
		point = Vector3(0.0, clampf(point.y, -0.27 if leg_hit else -0.23, -0.03), 0.0)
		point += outward * (0.080 if leg_hit else 0.060)
		size *= 0.73
	else:
		if not _hidden_head_parts.is_empty() and head_distance < head_hit_radius() * 1.4:
			point.y = 0.435
		var tangent := Vector3(outward.z, 0.0, -outward.x)
		var across := clampf(point.dot(tangent), -0.072, 0.072)
		var radius := Vector3(0.224, 0.0, 0.162 if outward.z < 0.0 else 0.143)
		point = Vector3(outward.x * radius.x, clampf(point.y, -0.065, 0.435), outward.z * radius.z) + tangent * across
	if outward.is_zero_approx():
		outward = Vector3.FORWARD
	if _blood_marks.size() >= MAX_BLOOD_MARKS:
		var oldest: MeshInstance3D = _blood_marks.pop_front()
		oldest.hide()
		oldest.queue_free()
	anchor.add_child(mark)
	var up := Vector3.FORWARD if absf(outward.y) > 0.92 else Vector3.UP
	var basis := Basis.looking_at(-outward, up).rotated(outward, randf_range(-0.7, 0.7))
	mark.transform = Transform3D(basis.scaled(Vector3.ONE * size), point + outward * 0.01)
	_blood_marks.append(mark)


func set_melee_pose(clip_index: int, time: float, weight: float, body_cover := 0.0) -> void:
	_boxing.body_cover = body_cover
	_melee_clip = clip_index
	_melee_time = time
	_melee_weight = weight


func enable_melee_support() -> void:
	if _hero_motion and not enable_melee_animation:
		_hero_motion.enable_melee_support()
		enable_melee_animation = true


func set_melee_reaction(rotation_offset: Vector3) -> void:
	_melee_reaction = rotation_offset


func react_to_punch(zone: StringName, direction: Vector3, contact: Vector3, force: float) -> void:
	react_to_damage(direction)
	punch_zone = zone
	var side := to_local(contact).x
	_punch_side = clampf(side * 6.0 + _damage_direction.x, -1.0, 1.0)
	_punch_force = clampf(0.58 + force * 0.76, 0.6, 1.25)


func react_to_damage(direction: Vector3, firearm_hit := false) -> void:
	punch_zone = &""
	var local := (global_basis.inverse() * direction).slide(Vector3.UP)
	_damage_direction = local.normalized() if not local.is_zero_approx() else Vector3.BACK
	# Restart the impulse from the current weight instead of accumulating joint offsets.
	_firearm_hit = firearm_hit
	_damage_elapsed = (0.022 if firearm_hit else 0.042) * clampf(_damage_weight, 0.0, 1.0)


func melee_fist_position(index: int) -> Vector3:
	return _hero_rig.fist_position(index) if _hero_rig else Vector3.INF


func right_hand_equipment_socket() -> BoneAttachment3D:
	return _hero_rig.right_hand_equipment_socket() if _hero_rig else null


func stowed_equipment_socket(slot: int) -> Node3D:
	return _hero_rig.stowed_equipment_socket(slot) if _hero_rig else null


func set_sidearm_carriers(has_revolver: bool, has_knife: bool) -> void:
	if redesigned_hero and _hero_rig:
		_hero_rig.set_sidearm_carriers(has_revolver, has_knife)


func weapon_grip_transform() -> Transform3D:
	var hand := elbows[1].get_node("Hand") as Node3D
	return Transform3D(elbows[1].global_basis.orthonormalized(), hand.global_position)


func animate(delta: float, displacement: Vector3, direction: Vector3, grounded: bool,
		floor_normal: Vector3, vertical_speed: float, sprinting: bool, stride_scale := 1.0,
		place_feet := false, attack_facing := false, sync_pose := true) -> void:
	_advance_blink(delta)
	_sample_damage_reaction(delta)
	if delta <= 0.0:
		return
	var distance := Vector2(displacement.x, displacement.z).length()
	var speed := distance / delta
	_idle_time = fposmod(_idle_time + delta, 12.0)
	var turn_error := 0.0
	if not direction.is_zero_approx():
		var target := Vector3(direction.x, 0, direction.z)
		if get_parent() is Node3D:
			target = (get_parent() as Node3D).global_basis.inverse() * target
		var target_yaw := atan2(-target.x, -target.z)
		turn_error = angle_difference(rotation.y, target_yaw)
		var turn_rate := lerpf(4.5, 9.0, smoothstep(0.1, 1.8, speed)) if place_feet and grounded else TURN_SPEED
		if attack_facing:
			turn_rate = 23.0
		rotation.y = rotate_toward(rotation.y, target_yaw, turn_rate * delta)

	_balance.advance(delta, displacement, global_basis.orthonormalized(), grounded,
			_damage_direction * _damage_weight)
	var near := GameAudio.instance.audible(global_position, 23.0)
	if near:
		var mass := clampf(body_mass_scale * global_basis.y.length(), 0.65, 1.45)
		_audio_step_gain = lerpf(-5.0, 3.5, smoothstep(0.35, 4.0, speed)) + shoe_gain_db + linear_to_db(mass)
	var hard_turn := grounded and previous_speed > 1.25 and (
			absf(turn_error) > 1.15 or (previous_speed > 2.4 and previous_speed - speed > 7.0 * delta))
	_pending_scuff = maxf(0.0, _pending_scuff - delta) if grounded else 0.0
	if near and hard_turn and not _hard_turn:
		_pending_scuff = 0.16
	_hard_turn = hard_turn
	_breath_delay -= delta
	if near and _breath_delay <= 0.0 and (sprinting and speed > 2.4 or is_damage_reacting()):
		GameAudio.instance.play_event(&"breath", self, global_position + Vector3.UP * 1.45, -5.0)
		_breath_delay = 0.85
	var blend := 1.0 - exp(-delta * 14.0)
	var active := grounded and speed > 0.045
	var deceleration := (previous_speed - speed) / delta
	var brake_weight := smoothstep(2.0, 7.5, deceleration) * smoothstep(0.25, 2.4, previous_speed)
	_braking = lerpf(_braking, brake_weight if grounded else 0.0, 1.0 - exp(-delta * 10.0))
	var gait_start := 1.7 if sprinting else 2.05
	var gait_end := 3.45 if sprinting else 3.75
	var gait_speed := smoothstep(gait_start, gait_end, speed) if active else 0.0
	var motion_weight := smoothstep(0.045, 0.65, speed) if active else 0.0
	movement_blend = lerpf(movement_blend, motion_weight, blend)
	run_blend = lerpf(run_blend, gait_speed, blend)
	var accelerating := grounded and speed > 0.08 and speed - previous_speed > delta * 3.0
	var desired_lean := maxf(movement_blend * 0.18 + run_blend * 0.82, 0.55 if accelerating else 0.0)
	lean = lerpf(lean, desired_lean if active else 0.0, 1.0 - exp(-delta * (11.0 if active else 16.0)))
	previous_speed = speed
	airborne_blend = lerpf(airborne_blend, 0.0 if grounded else 1.0, blend)
	falling_blend = lerpf(falling_blend, 1.0 if not grounded and vertical_speed < -0.25 else 0.0, blend)
	landing_time = maxf(landing_time - delta, 0)
	if grounded:
		if air_time > 0.12:
			landing_time = 0.19
			_landing_sound = near and place_feet
			if _hero_motion:
				# Ground contact must settle faster than the transition between airborne poses.
				airborne_blend = minf(airborne_blend, 0.18)
		air_time = 0.0
	else:
		air_time += delta
		_landing_sound = false
		_landing_strength = smoothstep(0.8, 5.0, -vertical_speed)
		landing_time = 0.0

	if not grounded:
		pose = Pose.FALL if vertical_speed < -0.25 else Pose.JUMP
	elif landing_time > 0.0:
		pose = Pose.LAND
	elif active:
		pose = Pose.RUN if run_blend >= 0.5 else Pose.WALK
	else:
		pose = Pose.IDLE

	var full_stride := lerpf(HeroAnimation.WALK_STRIDE, HeroAnimation.RUN_STRIDE, run_blend)
	var world_scale := global_basis.z.length()
	# Below the full-stride cap a profile's shorter step still increases
	# cadence. Otherwise the stride_scale division and multiplication cancel.
	var cadence := lerpf(0.95, 1.5, run_blend)
	if gait_profile:
		cadence /= gait_profile.stride
	var shortened_stride := speed / (cadence * world_scale)
	var stride := clampf(shortened_stride / stride_scale, 0.35, full_stride)
	var lateral := absf(_balance.direction.x)
	# Side steps land wider and sooner. Shorten the returning leg rather than
	# crossing both ankles under the body when facing away from the travel axis.
	stride = minf(stride, lerpf(full_stride, 0.48, smoothstep(0.16, 0.97, lateral)))
	stride *= 1.0 - 0.14 * maxf(_balance.direction.z, 0.0)
	if place_feet:
		stride *= _foot_placement.stride_factor
	if active:
		# During support, local foot travel cancels the body's world travel.
		var visible_stride := stride * stride_scale * world_scale * maxf(movement_blend, 0.4)
		phase = fposmod(phase + minf(distance / visible_stride, delta * 2.5), 1.0)
	breath = fposmod(breath + delta * TAU * 0.48, TAU)
	var landing := sin(PI * landing_time / 0.19) * (1.0 - movement_blend * 0.45)
	if _hero_motion:
		var local_floor := (global_basis.transposed() * floor_normal).normalized() if grounded else Vector3.UP
		if place_feet and grounded and airborne_blend < 0.1:
			# Keep the pelvis continuous when the capsule snaps to a new tread.
			body.position.y -= clampf(displacement.y / global_basis.y.length(), -0.19, 0.19)
		_apply_skeletal_pose(delta, local_floor, turn_error, stride, stride_scale,
				grounded and place_feet, speed > 0.13)
	else:
		var local_floor := (global_basis.inverse() * floor_normal).normalized() if grounded else Vector3.UP
		_apply_pose(delta, stride, local_floor, landing, blend, stride_scale)
	if not weapon_pose.is_empty():
		var flinch := _damage_weight * 0.30 if _firearm_hit else 0.0
		WeaponPose.apply(arms, elbows, weapon_pose[0], weapon_pose[1] * (1.0 - flinch), weapon_pose[2],
				weapon_pose[3], weapon_pose[4], weapon_pose[5], weapon_pose[6], weapon_pose[7])
	if _firearm_hit and _damage_weight > 0.0:
		_apply_firearm_flinch()
	if _cloth:
		_cloth.advance(self, delta, speed)
	if sync_pose:
		_sync_hero_rig()


func _sample_damage_reaction(delta: float) -> void:
	if not is_damage_reacting():
		return
	_damage_elapsed = minf(_damage_elapsed + delta, DAMAGE_REACTION_TIME)
	var peak := 0.022 if _firearm_hit else 0.042
	_damage_weight = smoothstep(0.0, peak, _damage_elapsed) * (1.0 - smoothstep(0.055, DAMAGE_REACTION_TIME, _damage_elapsed))
	if _damage_elapsed >= DAMAGE_REACTION_TIME:
		punch_zone = &""


func _apply_firearm_flinch() -> void:
	var side := _damage_direction.x
	var fore := _damage_direction.z
	var snap := _damage_weight
	upper_body.rotation += Vector3(fore * 0.22, side * 0.18, -side * 0.20) * snap
	head.rotation.z += side * 0.13 * snap


func _sync_hero_rig() -> void:
	# The next driver update must rebuild its base after any other pose.
	_driver_steering = INF
	if _hero_rig:
		_hero_rig.sync_pose()
		if redesigned_hero:
			var left := lerpf(0.26, 1.0, _melee_weight)
			var right := left
			if not weapon_pose.is_empty():
				var weight: float = weapon_pose[1]
				match weapon_pose[0]:
					Slot.RIFLE:
						right = lerpf(right, 0.83, weight)
						left = lerpf(left, 0.66, weight)
					Slot.PISTOL:
						right = lerpf(right, 0.84, weight)
						left = lerpf(left, 0.48, weight * weapon_pose[2])
					Slot.KNIFE:
						right = lerpf(right, 0.96, weight)
			_hero_rig.set_grip(left, right)
		elif enable_melee_animation:
			_hero_rig.set_grip(lerpf(0.70 if carry_arm == 0 else 0.16, 1.0, _melee_weight),
					lerpf(0.70 if carry_arm == 1 else 0.19, 1.0, _melee_weight))


# Sample the prop after its final animation for this frame. Only the skin
# follows this correction, never the attachment that supplies the transform.
func pose_held_item(model: Node3D) -> void:
	if not redesigned_hero or not _hero_rig or weapon_pose.is_empty() or not model.visible:
		return
	var weight: float = weapon_pose[1]
	if weight <= 0.0:
		return
	var wrist := weapon_grip_transform()
	var frame := (wrist.basis * model.basis).orthonormalized()
	match weapon_pose[0]:
		Slot.PISTOL:
			_hero_rig.pose_palm(1, frame, Vector3(0.035, -0.006, -0.006), weight)
			_hero_rig.pose_palm(0, frame, Vector3(0.014, 0.024, -0.033), weight * weapon_pose[2])
		Slot.RIFLE:
			_hero_rig.pose_palm(1, frame, Vector3(0.043, -0.020, -0.006), weight)
			# Share the remaining gap between shoulder and wrist instead of
			# stretching the fingers when the elbow reaches full extension.
			var left := elbows[0].get_node("Hand") as Node3D
			var target := wrist.origin + frame * Vector3(-0.043, -0.009, -0.118)
			var reach := (target - left.global_position).limit_length(0.102)
			var follow: float = weight * (1.0 - weapon_pose[5])
			_hero_rig.reach_left(reach * 0.60 * follow)
			var palm := frame * Basis(Vector3.BACK, 0.58)
			_hero_rig.pose_palm(0, palm, palm.inverse() * reach * 0.40, follow)
		Slot.KNIFE:
			var palm := frame * Basis(Vector3.RIGHT, -1.35)
			_hero_rig.pose_palm(1, palm, Vector3(0.019, 0.004, 0.006), weight * (1.0 - _melee_weight))


func _foot_track(index: int, swing: float, movement: float) -> Vector2:
	# Straight CMU walks 16_15 and 35_01 land on a narrow track. Let the
	# swinging boot pass the support leg outside that track, then return inward.
	var side := -1.0 if index == 0 else 1.0
	var passing := sin(PI * swing)
	var half_width := lerpf(WALK_HALF_WIDTH, RUN_HALF_WIDTH, run_blend) + 0.014 * passing * passing
	if gait_profile:
		half_width *= gait_profile.width
	# Keep the fixed stance boot clear of its returning partner when actual
	# lateral speed exceeds the cadence cap (a fast, facing-locked sidestep).
	var clearance := clampf((previous_speed - 1.28) * 0.10, 0.0, 0.14)
	half_width += (0.122 + clearance) * absf(_balance.direction.x)
	var toe_out := lerpf(WALK_TOE_OUT, RUN_TOE_OUT, run_blend)
	var width := lerpf(STANDING_HALF_WIDTH, half_width, movement)
	var yaw := lerpf(STANDING_TOE_OUT, toe_out, movement) * (1.0 - airborne_blend)
	return Vector2(side * width, -side * yaw)


func _pose_standing_feet() -> void:
	for index in 2:
		var track := _foot_track(index, 0.0, 0.0)
		_pose_leg(index, Vector2(0.0, ANKLE_HEIGHT), Basis(Vector3.UP, track.y),
				track.x - body.position.x - legs[index].position.x)


func _standing_hip_height() -> float:
	return HERO_STANDING_HIP if redesigned_hero else HIP_HEIGHT


func _apply_skeletal_pose(delta: float, normal: Vector3, turn_error: float,
		stride: float, stride_scale: float, place_feet: bool, moving: bool) -> void:
	var impact_progress := 1.0 - landing_time / 0.19
	var impact_weight := _landing_strength * (1.0 - movement_blend * 0.45) if landing_time > 0.0 else 0.0
	if enable_melee_animation:
		_hero_motion.set_melee_sample(_melee_clip, _melee_time, _melee_weight > 0.0)
	_hero_motion.sample(delta, phase, movement_blend, run_blend, airborne_blend, falling_blend,
			impact_progress, impact_weight)
	var arm_blend := 1.0 - exp(-delta * 26.0)
	var grounded_motion := movement_blend * (1.0 - airborne_blend)
	var pitches := Vector2.ZERO
	var lifts := Vector2.ZERO
	var stance := lerpf(HeroAnimation.WALK_STANCE, HeroAnimation.RUN_STANCE, run_blend)
	var suspension := HeroAnimation.suspension(phase, stance) * run_blend * grounded_motion
	var offsets := _gait_offsets
	var ankle_bases := _ankle_axes
	var lateral_targets := Vector2.ZERO
	var yaws := Vector2.ZERO
	var swing := Vector2.ZERO
	var track_movement := grounded_motion if moving or not place_feet else 0.0
	_boxing.sample(_melee_clip, _melee_time, _melee_weight, _idle_time)
	var free_pose := (1.0 - _melee_weight) * (1.0 - _damage_weight)
	var reach := _balance.catch_step * (1.0 - airborne_blend)
	var recover := minf(reach.length() * 8.0, 1.0)
	var axis := _balance.direction
	var walk := grounded_motion * (1.0 - run_blend) * free_pose
	var span := minf(1.0, stride * stride_scale / HeroAnimation.WALK_STRIDE)
	# A short shuffle rolls less onto the toe. Filter the change in stride
	# so braking cannot abruptly flatten a boot that is still in flight.
	_walk_extension = lerpf(_walk_extension, smoothstep(0.28, 0.94, span), 1.0 - exp(-delta * 8.0))
	var extension := lerpf(1.0, _walk_extension, walk)
	var gait_strength := gait_profile.pelvis if gait_profile else 1.0
	for index in 2:
		var side := -1.0 if index == 0 else 1.0
		var foot := _hero_motion.left_foot if index == 0 else _hero_motion.right_foot
		var cycle := fposmod(phase + index * 0.5, 1.0)
		var bias := side * gait_profile.asymmetry if gait_profile else 0.0
		var gait := HeroAnimation.gait_foot(cycle, stride, stance, run_blend, run_foot_lift * 1.9) * grounded_motion
		foot.y += gait.y * (1.0 + bias) * lerpf(0.68, 1.0, extension) + suspension * HeroAnimation.FLIGHT_FOOT_LIFT
		foot.z += gait.z * -axis.z * lerpf(0.50, 1.0, extension)
		swing[index] = maxf(0.0, (cycle - stance) / (1.0 - stance))
		var track := _foot_track(index, swing[index], track_movement)
		offsets[index] = Vector3(track.x, 0.0, foot.x * stride_scale) - axis * gait.x * stride_scale
		if place_feet and not moving:
			offsets[index].z = 0.0
		if _boxing.weight > 0.0:
			# Stable targets while striking. The foot solver owns the transition
			# into stance and rotates a lifting heel about the planted toe.
			var set_weight := _boxing.weight * (1.0 - grounded_motion)
			offsets[index].x += side * _boxing.weight * lerpf(0.085, 0.039, grounded_motion)
			offsets[index].z += side * set_weight * 0.194
			track.y = lerpf(track.y, 0.07 if index == 0 else -0.52, set_weight)
			foot.z -= _boxing.heel[index] * (1.0 - grounded_motion)
		elif _melee_weight > 0.0:
			var planted := _melee_weight * (1.0 - grounded_motion)
			var lead := -side if _melee_clip in [5, 6] else side
			var extension_phase := smoothstep(0.21, 0.47, _melee_time) * (1.0 - smoothstep(0.6, 0.94, _melee_time))
			offsets[index].x += side * planted * 0.065
			offsets[index].z += lead * planted * (0.105 + 0.045 * extension_phase)
		if (reach.x < 0.0) == (index == 0):
			offsets[index] += reach
		yaws[index] = track.y - axis.x * 0.18 * track_movement
		if place_feet and moving and swing[index] > 0.0:
			var remaining := 1.0 - cycle + stance * lerpf(HeroAnimation.WALK_LEAD, 0.34, run_blend)
			_predicted_landing[index] = Vector3(track.x, 0.0, 0.0) + axis * remaining * stride * stride_scale * grounded_motion
		pitches[index] = foot.z
		lifts[index] = foot.y * stride_scale
		var arm := _hero_motion.left_arm if index == 0 else _hero_motion.right_arm
		var arm_response := arm_blend
		if gait_profile:
			arm.x *= lerpf(1.0, gait_profile.arm_swing, grounded_motion) * (1.0 + bias)
			arm.y *= 1.0 + bias * grounded_motion
		# Short steps need less arm travel. Keep a carried bag near the hip
		# without damping the other arm or the gestures applied below.
		var restraint := walk * (0.68 if index == carry_arm else 0.52 * (1.0 - _walk_extension))
		arm.x = lerpf(arm.x, -0.055, restraint)
		arm.y = lerpf(arm.y, 0.17, restraint)
		arm.x *= lerpf(1.0, -axis.z, grounded_motion)
		arm.z += absf(axis.x) * 0.085 * grounded_motion
		arm.x += (reach.z * 1.1 - side * _balance.turn * 0.12) * free_pose
		arm.z += (recover * 0.24 + absf(_balance.inertia.x) * 0.12) * free_pose
		if enable_melee_animation:
			var strike_arm := _hero_motion.melee_left_arm if index == 0 else _hero_motion.melee_right_arm
			arm = arm.lerp(strike_arm, _melee_weight)
			arm_response = lerpf(arm_blend, 1.0, _melee_weight)
			arms[index].rotation.y = _hero_motion.melee_yaw[index] * _melee_weight
		var damage := _damage_weight
		if punch_zone == &"abdomen":
			arm = arm.lerp(Vector3(0.24, 1.16, 0.14), damage)
		if damage > 0.0:
			arm.x += damage * (-_damage_direction.z * 0.30 + _damage_direction.x * side * 0.24)
			arm.y += damage * 0.29
			arm.z += damage * (0.18 + _damage_direction.x * side * 0.12)
		var angles := arms[index].rotation
		angles.x = lerpf(angles.x, arm.x, arm_response)
		angles.z = lerpf(angles.z, arm.z * side, arm_response)
		arms[index].rotation = angles
		_bend_elbow(index, lerpf(elbows[index].rotation.x, arm.y, arm_response))

	if place_feet:
		_foot_placement.sample(self, delta, normal, offsets, yaws, swing, moving, _predicted_landing)
		for index in 2:
			var ankle := _foot_placement.ankle_pose(index, self, lifts[index], pitches[index],
					use_hero_rig, landing_time > 0.0)
			feet[index] = Vector2(ankle.origin.z, ankle.origin.y)
			lateral_targets[index] = ankle.origin.x
			ankle_bases[index] = ankle.basis
	else:
		_foot_placement.reset()
		for index in 2:
			var ankle := _ankle_on_grade(offsets[index], lifts[index], yaws[index], pitches[index], normal)
			feet[index] = Vector2(ankle.origin.z, ankle.origin.y)
			lateral_targets[index] = ankle.origin.x
			ankle_bases[index] = ankle.basis
	# Transfer weight over the planted foot. Subtract the same offset from
	# the ankle targets so the leg solver keeps both soles in world space.
	body.position.z = _boxing.shift.z
	var impact := _damage_weight * _punch_force if punch_zone != &"" else 0.0
	body.position.z += impact * (0.095 if punch_zone == &"abdomen" else 0.057) * _damage_direction.z
	for index in 2:
		feet[index].x -= body.position.z
	var hip := HIP_HEIGHT + sin(breath) * 0.003 - _hero_motion.hip_drop - _braking * 0.047
	if redesigned_hero:
		var upright := (1.0 - run_blend) * (1.0 - airborne_blend) * (1.0 - impact_weight)
		upright *= 1.0 - _melee_weight
		hip += upright * (HERO_STANDING_HIP - HIP_HEIGHT + _hero_motion.hip_drop * 0.65)
	# Anticipate double support: without a timed descent the ankle hits
	# the reach clamp during late swing, pulling the whole body down at once.
	var step_distance := absf(fposmod(phase - 0.025 + 0.25, 0.5) - 0.25)
	var absorb := 1.0 - smoothstep(0.0, 0.205, step_distance)
	var walking_height := 0.944 - 0.034 * absorb * span * span
	# Replace just the walking height; preserve balance, braking and breath.
	var clip_height := (HERO_STANDING_HIP - _hero_motion.hip_drop * 0.35
			if redesigned_hero else HIP_HEIGHT - _hero_motion.hip_drop)
	hip += (walking_height - clip_height) * walk
	hip += suspension * HeroAnimation.FLIGHT_PELVIS_RISE
	# Cross the midline during double support, not before heel strike.
	var peak := lerpf(0.285, 0.17, run_blend)
	var transfer := cos((phase - peak) * TAU) * lerpf(0.033, 0.015, run_blend) * grounded_motion
	transfer *= gait_strength
	hip -= _damage_weight * 0.078 + 0.035 * recover + absf(_balance.turn) * 0.016
	var pelvis := HeroAnimation.pelvic_rotation(_hero_motion.torso, phase, run_blend,
			grounded_motion * free_pose * gait_strength)
	pelvis.y *= lerpf(0.52, 1.0, extension)
	pelvis.y += _balance.turn * 0.095 * free_pose
	pelvis.y += _boxing.yaw
	body.rotation = pelvis
	hip -= _melee_weight * (0.045 + absf(_hero_motion.melee_torso.x) * 0.13)
	hip += _boxing.shift.y
	if punch_zone == &"abdomen":
		hip -= 0.085 * impact
	var weight_shift := _hero_motion.melee_torso.z * _melee_weight * 0.20 + _damage_direction.x * _damage_weight * 0.067
	weight_shift += 0.038 * _foot_placement.pressure + _boxing.shift.x
	weight_shift += (_balance.inertia.x * 0.032 + reach.x * 0.17) * free_pose
	_place_hips(delta, hip, -transfer - _hero_motion.torso.z * 0.5 * (1.0 - movement_blend) + weight_shift, lateral_targets)
	var torso_pose := _hero_motion.torso
	torso_pose.x += deg_to_rad(10.0 - run_lean_degrees) * run_blend * movement_blend
	torso_pose.x -= maxf(0.0, lean - movement_blend * 0.18 - run_blend * 0.82) * 0.07
	torso_pose.x += _braking * 0.105
	if gait_profile:
		torso_pose.x -= gait_profile.lean * (1.0 - airborne_blend)
	torso_pose.z -= _balance.inertia.x * 0.10
	torso_pose.x += _balance.inertia.z * -0.054 + reach.z * 0.65
	# The AnimationTree's thorax samples are expressed in actor space.
	# Subtract the parent twist so the hips and shoulders rotate in opposition.
	torso_pose.y += _balance.turn * 0.145 - pelvis.y
	# Roll the shoulders slightly toward the loaded side as the opposite
	# leg swings through. Stabilize the gaze independently below.
	torso_pose.z += walk * (0.026 * cos(TAU * (phase - 0.24)) - 0.65 * _hero_motion.torso.z)
	torso_pose.z -= pelvis.z * 0.75
	torso_pose.z -= clampf(turn_error, -0.75, 0.75) * 0.10 * movement_blend
	torso_pose = torso_pose.lerp(_hero_motion.melee_torso, _melee_weight) + _melee_reaction
	torso_pose.y -= _boxing.yaw
	# Delayed torso follow-through, with the head responding first on a high contact.
	var snap := Vector3.ZERO
	match punch_zone:
		&"face":
			snap = Vector3(0.39 * _damage_direction.z, -0.46 * _punch_side, -0.23 * _punch_side) * impact
			torso_pose += Vector3(0.16 * _damage_direction.z, -0.10 * _punch_side, -0.08 * _punch_side) * impact * smoothstep(0, 0.11, _damage_elapsed)
		&"abdomen":
			torso_pose += Vector3(-0.54, -0.16 * _punch_side, 0.13 * _punch_side) * impact
			snap.x = -0.23 * impact
		&"chest":
			torso_pose += Vector3(0.33 * _damage_direction.z, -0.38 * _punch_side, -0.15 * _punch_side) * impact
			snap.x = -0.18 * impact
		_:
			torso_pose += Vector3(_damage_direction.z * 0.35, _damage_direction.x * 0.13, -_damage_direction.x * 0.31) * _damage_weight
	upper_body.rotation = torso_pose
	var look := turn_error * 0.18 * movement_blend + _balance.turn * 0.18
	var head_angles := head.rotation
	head_angles.x = lerpf(head_angles.x, -torso_pose.x * 0.32 + _damage_weight * 0.15, arm_blend)
	head_angles.y = lerpf(head_angles.y, look - (torso_pose.y + pelvis.y) * 0.48, arm_blend)
	head_angles.z = _damage_direction.x * _damage_weight * 0.12 - (torso_pose.z + pelvis.z) * 0.45
	head_angles.x += (snap.x - _boxing.chin * (1.0 - _damage_weight)) * arm_blend
	head_angles.y += snap.y * arm_blend
	head_angles.z += snap.z
	head.rotation = head_angles
	if _boxing.weight > 0.0:
		_boxing.guard(self, _damage_weight)
	var knee_response := 1.0 - exp(-delta * 16.0)
	for index in 2:
		var lateral := lateral_targets[index] - body.position.x - legs[index].position.x
		var heading := -ankle_bases[index].z
		var knee_heading := clampf(atan2(-heading.x, -heading.z) * 0.52, -0.24, 0.24)
		_knee_poles[index] = lerpf(_knee_poles[index], knee_heading, knee_response)
		_pose_leg(index, feet[index], ankle_bases[index], lateral, _knee_poles[index])
	if place_feet:
		_contact_audio(moving)


func _contact_audio(moving: bool) -> void:
	# Publish only *after* edge correction and the two-bone solve. The audio
	# manager selects the wet/dry material at this exact heel or toe location.
	if landing_time <= 0.0:
		_landing_sound = false
	for i in 2:
		var contact := _foot_placement.support[i]
		if not contact.is_finite():
			continue
		var hit := _foot_placement.contacts[i]
		if not _landing_sound and _pending_scuff <= 0.0 and hit.is_empty():
			continue
		if not GameAudio.instance.audible(contact, 23.0):
			continue
		var heel := ankles[i].to_global(FootPlacement.HEEL)
		var toe := ankles[i].to_global(FootPlacement.TOE)
		if minf(heel.distance_squared_to(contact), toe.distance_squared_to(contact)) > 0.020 * 0.020:
			continue
		if _landing_sound:
			var landing := GameAudio.instance.probe_ground(self, contact)
			if not landing.is_empty():
				GameAudio.instance.play_surface(&"step", self, contact, landing.collider,
						2.0 + _landing_strength * 6.0 + shoe_gain_db + linear_to_db(body_mass_scale), shoe_pitch)
				_landing_sound = false
				return
		if _pending_scuff > 0.0:
			GameAudio.instance.play_event(&"scuff", self, contact, _audio_step_gain - 2.0, &"Footsteps")
			_pending_scuff = 0.0
		if moving and not hit.is_empty() and airborne_blend < 0.28:
			var load := _braking * 1.2 + run_blend * 1.6
			GameAudio.instance.play_surface(&"step", self, contact, hit.collider, _audio_step_gain + load, shoe_pitch)
			if run_blend > 0.25:
				GameAudio.instance.play_event(&"cloth", self, global_position + Vector3.UP, -13.0 + run_blend * 5.0)


func locomotion_snapshot() -> Dictionary:
	# Allocates only when requested by the real-time laboratory.
	var state := StringName(Pose.keys()[pose])
	if pose == Pose.IDLE and absf(_balance.turn) > 0.08:
		state = &"PIVOT"
	elif _balance.catch_step.length_squared() > 0.0009:
		state = &"RECOVER"
	elif _braking > 0.2:
		state = &"BRAKE"
	var center := body.global_position.lerp(head.global_position, 0.19)
	return {"state": state, "phase": phase, "center": center, "velocity": _balance.velocity,
			"targets": _foot_placement.targets.duplicate(), "contacts": _foot_placement.support.duplicate()}


func _apply_pose(delta: float, stride: float, normal: Vector3, landing: float, blend: float, stride_scale: float) -> void:
	var stance := lerpf(HeroAnimation.WALK_STANCE, HeroAnimation.RUN_STANCE, run_blend)
	var idle := (1.0 - movement_blend) * (1.0 - airborne_blend)
	var shift := sin(_idle_time * TAU / 6.0) * idle
	var suspension := HeroAnimation.suspension(phase, stance) * run_blend * movement_blend
	var ankle_bases := _ankle_axes
	var lateral_targets := Vector2.ZERO
	for index in 2:
		var cycle := fposmod(phase + index * 0.5, 1.0)
		var gait := HeroAnimation.gait_foot(cycle, stride, stance, run_blend, run_foot_lift * 1.9) * movement_blend
		var side := -1.0 if index == 0 else 1.0
		var air_z := lerpf(-0.16 if index == 0 else 0.13, -0.06 if index == 0 else 0.11, falling_blend)
		var air_y := lerpf(0.19 if index == 0 else 0.08, 0.09 if index == 0 else 0.06, falling_blend)
		var foot := Vector2(gait.x * stride_scale + side * 0.027 * idle,
				(gait.y + suspension * HeroAnimation.FLIGHT_FOOT_LIFT) * stride_scale)
		foot = foot.lerp(Vector2(air_z, air_y), airborne_blend)
		var swing_progress := maxf(0.0, (cycle - stance) / (1.0 - stance))
		var track := _foot_track(index, swing_progress, movement_blend * (1.0 - airborne_blend))
		var ankle := _ankle_on_grade(Vector3(track.x, 0.0, foot.x), foot.y, track.y,
				gait.z * (1.0 - airborne_blend), normal)
		feet[index] = Vector2(ankle.origin.z, ankle.origin.y)
		lateral_targets[index] = ankle.origin.x
		ankle_bases[index] = ankle.basis

		var swing := cos(cycle * TAU)
		var arm_angle := -swing * lerpf(0.29, 0.51, run_blend) * movement_blend
		arm_angle = lerpf(arm_angle, lerpf(0.36, 0.65, falling_blend) * (1 if index == 0 else 0.83), airborne_blend)
		arms[index].rotation.x = lerpf(arms[index].rotation.x, arm_angle + landing * 0.20 + side * shift * .028, blend)
		arms[index].rotation.z = side * (0.065 + .017 * idle + airborne_blend * (0.18 + falling_blend * 0.26))
		_bend_elbow(index, lerpf(elbows[index].rotation.x, 0.12 + run_blend * 0.76 + airborne_blend * 0.22, blend))

	var wave := sin(phase * TAU)
	var hip := HIP_HEIGHT + sin(breath) * 0.003 - movement_blend * (0.020 + absf(wave) * 0.012)
	hip += suspension * HeroAnimation.FLIGHT_PELVIS_RISE * (1.0 - airborne_blend)
	hip -= landing * 0.085 + airborne_blend * 0.065
	_place_hips(delta, hip, shift * 0.012, lateral_targets)
	# Lean the coat and head independently so the hip joints and feet stay level.
	upper_body.rotation.x = -deg_to_rad(run_lean_degrees) * lean + 0.08 * falling_blend - 0.10 * landing
	upper_body.rotation.y = wave * movement_blend * lerpf(0.034, 0.075, run_blend)
	upper_body.rotation.z = wave * movement_blend * 0.027 + sin(breath) * 0.009 - shift * .026
	head.rotation.x = lerpf(head.rotation.x, idle * (sin(_idle_time * .81) * .037 - .012), blend)
	head.rotation.y = (sin(breath) * .016 + sin(_idle_time * .58) * .065) * idle
	head.rotation.z = 0.0
	for index in 2:
		var lateral := lateral_targets[index] - body.position.x - legs[index].position.x
		_pose_leg(index, feet[index], ankle_bases[index], lateral)


func _ankle_on_grade(offset: Vector3, lift: float, yaw: float, pitch: float, normal: Vector3) -> Transform3D:
	var forward := Vector3.FORWARD.rotated(Vector3.UP, yaw)
	var right := forward.cross(normal).normalized()
	var sole_basis := Basis(right, normal, right.cross(normal))
	var grade := -(normal.x * offset.x + normal.z * offset.z) / maxf(normal.y, 0.55)
	offset.y = clampf(grade, -0.23, 0.23)
	var tilt := Basis(Vector3.RIGHT, pitch)
	var pivot := FootPlacement.HEEL if pitch >= 0.0 else FootPlacement.TOE
	var ankle := Vector3.UP * (ANKLE_HEIGHT + lift) + pivot - tilt * pivot
	return Transform3D(sole_basis * tilt, offset + sole_basis * ankle)


func _place_hips(delta: float, hip: float, lateral_shift: float,
		lateral_targets: Vector2) -> void:
	var reserve := lerpf(0.003 if redesigned_hero else 0.008, 0.014, run_blend)
	var reach := THIGH + SHIN - reserve
	body.position.x = lateral_shift
	for index in legs.size():
		var side := -HIP_HALF_WIDTH if index == 0 else HIP_HALF_WIDTH
		legs[index].position.x = side if _hero_rig else side - lateral_shift
		var socket := body.basis * legs[index].position
		var lateral := lateral_targets[index] - body.position.x - socket.x
		var foot := feet[index] - Vector2(socket.z, socket.y)
		var limit := foot.y + sqrt(maxf(0.0, reach * reach - foot.x * foot.x - lateral * lateral))
		# Soft minimum near full extension: avoid the singular straight-knee snap.
		var margin := 0.014 * movement_blend
		var overlap := maxf(margin - absf(hip - limit), 0.0)
		hip = minf(hip, limit) - overlap * overlap / maxf(0.0001, margin * 4.0)
	# Follow the planned rise before the next heel pass rather than
	# holding the previous compression through mid-stance.
	var follow := 23.0 + movement_blend * (1.0 - run_blend) * 35.0
	var planned := minf(lerpf(body.position.y, hip, 1.0 - exp(-delta * follow)), hip)
	# A foot left behind in a sharp turn can stretch the leg to its limit.
	# Recover progressively on release; never delay a required descent.
	if _foot_placement.unwinding_turn and run_blend < 0.1 and airborne_blend < 0.01:
		planned = minf(planned, body.position.y + 0.95 * delta)
	body.position.y = planned


func _bend_elbow(index: int, angle: float) -> void:
	elbows[index].rotation.x = angle
	if not _hero_rig:
		_sleeve_rigs[index].set_bone_pose_rotation(1, Quaternion(Vector3.RIGHT, angle))


func _advance_blink(delta: float) -> void:
	_blink_time = fposmod(_blink_time + delta, _blink_period)
	_set_blink(_blink_time)


func _set_blink(time: float) -> void:
	var elapsed := time - (_blink_period - .17)
	var closure := smoothstep(0.0, .065, elapsed) * (1.0 - smoothstep(.075, .17, elapsed))
	var frame := roundi(closure * 4.0)
	if _portrait_tier >= 2 or _blink_frame == frame:
		return
	_blink_frame = frame
	_portrait.set_blend_shape_value(0, float(frame) / 4.0)


func _pose_leg(index: int, foot: Vector2, foot_basis: Basis, lateral := 0.0, pole := 0.0) -> void:
	# Solve in the knee's bending plane; the foot target is in actor space,
	# independent of the pelvis twist and drop. 0.255 m caps flexion at 145°.
	var socket := body.basis * legs[index].position
	var target := Vector3(lateral + legs[index].position.x, foot.y - body.position.y, foot.x) - socket
	target = target.rotated(Vector3.UP, -pole)
	var height := -target.y
	var vertical := -Vector2(target.x, height).length()
	var length := clampf(Vector2(target.z, vertical).length(), 0.255, THIGH + SHIN - 0.002)
	var hip_angle := acos(clampf((THIGH * THIGH + length * length - SHIN * SHIN) / (2 * THIGH * length), -1, 1))
	var knee_angle := acos(clampf((length * length - THIGH * THIGH - SHIN * SHIN) / (2 * THIGH * SHIN), -1, 1))
	var thigh_pitch := atan2(-target.z, -vertical) + hip_angle
	var roll := atan2(target.x, height)
	var thigh := Quaternion(Vector3.UP, pole) * Quaternion(Vector3.BACK, roll) * Quaternion(Vector3.RIGHT, thigh_pitch)
	legs[index].quaternion = body.quaternion.inverse() * thigh
	knees[index].rotation.x = -knee_angle
	var shin_rotation := thigh * knees[index].quaternion
	ankles[index].quaternion = shin_rotation.inverse() * foot_basis.get_rotation_quaternion()


func _reset_idle_offsets() -> void:
	body.rotation = Vector3.ZERO
	body.position.x = 0.0
	body.position.z = 0.0
	upper_body.scale = Vector3.ONE
	legs[0].position.x = -HIP_HALF_WIDTH
	legs[1].position.x = HIP_HALF_WIDTH
	_set_blink(0.0)


func pose_sleep() -> void:
	leave_seat()
	upper_body.rotation.x = 0.02
	head.rotation = Vector3(0.08, -0.07, 0.02)
	for index in 2:
		var side := -1.0 if index == 0 else 1.0
		legs[index].rotation = Vector3(0.04, 0.0, side * 0.035)
		knees[index].rotation = Vector3(-0.08, 0.0, 0.0)
		ankles[index].rotation = Vector3(0.13, 0.0, 0.0)
		arms[index].rotation = Vector3(-0.02, 0.0, side * 0.23)
		_bend_elbow(index, 0.10 if index == 0 else 0.14)
	_set_blink(_blink_period - 0.095)
	_sync_hero_rig()


func pose_seated(steering: float = 0.0, delta := 0.0) -> void:
	var cacheable := cache_driver_pose and not is_damage_reacting() and _hero_rig != null
	if cacheable and is_finite(_driver_steering):
		# The rig is local to the moving body. Only these two pivots change with steering.
		if steering != _driver_steering:
			upper_body.rotation.y = steering * 0.08
			arms[0].rotation.z = 0.05 + steering * 0.68
			_hero_rig.sync_driver_steering()
			_driver_steering = steering
		return
	_apply_seated(steering)
	if delta > 0.0:
		_sample_damage_reaction(delta)
		if _firearm_hit and _damage_weight > 0.0:
			_apply_firearm_flinch()
	_sync_hero_rig()
	if cacheable:
		_driver_steering = steering


func pose_carriage_passenger(sway: float, delta: float) -> void:
	_apply_seated(0.0)
	upper_body.rotation.z = sway
	for index in 2:
		arms[index].rotation = Vector3(0.38, 0.0, 0.12 if index == 0 else -0.12)
		_bend_elbow(index, 0.37)
	_sample_damage_reaction(delta)
	if _firearm_hit and _damage_weight > 0.0:
		_apply_firearm_flinch()
	_sync_hero_rig()


func pose_car_transfer(progress: float, side: float) -> void:
	var seated := smoothstep(0.20, 1.0, progress)
	var step := sin(progress * PI)
	_reset_idle_offsets()
	body.position.y = lerpf(_standing_hip_height(), 0.025, seated)
	upper_body.rotation = Vector3(0.07 * seated + step * 0.20, -side * step * 0.18, side * step * 0.13)
	head.rotation = Vector3(step * 0.19, 0, 0)
	_pose_standing_feet()
	for index in 2:
		var leading := (index == 0) == (side > 0.0)
		var lift := sin(smoothstep(0.0 if leading else 0.26, 0.79 if leading else 1.0, progress) * PI)
		legs[index].rotation = legs[index].rotation.lerp(Vector3(1.67, 0, 0), seated)
		legs[index].rotation.x += lift * 0.62
		legs[index].rotation.z -= side * lift * 0.19
		knees[index].rotation.x = lerpf(knees[index].rotation.x, -0.73, seated) - lift * 0.55
		ankles[index].rotation.x = lerpf(ankles[index].rotation.x, -0.94, seated)
		arms[index].rotation = Vector3(lerpf(0.0, 0.91 if index == 0 else 0.66, seated) + step * 0.48,
				0.0, lerpf(0.0, 0.05 if index == 0 else -0.12, seated) + side * step * 0.13)
		_bend_elbow(index, lerpf(0.0, 0.53 if index == 0 else 0.70, seated) + step * 0.30)
	_sync_hero_rig()


func pose_unconscious_at_wheel() -> void:
	_apply_seated(0.0)
	upper_body.rotation = Vector3(-0.49, -0.08, 0.21)
	head.rotation = Vector3(0.22, 0.0, 0.23)
	_bend_elbow(0, 0.23)
	_bend_elbow(1, 0.38)
	_sync_hero_rig()


func _apply_seated(steering: float) -> void:
	if _cloth:
		_cloth.reset()
	_reset_idle_offsets()
	rotation = Vector3.ZERO
	body.position.y = 0.025
	upper_body.rotation = Vector3(0.07, steering * 0.08, 0)
	head.rotation = Vector3.ZERO
	for index in 2:
		legs[index].rotation.x = 1.67
		knees[index].rotation.x = -0.73
		ankles[index].rotation.x = -0.94
		arms[index].rotation.x = 0.91 if index == 0 else 0.66
		arms[index].rotation.z = 0.05 + steering * 0.68 if index == 0 else -0.12
		_bend_elbow(index, 0.53 if index == 0 else 0.70)


func leave_seat() -> void:
	reset_locomotion()
	body.rotation = Vector3.ZERO
	body.position = Vector3.UP * _standing_hip_height()
	upper_body.rotation = Vector3.ZERO
	head.rotation = Vector3.ZERO
	for index in 2:
		legs[index].position.x = -HIP_HALF_WIDTH if index == 0 else HIP_HALF_WIDTH
		arms[index].rotation = Vector3.ZERO
		_bend_elbow(index, 0.0)
	_pose_standing_feet()
	_sync_hero_rig()


func pose_mounted() -> void:
	_apply_seated(0.0)
	for index in 2:
		legs[index].rotation.x = 0.86
		legs[index].position.x = -0.20 if index == 0 else 0.20
		legs[index].rotation.z = -0.52 if index == 0 else 0.52
		knees[index].rotation.x = -1.10
		ankles[index].rotation.x = 0.24
		arms[index].rotation.x = 0.68
		_bend_elbow(index, 0.60)
	_sync_hero_rig()



func pose_cycling(angle: float) -> void:
	_apply_seated(0.0)
	upper_body.rotation.x = -0.21
	for index in 2:
		var phase_angle := angle + index * PI
		legs[index].rotation.x = 0.66 + cos(phase_angle) * 0.29
		knees[index].rotation.x = -0.58 + sin(phase_angle) * 0.41
		ankles[index].rotation.x = -legs[index].rotation.x - knees[index].rotation.x
		arms[index].rotation.x = 0.72
		_bend_elbow(index, 0.27)
	_sync_hero_rig()


func pose_opening(rise: float, look: float) -> void:
	_reset_idle_offsets()
	body.position.y = lerpf(0.17, _standing_hip_height(), rise)
	upper_body.rotation = Vector3(lerpf(-0.22, 0.0, rise), look * 0.16, 0.0)
	head.rotation = Vector3(lerpf(0.17, 0.0, rise), look, 0)
	for index in 2:
		var side := -1.0 if index == 0 else 1.0
		arms[index].rotation = Vector3(0.64 * (1.0 - rise), 0.0, side * 0.10)
		_bend_elbow(index, 0.63 * (1.0 - rise))
		_pose_leg(index, Vector2((-0.63 + index * 0.13) * (1.0 - rise), ANKLE_HEIGHT),
				Basis(Vector3.UP, -side * STANDING_TOE_OUT * rise),
				side * (STANDING_HALF_WIDTH - HIP_HALF_WIDTH) * rise)
	_sync_hero_rig()


func pose_conversation(time: float, duration: float, speaking: bool, look_yaw := 0.0, delta := 0.0) -> void:
	# Mission conversations pause physics. Crowd conversations have already
	# advanced the blink and IK clocks in animate(); sync the final pose once.
	if delta <= 0.0:
		_set_blink(fposmod(time + _blink_time, _blink_period))
		delta = get_process_delta_time()
	_presence_clock += delta
	var blend := smoothstep(0.0, 0.34, minf(time, duration - time))
	var beat := time * (4.25 + 0.91 * _presence_offset)
	var impulse := smoothstep(0.15, 0.92, sin(beat + _presence_offset))
	var gesture := (0.34 + impulse * 0.42) * blend if speaking else 0.0
	var nod := sin(beat * (1.0 if speaking else 0.66)) * blend * (0.071 if speaking else 0.042)
	var index := 0 if _presence_offset > 0.72 else 1
	var side := -1.0 if index == 0 else 1.0
	upper_body.rotation.y = side * (sin(beat * 0.55) * gesture * 0.11)
	upper_body.rotation.x = -0.029 * blend - 0.026 * gesture
	arms[index].rotation.x = 0.39 * gesture
	arms[index].rotation.z = side * (0.072 + gesture * 0.14)
	_bend_elbow(index, 0.11 + gesture * 1.18)
	var speech := blend * smoothstep(0.08, 0.94, absf(sin(beat * 2.8) + 0.27 * sin(beat * 1.17))) if speaking else 0.0
	_focus(delta, look_yaw, nod, speech)
	_sync_hero_rig()


func pose_inspect(time: float, duration: float) -> void:
	var lean_in := smoothstep(0.0, 0.55, time) * (1.0 - smoothstep(duration - 0.55, duration, time))
	upper_body.rotation.x = -0.19 * lean_in
	head.rotation.x = (0.12 + sin(time * 5.0) * 0.12) * lean_in
	arms[1].rotation.x = -0.56 * lean_in
	_bend_elbow(1, 0.31 * lean_in)
	_sync_hero_rig()


func finish_inspection() -> void:
	upper_body.rotation.x = 0.0
	_sync_hero_rig()
