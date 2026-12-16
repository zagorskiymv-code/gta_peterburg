extends Skeleton3D

const Sections = preload("res://scripts/world/section_mesh.gd")
const WeightedMesh = preload("res://scripts/world/skinned_mesh.gd")
const Anatomy = preload("res://scripts/vehicles/horse_anatomy.gd")
const LEGS := ["LeftFore", "RightFore", "LeftHind", "RightHind"]
const MUSCLES := ["LeftScapula", "RightScapula", "LeftHaunch", "RightHaunch"]
const WITHERS := Vector3(0, 1.59, -0.54)
const POLL := Vector3(0, 1.88, -0.83)

static var _skin: Skin
static var _meshes: Array[Mesh] = []

var _horse: Node3D
var _leg_bones: Array[int] = []
var _muscles: Array[int] = []
var _ears: Array[int] = []
var _trunk := 0
var _chest := 0
var _croup := 0
var _neck := 0
var _poll := 0
var _head := 0
var _head_origin := Vector3.ZERO
var _tail := 0
var _tail_end := 0
var _tail_tip := 0


func build(horse: Node3D, fur: Material, mane_fur: Material, leg_fur: Material) -> void:
	_horse = horse
	var root := _bone("Root", -1, Transform3D.IDENTITY)
	_trunk = _bone("Trunk", root, horse._trunk.transform)
	_chest = _bone("ShoulderGirdle", _trunk, Transform3D(Basis.IDENTITY, Vector3(0, 1.37, -0.55)))
	_croup = _bone("Croup", _trunk, Transform3D(Basis.IDENTITY, Vector3(0, 1.4, 0.62)))
	_head_origin = horse.head.position
	_neck = _bone("NeckBase", _trunk, Transform3D(Basis.IDENTITY, WITHERS))
	_poll = _bone("Poll", _neck, Transform3D(Basis.IDENTITY, POLL - WITHERS))
	_head = _bone("Head", _poll, Transform3D(Basis.IDENTITY, _head_origin - POLL))
	for side: float in [-1.0, 1.0]:
		var root_pose := Transform3D(Basis(Vector3.BACK, -side * 0.19), Vector3(side * 0.073, 0.068, -0.085))
		_ears.append(_bone("LeftEar" if side < 0 else "RightEar", _head, root_pose))
	_tail = _bone("TailBase", _trunk, horse._tail.transform)
	_tail_end = _bone("TailLength", _tail, Transform3D(Basis.IDENTITY, Vector3(0, -0.39, 0.18)))
	_tail_tip = _bone("TailTip", _tail_end, Transform3D(Basis.IDENTITY, Vector3(0, -0.365, 0.04)))
	for i in LEGS.size():
		var label: String = LEGS[i]
		var girdle := _chest if i < 2 else _croup
		var muscle := Transform3D(Basis.IDENTITY, Vector3(horse._legs[i].position.x, 0.02, 0))
		_muscles.append(_bone(MUSCLES[i], girdle, muscle))
		var leg := _bone(label + "Upper", root, horse._legs[i].transform)
		_bone(label + "Lower", leg, horse._knees[i].transform)
		_bone(label + "Fetlock", leg + 1, horse._fetlocks[i].transform)
		_bone(label + "Hoof", leg + 2, horse._hooves[i].transform)
		_leg_bones.append(leg)
	if _skin == null:
		_skin = create_skin_from_rest_transforms()
		_build_meshes()
	_mesh("WeightedBarrel", _meshes[0], fur)
	_mesh("WeightedManeAndTail", _meshes[1], mane_fur)
	_mesh("WeightedLegs", _meshes[2], leg_fur)
	var head_socket := _socket(_head, "HeadMesh")
	for part in horse.head.get_children():
		if part is GeometryInstance3D:
			part.reparent(head_socket, false)
	for i in LEGS.size():
		var hoof_socket := _socket(_leg_bones[i] + 3, LEGS[i] + "HoofMesh")
		for part in horse._hooves[i].get_children():
			part.reparent(hoof_socket, false)


func sync_pose(shoulder_sway: float, tail_sway: float, updated_legs: int) -> void:
	set_bone_pose(_trunk, _horse._trunk.transform)
	_sync_neck(_horse.head.transform, _horse._idle + _horse.coat_index * 1.79)
	set_bone_pose(_tail, _horse._tail.transform)
	set_bone_pose_rotation(_chest, Quaternion(Vector3.RIGHT, shoulder_sway))
	set_bone_pose_rotation(_croup, Quaternion(Vector3.RIGHT, -shoulder_sway))
	set_bone_pose_rotation(_tail_end, Quaternion(Vector3.FORWARD, tail_sway))
	var follow: float = sin(_horse._idle * 2.0 - 1.24) * (0.07 + _horse._gait * 0.13)
	set_bone_pose_rotation(_tail_tip, Quaternion(Vector3.FORWARD, follow))
	# Legs skipped by the settled-stance solver retain their exact local
	# poses. The live trunk, head, ears, tail and inherited motion stay live.
	for i in _leg_bones.size():
		if (updated_legs & (1 << i)) == 0:
			continue
		var upper := _leg_bones[i]
		# A separate proximal skin control allows the blade to slide on the
		# thorax without changing the endpoint of the ground-space leg chain.
		var angle: float = _horse._legs[i].rotation.x
		var sway := angle * (0.23 if i < 2 else 0.14)
		set_bone_pose_rotation(_muscles[i], Quaternion(Vector3.RIGHT, sway))
		set_bone_pose(upper, _horse._legs[i].transform)
		set_bone_pose(upper + 1, _horse._knees[i].transform)
		set_bone_pose(upper + 2, _horse._fetlocks[i].transform)
		set_bone_pose(upper + 3, _horse._hooves[i].transform)


func _sync_neck(target: Transform3D, time: float) -> void:
	# Split nod + translation across the crest and poll. The last joint
	# solves the exact authored head transform to keep both bit rings on the reins.
	var q := target.basis.get_rotation_quaternion()
	var lift := target.origin - _head_origin
	var base := Transform3D(Basis(Quaternion.IDENTITY.slerp(q, 0.23)), WITHERS + lift * 0.22)
	var poll := Transform3D(Basis(Quaternion.IDENTITY.slerp(q, 0.68)), POLL + lift * 0.79)
	set_bone_pose(_neck, base)
	set_bone_pose(_poll, base.inverse() * poll)
	set_bone_pose(_head, poll.inverse() * target)
	for i in 2:
		var side := i * 2.0 - 1.0
		var listen := smoothstep(0.66, 0.96, sin(time * (1.17 + i * 0.31) + i * 2.22))
		var yaw := -side * (0.08 + 0.78 * listen)
		var pitch := 0.08 + listen * 0.29 + 0.056 * sin(time * 3.42 + i)
		var ear := Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, -side * 0.19) * Basis(Vector3.RIGHT, pitch)
		set_bone_pose_rotation(_ears[i], ear.get_rotation_quaternion())


func _bone(label: String, parent_index: int, rest: Transform3D) -> int:
	var bone := add_bone(label)
	set_bone_parent(bone, parent_index)
	set_bone_rest(bone, rest)
	set_bone_pose(bone, rest)
	return bone


func _socket(bone: int, label: String) -> BoneAttachment3D:
	var attachment := BoneAttachment3D.new()
	attachment.name = label
	attachment.bone_idx = bone
	add_child(attachment)
	return attachment


func _mesh(label: String, mesh: Mesh, material: Material) -> void:
	var part := MeshInstance3D.new()
	part.name = label
	part.mesh = mesh
	part.skin = _skin
	part.skeleton = NodePath("..")
	part.material_override = material
	part.custom_aabb = AABB(Vector3(-0.74, -0.45, -1.72), Vector3(1.48, 3.02, 3.40))
	add_child(part)


func _build_meshes() -> void:
	# All variants share the same three weighted draws and immutable bind skin.
	var body := SurfaceTool.new()
	body.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append(body, Anatomy.body(), get_bone_global_rest(_trunk), _barrel_weights)
	var ear := Anatomy.ear()
	for bone in _ears:
		var ear_rest := get_bone_global_rest(bone).rotated_local(Vector3.RIGHT, -PI * 0.5)
		_append(body, ear, ear_rest, _rigid.bind(bone))
	var hair := SurfaceTool.new()
	hair.begin(Mesh.PRIMITIVE_TRIANGLES)
	var mane := Sections.build([
		Vector4(-1.11, 2.041, 0.010, 0.012), Vector4(-1.035, 2.063, 0.069, 0.039),
		Vector4(-0.935, 2.051, 0.081, 0.060), Vector4(-0.815, 2.014, 0.086, 0.066),
		Vector4(-0.714, 1.944, 0.094, 0.075), Vector4(-0.610, 1.861, 0.099, 0.066),
		Vector4(-0.520, 1.799, 0.094, 0.051), Vector4(-0.417, 1.744, 0.072, 0.038),
		Vector4(-0.318, 1.676, 0.008, 0.008)], 12)
	_append(hair, mane, Transform3D(Basis.IDENTITY, Vector3(0.035, 0, 0)), _mane_weights)
	# Overlapping wisps follow the crest. Alternate their fall, length and
	# rake, all inside the existing hair draw and sharing the poll weights.
	var lock := Sections.build([
		Vector4(0.0, 0, 0.009, 0.032), Vector4(0.07, 0, 0.018, 0.068),
		Vector4(0.146, 0.034, 0.017, 0.052), Vector4(0.24, 0.096, 0.002, 0.004)], 6)
	for i in 8:
		var p := Vector3(0.061, 2.052 - 0.026 * i - 0.0034 * i * i, -0.975 + 0.066 * i)
		var sweep := Basis(Vector3.BACK, 0.40 + 0.029 * i) * Basis(Vector3.RIGHT, 1.39 + 0.13 * sin(i * 2.8))
		var length := 0.66 + 0.21 * sin(i * 4.82) + 0.022 * i
		_append(hair, lock, Transform3D(sweep.scaled_local(Vector3(1, 1, length)), p), _mane_weights_at.bind(p.z))
	var tail := Sections.build([
		Vector4(-0.036, 0.015, 0.053, 0.043), Vector4(0.04, 0.088, 0.063, 0.064),
		Vector4(0.18, 0.152, 0.076, 0.062), Vector4(0.35, 0.181, 0.089, 0.068),
		Vector4(0.58, 0.203, 0.112, 0.076), Vector4(0.78, 0.235, 0.103, 0.065),
		Vector4(0.945, 0.258, 0.068, 0.046), Vector4(1.045, 0.316, 0.006, 0.005)], 14, 7, 0.15)
	var dock := get_bone_global_rest(_tail).rotated_local(Vector3.RIGHT, PI * 0.5)
	_append(hair, tail, dock, _tail_weights)
	var legs := SurfaceTool.new()
	legs.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in _leg_bones.size():
		var bone := _leg_bones[i]
		var rest := get_bone_global_rest(bone).rotated_local(Vector3.RIGHT, PI * 0.5)
		var leg := Anatomy.leg(i < 2, -1.0 if i % 2 == 0 else 1.0)
		_append(legs, leg, rest, _leg_weights.bind(bone, _muscles[i]))
	_meshes = [body.commit(), hair.commit(), legs.commit()]


static func _append(surface: SurfaceTool, mesh: Mesh, rest: Transform3D, weights: Callable) -> void:
	surface.append_from(WeightedMesh.bind(mesh, rest, weights), 0, Transform3D.IDENTITY)


func _barrel_weights(point: Vector3) -> Vector3:
	if point.z < -0.4 and point.y > 1.37:
		var lift := smoothstep(1.37, 2.00, point.y)
		var along := minf(lift, smoothstep(0.40, 1.01, -point.z))
		if along < 0.48:
			return Vector3(_chest, _neck, along / 0.48)
		return Vector3(_neck, _poll, (along - 0.48) / 0.52)
	var second := _chest if point.z < 0.0 else _croup
	return Vector3(_trunk, second, smoothstep(0.10, 0.63, absf(point.z)) * 0.65)


func _mane_weights(point: Vector3) -> Vector3:
	return _mane_weights_at(point, point.z)


func _mane_weights_at(_point: Vector3, z: float) -> Vector3:
	if z > -0.61:
		return Vector3(_trunk, _neck, smoothstep(0.31, 0.61, -z))
	return Vector3(_neck, _poll, smoothstep(0.61, 0.99, -z))


func _tail_weights(point: Vector3) -> Vector3:
	if point.z < 0.58:
		return Vector3(_tail, _tail_end, smoothstep(0.23, 0.54, point.z))
	return Vector3(_tail_end, _tail_tip, smoothstep(0.60, 0.96, point.z))


func _leg_weights(point: Vector3, upper: int, muscle: int) -> Vector3:
	if point.z < 0.40:
		return Vector3(muscle, upper, smoothstep(-0.08, 0.35, point.z))
	if point.z < 1.0:
		return Vector3(upper, upper + 1, smoothstep(0.51, 0.79, point.z))
	if point.z < 1.23:
		return Vector3(upper + 1, upper + 2, smoothstep(1.065, 1.223, point.z))
	return Vector3(upper + 2, upper + 3, smoothstep(1.237, 1.324, point.z))


static func _rigid(_point: Vector3, bone: int) -> Vector3:
	return Vector3(bone, bone, 0)
