extends Skeleton3D

const Sections = preload("res://scripts/world/section_mesh.gd")
const WeightedMesh = preload("res://scripts/world/skinned_mesh.gd")
const LEGS := ["LeftFore", "RightFore", "LeftHind", "RightHind"]

static var _skin: Skin
static var _meshes: Array[Mesh] = []

var _horse: Node3D
var _leg_bones: Array[int] = []
var _trunk := 0
var _chest := 0
var _croup := 0
var _head := 0
var _tail := 0
var _tail_end := 0


func build(horse: Node3D, barrel: Mesh, mane: Mesh, tail: Mesh, fur: Material,
		mane_fur: Material, leg_fur: Material) -> void:
	_horse = horse
	var root := _bone("Root", -1, Transform3D.IDENTITY)
	_trunk = _bone("Trunk", root, horse._trunk.transform)
	_chest = _bone("ShoulderGirdle", _trunk, Transform3D(Basis.IDENTITY, Vector3(0, 1.37, -0.55)))
	_croup = _bone("Croup", _trunk, Transform3D(Basis.IDENTITY, Vector3(0, 1.4, 0.62)))
	_head = _bone("Head", _trunk, horse.head.transform)
	_tail = _bone("TailBase", _trunk, horse._tail.transform)
	_tail_end = _bone("TailLength", _tail, Transform3D(Basis.IDENTITY, Vector3(0, -0.43, 0.16)))
	for i in LEGS.size():
		var label: String = LEGS[i]
		var leg := _bone(label + "Upper", root, horse._legs[i].transform)
		_bone(label + "Lower", leg, horse._knees[i].transform)
		_bone(label + "Hoof", leg + 1, horse._hooves[i].transform)
		_leg_bones.append(leg)
	if _skin == null:
		_skin = create_skin_from_rest_transforms()
		_build_meshes(barrel, mane, tail)
	_mesh("WeightedBarrel", _meshes[0], fur)
	_mesh("WeightedManeAndTail", _meshes[1], mane_fur)
	_mesh("WeightedLegs", _meshes[2], leg_fur)
	var head_socket := _socket(_head, "HeadMesh")
	for part in horse.head.get_children():
		if part is GeometryInstance3D:
			part.reparent(head_socket, false)
	for i in LEGS.size():
		var hoof_socket := _socket(_leg_bones[i] + 2, LEGS[i] + "HoofMesh")
		for part in horse._hooves[i].get_children():
			part.reparent(hoof_socket, false)


func sync_pose(shoulder_sway: float, tail_sway: float) -> void:
	set_bone_pose(_trunk, _horse._trunk.transform)
	set_bone_pose(_head, _horse.head.transform)
	set_bone_pose(_tail, _horse._tail.transform)
	set_bone_pose_rotation(_chest, Quaternion(Vector3.RIGHT, shoulder_sway))
	set_bone_pose_rotation(_croup, Quaternion(Vector3.RIGHT, -shoulder_sway))
	set_bone_pose_rotation(_tail_end, Quaternion(Vector3.FORWARD, tail_sway))
	for i in _leg_bones.size():
		var upper := _leg_bones[i]
		set_bone_pose(upper, _horse._legs[i].transform)
		set_bone_pose(upper + 1, _horse._knees[i].transform)
		set_bone_pose(upper + 2, _horse._hooves[i].transform)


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


func _build_meshes(barrel: Mesh, mane: Mesh, tail: Mesh) -> void:
	var mane_rest := get_bone_global_rest(_trunk).translated_local(Vector3(0.052, 0, 0))
	var tail_rest := get_bone_global_rest(_tail).rotated_local(Vector3.RIGHT, PI * 0.5)
	# The supplied vertices are already in skeleton space. Concatenating the
	# indexed surfaces keeps UVs, weights and all four independent limb poses.
	var hair := SurfaceTool.new()
	hair.begin(Mesh.PRIMITIVE_TRIANGLES)
	hair.append_from(WeightedMesh.bind(mane, mane_rest, _mane_weights), 0, Transform3D.IDENTITY)
	hair.append_from(WeightedMesh.bind(tail, tail_rest, _tail_weights), 0, Transform3D.IDENTITY)
	var legs := SurfaceTool.new()
	legs.begin(Mesh.PRIMITIVE_TRIANGLES)
	var fore := _leg_mesh(true)
	var hind := _leg_mesh(false)
	for i in _leg_bones.size():
		var bone := _leg_bones[i]
		var rest := get_bone_global_rest(bone).rotated_local(Vector3.RIGHT, PI * 0.5)
		legs.append_from(WeightedMesh.bind(fore if i < 2 else hind, rest, _leg_weights.bind(bone)),
				0, Transform3D.IDENTITY)
	_meshes = [WeightedMesh.bind(barrel, get_bone_global_rest(_trunk), _barrel_weights),
			hair.commit(), legs.commit()]


func _leg_mesh(fore: bool) -> ArrayMesh:
	# The fore shoulder and hind thigh keep different muscle mass and longitudinal profiles.
	var muscle := 0.103 if fore else 0.146
	var knee := 0.063 if fore else 0.070
	return Sections.build([
		Vector4(-0.175, 0.015, 0.003, 0.004), Vector4(-0.116, 0.018, muscle * 0.80, 0.105),
		Vector4(-0.01, 0.012, muscle, 0.122 if fore else 0.166),
		Vector4(0.13, 0.0, muscle * 0.91, 0.112 if fore else 0.143),
		Vector4(0.32, -0.025 if fore else 0.041, 0.074, 0.087),
		Vector4(0.51, -0.012 if fore else 0.025, 0.056, 0.061),
		Vector4(0.604, 0.0, knee * 0.92, 0.056), Vector4(0.655, 0.006, knee, 0.066),
		Vector4(0.704, 0.004, knee * 0.88, 0.057), Vector4(0.79, 0.004, 0.047, 0.049),
		Vector4(0.98, 0.0, 0.043, 0.046), Vector4(1.15, 0.004, 0.041, 0.045),
		Vector4(1.241, -0.006, 0.046, 0.052), Vector4(1.312, -0.018, 0.054, 0.061),
		Vector4(1.349, -0.020, 0.017, 0.024),
	], 12)


func _barrel_weights(point: Vector3) -> Vector3:
	var second := _chest if point.z < 0.0 else _croup
	return Vector3(_trunk, second, smoothstep(0.10, 0.63, absf(point.z)) * 0.58)


func _mane_weights(point: Vector3) -> Vector3:
	return Vector3(_trunk, _head, smoothstep(0.47, 1.03, -point.z) * 0.82)


func _tail_weights(point: Vector3) -> Vector3:
	return Vector3(_tail, _tail_end, smoothstep(0.21, 0.68, point.z))


func _leg_weights(point: Vector3, upper: int) -> Vector3:
	if point.z < 1.12:
		return Vector3(upper, upper + 1, smoothstep(0.48, 0.80, point.z))
	return Vector3(upper + 1, upper + 2, smoothstep(1.13, 1.34, point.z))
