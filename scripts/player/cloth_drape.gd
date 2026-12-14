extends RefCounted

## Two secondary joints, parented to the existing leg joints. With zero
## correction they are identity children, so the normal skinned stride, seats
## and distant crowd LOD paths work without running a second simulation.
const MAX_PITCH := .145
const MAX_ROLL := .095
const MAX_TWIST := .13

var _skeleton: Skeleton3D
var _left := -1
var _right := -1
var _skirt := false
var _allowance := .157
var _heavy := false
var _travel := 0.0
var _previous_forward := Vector3.ZERO
var _velocity := Vector3.ZERO
var _extra: Node3D
var _rest := Basis.IDENTITY
var correction := Vector3.ZERO


func _init(heavy: bool, skirt: bool, accessory: Node3D = null, split_coat := false) -> void:
	_heavy = heavy
	_skirt = skirt
	_extra = accessory
	if _skirt:
		_allowance = .262
	elif split_coat:
		_allowance = .27 if _extra else .233
	if _extra:
		_rest = _extra.basis


func bind(rig: Skeleton3D, left: int, right: int) -> void:
	_skeleton = rig
	_left = left
	_right = right


func reset() -> void:
	_previous_forward = Vector3.ZERO
	_travel = 0.
	if correction.is_zero_approx() and _velocity.is_zero_approx():
		return
	_velocity = Vector3.ZERO
	correction = Vector3.ZERO
	_publish(0.)


func advance(visual: Node3D, delta: float, speed: float) -> void:
	if _extra and visual.carry_arm >= 0:
		_extra.visible = visual._melee_weight <= 0.001
	# Dress allowance is a floor for relaxed abduction, not an additive
	# rotation. This keeps the hand outside the cloth without feedback, and
	# respects the existing hand targets for gestures, mounts and equipment.
	if visual._melee_weight <= .001 and visual.weapon_pose.is_empty() and not visual.is_damage_reacting():
		for index in 2:
			var arm: Node3D = visual.arms[index]
			var side := -1.0 if index == 0 else 1.0
			arm.rotation.z = side * maxf(arm.rotation.z * side, _allowance)
	if visual.character_lod >= 2 or delta <= .0 or delta > .22:
		reset()
		return
	var forward := (-visual.global_basis.z).slide(Vector3.UP).normalized()
	var yaw := 0.
	if not _previous_forward.is_zero_approx():
		yaw = _previous_forward.signed_angle_to(forward, Vector3.UP) / delta
	var acceleration := clampf((speed - _travel) / delta, -10., 10.)
	_travel = speed
	_previous_forward = forward
	if correction.is_zero_approx() and _velocity.is_zero_approx() and speed < .02 and absf(yaw) < .01:
		return
	var sway: float = sin(visual.phase * TAU) * visual.movement_blend
	var mass := .68 if _heavy else 1.0
	var travel := clampf(speed, .0, 4.05)
	var target := Vector3(
		clampf(-.012 * acceleration - travel * .018, -MAX_PITCH, MAX_PITCH),
		clampf(-yaw * .025, -MAX_TWIST, MAX_TWIST),
		clampf(-yaw * travel * .011 + sway * (.041 if _skirt else .021), -MAX_ROLL, MAX_ROLL)) * mass
	if visual.character_lod == 1:
		target *= .60
	# Exact critically damped solution with a constant target over the sample.
	# No substeps or allocations at the crowd's reduced update frequencies.
	var omega := 11.5 if _heavy else 16.
	var decay := exp(-omega * delta)
	var displacement := correction - target
	var slope := _velocity + displacement * omega
	correction = target + (displacement + slope * delta) * decay
	_velocity = (_velocity - slope * (omega * delta)) * decay
	correction = correction.clamp(Vector3(-MAX_PITCH, -MAX_TWIST, -MAX_ROLL),
			Vector3(MAX_PITCH, MAX_TWIST, MAX_ROLL))
	_publish(sway)


func _publish(sway: float) -> void:
	if _skeleton:
		# Release alternate panels on the passing foot without lifting the waist.
		var bias := (.054 if _skirt else .027) * sway
		_skeleton.set_bone_pose_rotation(_left, Quaternion.from_euler(correction + Vector3.RIGHT * bias))
		_skeleton.set_bone_pose_rotation(_right, Quaternion.from_euler(correction - Vector3.RIGHT * bias))
	if _extra:
		_extra.basis = Basis.from_euler(correction * .56) * _rest
