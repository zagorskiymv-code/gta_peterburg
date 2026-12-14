extends RefCounted

## Local pose shared by the two humanoid rigs. Forward is -Z, left is -X.
## The shoulders have authored tracks. The pelvis leads their rotation, and
## the other hand follows the moving head instead of rotating with the ribs.
const JAB := 0
const CROSS := 1
const HOOK := 2
const COVER := 7

var weight := 0.0
var shift := Vector3.ZERO
var yaw := 0.0
var heel := Vector2.ZERO
var chin := 0.0
var body_cover := 0.0
var _hand := -1
var _extension := 0.0
var _cover := 0.0
var _sway := 0.0


func sample(clip: int, phase: float, blend: float, clock: float) -> void:
	weight = blend if clip == COVER or clip <= HOOK else 0.0
	if weight <= 0.0:
		shift = Vector3.ZERO
		yaw = 0.0
		heel = Vector2.ZERO
		chin = 0.0
		return
	_hand = -1 if clip == COVER else (1 if clip == CROSS else 0)
	var punching := clip != COVER
	var coil := sin(PI * clampf(phase / 0.34, 0.0, 1.0)) if punching else 0.0
	var turn := smoothstep(0.14, 0.44, phase) * (1.0 - smoothstep(0.54, 0.90, phase)) if punching else 0.0
	var drive := smoothstep(0.21, 0.49, phase) * (1.0 - smoothstep(0.53, 0.88, phase)) if punching else 0.0
	_extension = smoothstep(0.10, 0.38, phase) * (1.0 - smoothstep(0.57, 0.85, phase))
	_cover = smoothstep(0.0, 0.32, phase) if not punching else 0.0
	_sway = sin(clock * TAU * 10.0 / 12.0) * (1.0 - turn)
	var rock := sin(clock * TAU * 16.0 / 12.0 + 0.7) * (1.0 - drive)
	shift = Vector3(0.012 * _sway, -0.006 + 0.006 * rock, 0.008 * _sway)
	yaw = -0.21 + 0.018 * _sway
	heel = Vector2(0.0, 0.045 + 0.023 * rock)
	chin = 0.12 + 0.05 * _cover
	match clip:
		JAB:
			yaw += 0.05 * coil - 0.10 * turn
			shift += Vector3(-0.022 * drive, -0.009 * coil, 0.011 * coil - 0.116 * drive)
			heel.y += 0.135 * turn
		CROSS:
			yaw += -0.09 * coil + 0.48 * turn
			shift += Vector3(0.028 * coil - 0.038 * drive, -0.034 * coil - 0.042 * drive, 0.024 * coil - 0.101 * drive)
			heel.y += 0.25 * turn
		HOOK:
			yaw += 0.31 * coil - 0.18 * turn
			shift += Vector3(0.034 * (drive - coil), -0.041 * coil, -0.081 * drive)
			heel.x += 0.17 * turn
			heel.y += 0.09 * coil
	shift *= weight
	yaw *= weight
	heel *= weight
	chin *= weight


func guard(visual: Node3D, flinch: float) -> void:
	if weight <= 0.0:
		return
	var center: Vector3 = visual.to_local(visual.head_hit_center())
	for i in 2:
		var mix := weight * (1.0 - flinch)
		if i == _hand:
			mix *= 1.0 - _extension
		if mix <= 0.0:
			continue
		var side := -1.0 if i == 0 else 1.0
		var rest := Vector3(-0.136, -0.078, -0.279) if i == 0 else Vector3(0.149, -0.066, -0.158)
		rest.y += side * 0.011 * _sway
		if i != _hand and _hand >= 0:
			rest = rest.lerp(Vector3(side * 0.154, -0.04, -0.137), _extension)
		var high := Vector3(side * 0.106, 0.008, -0.166)
		var low := Vector3(-0.062, -0.485, -0.225) if i == 0 else Vector3(0.093, -0.24, -0.197)
		var target := center + rest.lerp(high.lerp(low, body_cover), _cover)
		var local: Vector3 = visual.upper_body.to_local(visual.to_global(target))
		_place_arm(visual.arms[i], visual.elbows[i], local, side, mix)


# Two-link IK. Use the rig's knuckle offset, also used by fist_position().
# Keep the elbow below and slightly outside the line to the palm.
func _place_arm(arm: Node3D, elbow: Node3D, target: Vector3, side: float, mix: float) -> void:
	var upper := elbow.position.length()
	var lower := ((elbow.get_node("Hand") as Node3D).position + Vector3.DOWN * 0.035).length()
	var line := target - arm.position
	var distance := clampf(line.length(), absf(upper - lower) + 0.01, upper + lower - 0.01)
	var direction := line.normalized()
	var bend := Vector3(0.31 * side, -1.0, 0.14).slide(direction).normalized()
	var along := (upper * upper - lower * lower + distance * distance) / (2.0 * distance)
	var upper_link := direction * along + bend * sqrt(maxf(0.0, upper * upper - along * along))
	var up := -upper_link.normalized()
	var back := -direction.slide(up).normalized()
	var upper_basis := Basis(up.cross(back), up, back)
	var flexion := upper_link.angle_to(direction * distance - upper_link)
	arm.basis = arm.basis.orthonormalized().slerp(upper_basis, mix)
	elbow.rotation.x = lerpf(elbow.rotation.x, flexion, mix)
