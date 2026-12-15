extends Skeleton3D

const WeightedMesh = preload("res://scripts/world/skinned_mesh.gd")
const Sections = preload("res://scripts/world/section_mesh.gd")
const LEG_LABELS := ["LeftFore", "RightFore", "LeftHind", "RightHind"]

# The two species share the joint layout. Their bind geometry and skin resources differ.
static var _meshes: Dictionary = {}
static var _skins: Dictionary = {}

var _torso: Node3D
var _head: Node3D
var _tail: Node3D
var _legs: Array[Node3D]
var _shins: Array[Node3D]
var _ankles: Array[Node3D]
var _paws: Array[Node3D]
var _limb_bones: Array[int] = []
var _spine := 0
var _chest := 0
var _pelvis := 0
var _neck := 0
var _ears: Array[int] = []
var _head_bone := 0
var _tail_base := 0
var _tail_mid := 0
var _tail_tip := 0


func build(cat: bool, body: Node3D, head: Node3D, tail: Node3D, legs: Array[Node3D],
		shins: Array[Node3D], ankles: Array[Node3D], paws: Array[Node3D], body_mesh: Mesh, tail_mesh: Mesh, fur: Material,
		leg_fur: Material) -> void:
	_torso = body
	_head = head
	_tail = tail
	_legs = legs
	_shins = shins
	_ankles = ankles
	_paws = paws
	_spine = _bone("Spine", -1, _torso.transform)
	_chest = _bone("Chest", _spine, Transform3D(Basis.IDENTITY, Vector3(0, 0, -0.24)))
	_pelvis = _bone("Pelvis", _spine, Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.24)))
	var pivot := Transform3D(Basis.IDENTITY, Vector3(0, 0.065, -0.29))
	_neck = _bone("Neck", _spine, pivot)
	_head_bone = _bone("Head", _neck, pivot.affine_inverse() * _head.transform)
	for side in ["LeftEar", "RightEar"]:
		var ear := _head.get_node(side) as Node3D
		var joint := _bone(side, _head_bone, ear.transform)
		_ears.append(joint)
		_attach(joint, ear, side + "Skin")
	_tail_base = _bone("TailBase", _spine, _tail.transform)
	var tail_mid_at := Vector3(0, 0.14 if cat else 0.11, 0.18)
	var tail_tip_at := Vector3(0, 0.34 if cat else 0.21, 0.35)
	_tail_mid = _bone("TailMid", _tail_base, Transform3D(Basis.IDENTITY, tail_mid_at))
	_tail_tip = _bone("TailTip", _tail_mid, Transform3D(Basis.IDENTITY, tail_tip_at - tail_mid_at))
	for i in LEG_LABELS.size():
		var label: String = LEG_LABELS[i]
		var leg := _bone(label + "Upper", _spine, _legs[i].transform)
		var lower := _bone(label + "Lower", leg, _shins[i].transform)
		var ankle := _bone(label + ("Carpus" if i < 2 else "Hock"), lower, _ankles[i].transform)
		_bone(label + "Paw", ankle, _paws[i].transform)
		_limb_bones.append(leg)
	if not _meshes.has(cat):
		_meshes[cat] = _build_meshes(cat, body_mesh, tail_mesh)
		_skins[cat] = create_skin_from_rest_transforms()
	var meshes: Array = _meshes[cat]
	var skin: Skin = _skins[cat]
	_mount_mesh("WeightedTorso", meshes[0], skin, fur)
	_mount_mesh("WeightedTail", meshes[1], skin, fur)
	_attach(_head_bone, _head, "HeadSkin")
	for i in _limb_bones.size():
		_mount_mesh(LEG_LABELS[i] + "Skin", meshes[i + 2], skin, leg_fur)
		_attach(_limb_bones[i] + 3, _paws[i], LEG_LABELS[i] + "Pad")


func sync_pose(spine_sway: float, tail_curl: float, tail_sway: float, ear_motion: Vector2) -> void:
	set_bone_pose(_spine, _torso.transform)
	set_bone_pose_rotation(_chest, Quaternion(Vector3.UP, spine_sway))
	set_bone_pose_rotation(_pelvis, Quaternion(Vector3.UP, -spine_sway))
	# Distribute the turn along the neck while keeping the gaze direction.
	var neck_rotation := Quaternion.IDENTITY.slerp(_head.quaternion, 0.46)
	set_bone_pose_rotation(_neck, neck_rotation)
	set_bone_pose_rotation(_head_bone, neck_rotation.inverse() * _head.quaternion)
	for i in _ears.size():
		var side := -1.0 if i == 0 else 1.0
		set_bone_pose_rotation(_ears[i], Basis.from_euler(Vector3(ear_motion[i],
				side * ear_motion[i] * 0.72, side * ear_motion[i] * 0.4)).get_rotation_quaternion())
	set_bone_pose(_tail_base, _tail.transform)
	set_bone_pose_rotation(_tail_mid, Basis.from_euler(Vector3(tail_curl, tail_sway, 0)).get_rotation_quaternion())
	set_bone_pose_rotation(_tail_tip, Basis.from_euler(Vector3(tail_curl * 0.72, -tail_sway * 0.86, 0)).get_rotation_quaternion())
	for i in _limb_bones.size():
		var upper := _limb_bones[i]
		set_bone_pose(upper, _legs[i].transform)
		set_bone_pose(upper + 1, _shins[i].transform)
		set_bone_pose(upper + 2, _ankles[i].transform)
		set_bone_pose(upper + 3, _paws[i].transform)


func _bone(label: String, parent_index: int, rest: Transform3D) -> int:
	var bone := add_bone(label)
	set_bone_parent(bone, parent_index)
	set_bone_rest(bone, rest)
	set_bone_pose(bone, rest)
	return bone


func _attach(bone: int, source: Node3D, label: String) -> void:
	var socket := BoneAttachment3D.new()
	socket.name = label
	socket.bone_idx = bone
	add_child(socket)
	for part in source.get_children():
		part.reparent(socket, false)


func _mount_mesh(label: String, mesh: Mesh, skin: Skin, material: Material) -> void:
	var part := MeshInstance3D.new()
	part.name = label
	part.mesh = mesh
	part.skin = skin
	part.skeleton = NodePath("..")
	part.material_override = material
	part.custom_aabb = AABB(Vector3(-0.49, -0.16, -0.80), Vector3(0.98, 1.48, 1.83))
	add_child(part)


func _build_meshes(cat: bool, body_mesh: Mesh, tail_mesh: Mesh) -> Array:
	var result := [
		WeightedMesh.bind(body_mesh, get_bone_global_rest(_spine), _body_weights),
		WeightedMesh.bind(tail_mesh, get_bone_global_rest(_tail_base), _tail_weights),
	]
	var fore := _limb_mesh(cat, true)
	var hind := _limb_mesh(cat, false)
	for i in _limb_bones.size():
		var upper := _limb_bones[i]
		var rest := get_bone_global_rest(upper).rotated_local(Vector3.RIGHT, PI * 0.5)
		result.append(WeightedMesh.bind(fore if i < 2 else hind, rest, _leg_weights.bind(upper)))
	return result


func _limb_mesh(cat: bool, fore: bool) -> ArrayMesh:
	# Rounder haunches, a distinct hock, and a slimmer forepaw profile on the cat.
	var width := (0.055 if fore else 0.078) * (0.92 if cat else 1.0)
	var joint := 0.039 if cat else 0.045
	var fore_or_hind := 1.0 if fore else 1.16
	return Sections.build([
		Vector4(-0.095, 0, 0.002, 0.002), Vector4(-0.067, 0.011, width * 0.79, 0.064 * fore_or_hind),
		Vector4(-0.015, 0.013, width, 0.075 * fore_or_hind), Vector4(0.054, 0.004, width * 0.95, 0.074 * fore_or_hind),
		Vector4(0.122, -0.007, width * 0.76, 0.057 * fore_or_hind), Vector4(0.168, -0.006, joint, 0.047),
		Vector4(0.201, 0, joint * 0.91, 0.048), Vector4(0.232, 0.006, joint * 0.92, 0.043),
		Vector4(0.282, 0.006, joint * 0.80, 0.037), Vector4(0.345, 0, joint * 0.68, 0.033),
		Vector4(0.389, -0.006, joint * 0.71, 0.034), Vector4(0.411, -0.007, 0.019, 0.020),
		Vector4(0.424, -0.008, 0.002, 0.002),
	], 10)


func _body_weights(point: Vector3) -> Vector3:
	if point.z < -0.31:
		return Vector3(_chest, _neck, smoothstep(0.31, 0.46, -point.z))
	var target := _chest if point.z < 0.0 else _pelvis
	return Vector3(_spine, target, smoothstep(0.035, 0.28, absf(point.z)))


func _tail_weights(point: Vector3) -> Vector3:
	if point.z < 0.24:
		return Vector3(_tail_base, _tail_mid, smoothstep(0.06, 0.24, point.z))
	return Vector3(_tail_mid, _tail_tip, smoothstep(0.24, 0.43, point.z))


func _leg_weights(point: Vector3, upper: int) -> Vector3:
	if point.z < 0.255:
		return Vector3(upper, upper + 1, smoothstep(0.145, 0.255, point.z))
	if point.z < 0.36:
		return Vector3(upper + 1, upper + 2, smoothstep(0.261, 0.359, point.z))
	return Vector3(upper + 2, upper + 3, smoothstep(0.36, 0.419, point.z))
