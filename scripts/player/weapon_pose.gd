extends RefCounted

const UPPER_LENGTH := 0.249
const LOWER_LENGTH := 0.282


static func apply(arms: Array, elbows: Array, slot: int, weight: float, aim: float,
		pitch: float, recoil: float, reload: float, attacking: bool, action: float) -> void:
	if weight <= 0.0 or slot == 0 or (slot == 3 and attacking):
		return
	var rifle := slot == 2
	var right := Vector3(0.17, 0.22, -0.26)
	if slot == 3:
		var lowered := Vector3(0.27, 0.10, -0.18)
		var guard := Vector3(0.24, 0.38, -0.34)
		guard.y += sin(pitch) * 0.09
		right = lowered.lerp(guard, aim)
	else:
		right = Vector3(0.20, 0.25, -0.35) if rifle else Vector3(0.17, 0.27, -0.31)
		var raised := Vector3(0.16, 0.52, -0.38) if rifle else Vector3(0.12, 0.40, -0.45)
		right = right.lerp(raised, aim)
		right = Vector3(0, 0.31, 0) + (right - Vector3(0, 0.31, 0)).rotated(Vector3.RIGHT, pitch * 0.85)
		right += Vector3(0, recoil * 0.035, recoil * (0.075 if rifle else 0.045))
		right = right.lerp(Vector3(0.18, 0.25, -0.20), reload * 0.65)
		if rifle:
			right += Vector3(0.024, -0.018, 0.055) * action
	_solve(arms[1], elbows[1], right, 1.0, weight)
	if rifle or (slot == 1 and (aim > 0.0 or reload > 0.0)):
		var support := Vector3(-0.17, -0.040, -0.16) if rifle else Vector3(-0.068, -0.052, 0.047)
		if rifle:
			support = support.lerp(Vector3(-0.035, -0.051, -0.115), aim)
		support = support.rotated(Vector3.RIGHT, pitch * 0.85)
		support = support.lerp(Vector3(-0.06, 0.085, -0.15), reload)
		if rifle:
			support += Vector3(0.018, 0.019, 0.045) * action
		_solve(arms[0], elbows[0], right + support, -1.0, weight * (1.0 if rifle else maxf(aim, reload)))


static func _solve(arm: Node3D, elbow: Node3D, target: Vector3, side: float, blend: float) -> void:
	var offset := target - arm.position
	if offset.is_zero_approx():
		return
	var direction := offset.normalized()
	var length := clampf(offset.length(), 0.075, UPPER_LENGTH + LOWER_LENGTH - 0.006)
	var along := (UPPER_LENGTH * UPPER_LENGTH + length * length - LOWER_LENGTH * LOWER_LENGTH) / (2.0 * length)
	var bend := Vector3(side * 0.7, -1.0, 0.32).slide(direction).normalized()
	var upper := direction * along + bend * sqrt(maxf(0.0, UPPER_LENGTH * UPPER_LENGTH - along * along))
	var upper_basis := Basis(Quaternion(Vector3.DOWN, upper.normalized()))
	var lower := upper_basis.inverse() * (direction * length - upper)
	var lower_basis := Basis(Quaternion(Vector3.DOWN, lower.normalized()))
	arm.basis = arm.basis.orthonormalized().slerp(upper_basis, blend)
	elbow.basis = elbow.basis.orthonormalized().slerp(lower_basis, blend)
