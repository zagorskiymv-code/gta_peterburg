extends Skeleton3D
## Bones are driven in sculpt space. Each joint rotates about its original pivot
## and inherits its parent's displaced joint position (not the rest-pose tilt).
const RIG := preload("res://resources/architecture/atlas_rig.res")

var fist := Vector3.ZERO

func setup(stone: Material) -> void:
	for bone in ["Pelvis", "Spine", "Neck"]:
		add_bone(bone)
	for side in ["Left", "Right"]:
		for bone in ["Arm", "Forearm", "Hand", "Fingers", "Thigh", "Shin", "Foot"]:
			add_bone(side + bone)
	add_bone("LeftShoulder")
	add_bone("RightShoulder")
	var figure := MeshInstance3D.new()
	figure.mesh = RIG
	figure.material_override = stone
	figure.skin = create_skin_from_rest_transforms()
	figure.skeleton = NodePath("..")
	figure.custom_aabb = AABB(Vector3(-1.5, -0.4, -1.6), Vector3(3, 4, 3.6))
	add_child(figure)


func _joint(id: int, parent: Transform3D, pivot: Vector3, orientation: Basis) -> Transform3D:
	var pose := Transform3D(orientation, parent * pivot - orientation * pivot)
	set_bone_pose(id, pose)
	return pose


func animate(lift: float, release: float, crouch: float, phase: float, run: float,
		hand: float, wind: float, strike: float, breath: float) -> void:
	var step := sin(phase) * run
	var bob := (0.077 * cos(2.0 * phase) - 0.098) * run + 0.014 * breath * release
	var shift := Vector3(0.048 * step, bob - 0.28 * crouch - 0.15 * strike - 0.025 * release, 0.0)
	var pelvis := _joint(0, Transform3D(Basis.IDENTITY, shift), Vector3(0, 1.5, 0),
			Basis(Vector3.UP, -step * 0.12 - hand * strike * 0.18))
	var twist := step * 0.21 + hand * (0.43 * wind - 0.50 * strike)
	var lean := 0.11 * release + 0.12 * run + 0.32 * crouch + 0.39 * strike - 0.16 * wind
	var spine := _joint(1, pelvis, Vector3(0, 1.66, 0),
			Basis(Vector3.UP, twist) * Basis(Vector3.RIGHT, lean) * Basis(Vector3.BACK, step * 0.045))
	_joint(2, spine, Vector3(0, 2.62, 0.1), Basis(Vector3.RIGHT, -0.39 * lift + 0.14 * strike))
	for side: float in [-1.0, 1.0]:
		var start := 3 if side < 0 else 10
		var swing := step * side
		var active := side == hand
		var draw := wind if active else 0.0
		var hit := strike if active else 0.0
		# Elbows lead when releasing the lintel. Keep the other arm flexed
		# for balance as the striking shoulder turns through the blow.
		var upper := release * (2.88 + swing * 0.64 + 0.66 * draw - 1.17 * hit)
		var lower := release * (1.72 + swing * 0.53 - 0.63 * draw + 0.14 * hit)
		var out := side * (0.32 + 0.46 * sin(PI * release) + 0.32 * draw - 0.40 * hit)
		var root := spine.basis * Basis(Vector3.BACK, out * release)
		_joint(17 if side < 0 else 18, spine, Vector3(side * 0.425, 2.53, 0.01),
				root * Basis(Vector3.RIGHT, upper * 0.48) * Basis(Vector3.BACK, side * 0.25 * release))
		var arm := _joint(start, spine, Vector3(side * 0.425, 2.53, 0.01),
				root * Basis(Vector3.RIGHT, upper) * Basis(Vector3.BACK, side * 0.51 * release))
		var fore := _joint(start + 1, arm, Vector3(side * 0.626, 2.877, 0.048),
				root * Basis(Vector3.RIGHT, lower) * Basis(Vector3.BACK, -side * 0.65 * release))
		var palm := _joint(start + 2, fore, Vector3(side * 0.376, 3.231, 0.044),
				root * Basis(Vector3.RIGHT, lower) * Basis(Vector3.BACK, -side * 1.31 * release))
		_joint(start + 3, palm, Vector3(side * 0.247, 3.28, 0.06),
				palm.basis * Basis(Vector3.BACK, side * release * 1.76))
		if active:
			fist = palm * Vector3(side * 0.23, 3.285, 0.065)

		var left := side < 0
		var bend := crouch * 0.63 + strike * 0.43
		var knee_lift := maxf(0.0, side * cos(phase)) * run
		var thigh_angle := (0.20 if left else 0.0) * release - bend - swing * 0.57 - knee_lift * 0.48
		var shin_angle := (-0.36 if left else 0.0) * release + bend - swing * 0.57 + knee_lift * 0.92
		var thigh := _joint(start + 4, pelvis, Vector3(0.035 + side * 0.172, 1.53, 0),
				Basis(Vector3.RIGHT, thigh_angle))
		var shin := _joint(start + 5, thigh, Vector3(0.022 + side * 0.19, 0.842, 0.154 if left else -0.02),
				Basis(Vector3.RIGHT, shin_angle))
		_joint(start + 6, shin, Vector3(0.023 + side * 0.233, 0.172, -0.116 if left else -0.022),
				Basis(Vector3.RIGHT, knee_lift * 0.62 - swing * 0.19))
