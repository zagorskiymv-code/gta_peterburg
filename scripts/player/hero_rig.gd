extends Skeleton3D

const MeshProfiles = preload("res://scripts/player/character_head.gd")
const Materials = preload("res://scripts/player/character_materials.gd")
const HeroCostume = preload("res://scripts/player/hero_costume.gd")

# From boot top to high waist. Each row describes height, side radius,
# fore/aft radius and the fore/aft offset of a tailored trouser leg.
const TROUSER_SECTIONS := [
	Vector4(-0.818, 0.051, 0.054, -0.003), Vector4(-0.798, 0.058, 0.057, -0.003),
	Vector4(-0.772, 0.058, 0.062, -0.006), Vector4(-0.732, 0.059, 0.057, -0.003),
	Vector4(-0.648, 0.064, 0.065, 0.009), Vector4(-0.565, 0.067, 0.070, 0.010),
	Vector4(-0.486, 0.065, 0.064, 0.004), Vector4(-0.453, 0.067, 0.066, -0.004),
	Vector4(-0.426, 0.066, 0.069, -0.009), Vector4(-0.403, 0.068, 0.073, -0.011),
	Vector4(-0.361, 0.071, 0.073, -0.009), Vector4(-0.282, 0.081, 0.084, -0.002),
	Vector4(-0.192, 0.088, 0.088, 0.009), Vector4(-0.105, 0.097, 0.096, 0.014),
	Vector4(-0.035, 0.098, 0.104, 0.013), Vector4(0.030, 0.093, 0.101, 0.009),
]

# Shared, material-independent shells. Each actor keeps its own skin, pose
# and material slots. This is populated only while binding, never per frame.
const SHELL_LIMIT := 80
static var _tailored_shells: Dictionary = {}
static var _trouser_meshes: Array[ArrayMesh] = []
static var _tucked_trouser_meshes: Array[ArrayMesh] = []

var _drivers: Array[Node3D] = []
var _offsets: Array[Vector3] = []
var _local_bones: Array[int] = []
var _offset_bones: Array[int] = []
var _steering_bones: Array[int] = []
var _cuts: Array[Array] = []
var _fittings: Array = []
var _swatches: Array[Material] = []
var _hidden_parts: Array[MeshInstance3D] = []
var _costume: MeshInstance3D
var _hand_surface := -1
var _hand_bones: Array[int] = []
var _palms: Array[int] = []
var _redesigned := false
var _left_upper_arm: int
var _digits: Array[PackedInt32Array] = []
var _curl := Vector2(-1, -1)
var _wrist_adjusted := [false, false]
var _right_hand_equipment: BoneAttachment3D
var _stowed_equipment: Dictionary[int, Node3D] = {}
var _weapon_belt: BoneAttachment3D


func build(visual: Node3D, player_costume: bool) -> BoneAttachment3D:
	var root := _joint("Root", -1, visual)
	var hips := _joint("Hips", root, visual.body)
	var spine := _joint("Spine", hips, visual.upper_body, Vector3(0, 0.12, 0))
	_steering_bones.append(spine)
	var chest := _joint("Chest", spine, visual.upper_body, Vector3(0, 0.31, 0))
	var upper_chest := _joint("UpperChest", chest, visual.upper_body, Vector3(0, 0.44, 0))
	var neck := _joint("Neck", upper_chest, visual.upper_body, Vector3(0, 0.51, -0.012))
	var head_bone := _joint("Head", neck, visual.head)

	for part_name: String in ["CoatTorso", "CoatShoulders", "Waistcoat", "ShirtFront",
			"Cravat", "LeftLapel", "RightLapel", "LeftCollar", "RightCollar"]:
		var part: MeshInstance3D = visual.upper_body.get_node(part_name)
		# The waist and tails follow the hips toward the hem. Lapels and shirt follow the chest.
		var crosses_waist: bool = part_name == "CoatTorso" or (visual._cloth and part_name in ["Waistcoat", "CoatShoulders"])
		var lower := hips if crosses_waist else chest
		_add_part(part, chest, lower, Vector2(0.96, 1.17))

	var thighs: Array[int] = []
	var shins: Array[int] = []
	var forearms: Array[int] = []
	var upper_arms: Array[int] = []
	var boots: Array[int] = []
	if _trouser_meshes.is_empty():
		_trouser_meshes = [_trouser_leg(-1.0), _trouser_leg(1.0)]
	for i in 2:
		var side := "Left" if i == 0 else "Right"
		var sign_x := -1.0 if i == 0 else 1.0
		var arm: Node3D = visual.arms[i]
		var elbow: Node3D = visual.elbows[i]
		var arm_socket := _joint(side + "Shoulder", upper_chest, visual.upper_body,
				Vector3(sign_x * 0.10, 0.44, 0))
		var upper_arm := _joint(side + "UpperArm", arm_socket, arm)
		if i == 0:
			_left_upper_arm = upper_arm
			_steering_bones.append(upper_arm)
		var lower_arm := _joint(side + "LowerArm", upper_arm, elbow)
		upper_arms.append(upper_arm)
		forearms.append(lower_arm)
		var hand_part: MeshInstance3D = elbow.get_node("Hand")
		var hand := _joint(side + "Hand", lower_arm, elbow, hand_part.position)
		_hand_bones.append(hand)
		_add_part(arm.get_node("UpperSleeve"), upper_arm, lower_arm)
		for part_name: String in ["Cuff", "ShirtCuff"]:
			_add_part(elbow.get_node(part_name), lower_arm)

		var leg: Node3D = visual.legs[i]
		var knee: Node3D = visual.knees[i]
		var ankle: Node3D = visual.ankles[i]
		var thigh := _joint(side + "UpperLeg", hips, leg)
		thighs.append(thigh)
		var shin := _joint(side + "LowerLeg", thigh, knee)
		shins.append(shin)
		var foot := _joint(side + "Foot", shin, ankle)
		boots.append(foot)
		_joint(side + "Toes", foot, ankle, Vector3(0, -0.075, -0.132))
		var trousers: MeshInstance3D = leg.get_node("Thigh")
		var boot_shaft: MeshInstance3D = knee.get_node("BootShaft")
		if trousers.visible:
			var wool := Materials.get_material(Color("#403d3a"), Materials.Finish.STRIPED_WOOL) \
					if player_costume else trousers.material_override
			if boot_shaft.visible and _tucked_trouser_meshes.is_empty():
				_tucked_trouser_meshes = [_trouser_leg(-1.0, true), _trouser_leg(1.0, true)]
			var trouser_mesh := _tucked_trouser_meshes[i] if boot_shaft.visible else _trouser_meshes[i]
			_add_geometry(trouser_mesh, get_bone_global_rest(thigh), wool, thigh, shin, Vector2(0.425, 0.588))
			for old_panel: MeshInstance3D in [trousers, knee.get_node("KneeVolume"), knee.get_node("TrouserLeg")]:
				_hidden_parts.append(old_panel)
		_add_part(boot_shaft, shin)
		for part_name: String in ["BootUpper", "Sole", "StackedHeel", "VampCreases"]:
			_add_part(ankle.get_node(part_name), foot)
	if visual.redesigned_hero:
		var head_rest := get_bone_global_rest(head_bone)
		var neckline := Vector2(0.012, 0.064) + Vector2.ONE * head_rest.origin.y
		_add_geometry(HeroCostume.NECK, head_rest, HeroCostume.skin_material(), head_bone, neck, neckline)
		_redesigned = true
		for i in 2:
			_bind_hero_limbs(i, upper_arms[i], forearms[i], boots[i])
		for panel in HeroCostume.body_panels():
			_add_geometry(panel.mesh, get_bone_global_rest(hips),
					panel.material, chest, hips, Vector2(1.02, 1.17))
		var trouser_bones := PackedInt32Array([hips, thighs[0], thighs[1], shins[0], shins[1]])
		_add_geometry(HeroCostume.TROUSERS, Transform3D.IDENTITY, HeroCostume.trouser_material(),
				hips, -1, Vector2.ZERO, -1, 1.0, trouser_bones)

	else:
		for i in 2:
			var wrist: MeshInstance3D = visual.elbows[i].get_node("AnatomicalHand")
			var material: Material = visual.elbows[i].get_node("Hand").material_override
			_bind_hand(i, forearms[i], wrist.mesh, material)
			_hidden_parts.append(wrist)
		set_grip(0.70 if visual.carry_arm == 0 else 0.16, 0.70 if visual.carry_arm == 1 else 0.19)

	var tails: MeshInstance3D = visual.upper_body.get_node("CoatHem")
	# Keep dress weights on child joints, separate from procedural leg IK.
	# Only a wardrobe with a hem gets these. No extra surface or skeleton.
	var drape := thighs
	if visual._cloth:
		# An ankle-length walking skirt follows the shin (the trailing
		# foot may still be behind the body with its thigh already forward).
		var long_gore: bool = visual.body.has_node("GoredSkirt")
		var anchors := shins if long_gore else thighs
		var pivots: Array = visual.knees if long_gore else visual.legs
		drape = [_joint("LeftDrape", anchors[0], pivots[0]),
				_joint("RightDrape", anchors[1], pivots[1])]
		visual._cloth.bind(self, drape[0], drape[1])
		for trim: Node in visual.upper_body.get_children():
			if trim is MeshInstance3D and (trim.name in [&"TailoredButtons",
					&"LeftPocketWelt", &"RightPocketWelt", &"LeftBackButton", &"RightBackButton",
					&"NeckStock", &"Chemisette", &"ShoulderCape", &"CapeBinding",
					&"LeatherBelt", &"Buckle", &"BroadSash", &"WaistSash", &"Waistband",
					&"SatchelStrap", &"ApronStrapLeft", &"ApronStrapRight", &"ApronTies"]
					or trim.name.begins_with("WaistcoatButton") or trim.name.begins_with("WorkSuspender")):
				# The insert and its fastenings must share the torso's exact
				# blend. Rigid child nodes slide over the waist on every step.
				_add_part(trim, chest, hips, Vector2(.96, 1.17))
	if tails.visible:
		var tails_bind := global_transform.affine_inverse() * tails.global_transform
		if not visual._cloth:
			tails_bind.basis = tails_bind.basis.scaled_local(Vector3(1.13, 1.0, 1.19))
		var binding: Vector2 = tails.get_meta(&"seat_rise", Vector2(.78, .94))
		_add_geometry(tails.mesh, tails_bind, tails.material_override, hips, drape[0],
				binding, drape[1], 1.0, PackedInt32Array(), true)
		_hidden_parts.append(tails)
	for garment_name: String in ["CoatSkirts", "GoredSkirt"]:
		var garment := visual.body.get_node_or_null(garment_name) as MeshInstance3D
		if garment != null and garment.visible:
			var garment_bind := global_transform.affine_inverse() * garment.global_transform
			var skirt := garment_name == "GoredSkirt"
			var rise := Vector2(.27, .79) if skirt else Vector2(.62, .985)
			_add_geometry(garment.mesh, garment_bind, garment.material_override, hips, drape[0],
					rise, drape[1], .44 if skirt else .92, PackedInt32Array(), true)
			_hidden_parts.append(garment)
	for part_name: String in ["GatheredApron", "ApronPocket"]:
		var apron := visual.upper_body.get_node_or_null(part_name) as MeshInstance3D
		if apron != null and apron.visible:
			var apron_bind := global_transform.affine_inverse() * apron.global_transform
			_add_geometry(apron.mesh, apron_bind, apron.material_override, chest, drape[0],
					Vector2(0.68, 0.99), drape[1], 0.84)
			_hidden_parts.append(apron)

	var hand_skin: Material = visual.elbows[0].get_node("Hand").material_override
	_costume = MeshInstance3D.new()
	_costume.name = "TailoredCostume"
	_costume.mesh = _assemble()
	for index in _swatches.size():
		_costume.set_surface_override_material(index, _swatches[index])
		if _swatches[index] == hand_skin:
			_hand_surface = index
	_swatches.clear()
	_cuts.clear()
	_costume.skin = create_skin_from_rest_transforms()
	_costume.skeleton = NodePath("..")
	# Seated and airborne limbs can extend beyond the standing bind pose.
	_costume.custom_aabb = AABB(Vector3(-0.8, -0.25, -1.0), Vector3(1.6, 2.45, 1.75))
	add_child(_costume)
	for part in _hidden_parts:
		part.hide()
	_hidden_parts.clear()
	sync_pose()
	var portrait := BoneAttachment3D.new()
	portrait.name = "Portrait"
	portrait.bone_idx = head_bone
	add_child(portrait)
	for part in visual.head.get_children():
		part.reparent(portrait, false)
	return portrait


func _bind_hero_limbs(index: int, upper_arm: int, forearm: int, foot: int) -> void:
	_add_geometry(HeroCostume.rolled_sleeve(index), get_bone_global_rest(upper_arm),
			HeroCostume.shirt_material(), upper_arm, forearm, Vector2.ZERO)
	_bind_hand(index, forearm, HeroCostume.forearm(index), HeroCostume.skin_material())
	for panel in HeroCostume.boot_panels(index):
		_add_geometry(panel.mesh, get_bone_global_rest(foot), panel.material, foot, -1, Vector2.ZERO)


func set_hand_material(material: Material) -> void:
	if _hand_surface >= 0:
		_costume.set_surface_override_material(_hand_surface, material)


# The visual palm is a child of the original socket. Finger motion never
# moves attachments or affects gameplay. Offsets are in forearm bind space.
func _bind_hand(index: int, forearm: int, mesh: ArrayMesh, material: Material) -> void:
	var side := "Left" if index == 0 else "Right"
	var hand := _hand_bones[index]
	var palm := _joint(side + "Fingers", hand, _drivers[hand], _offsets[hand])
	_palms.append(palm)
	var joints: PackedVector3Array = mesh.get_meta("phalanges")
	var digits := PackedInt32Array()
	for name in ["Index", "Middle", "Ring", "Pinky", "Thumb"]:
		var parent := palm
		for segment in 3:
			parent = _joint(side + name + str(segment + 1), parent, _drivers[hand], joints[digits.size()])
			digits.append(parent)
	_digits.append(digits)
	var mapping := PackedInt32Array([forearm, palm])
	mapping.append_array(digits)
	_add_geometry(mesh, get_bone_global_rest(forearm), material, forearm, -1, Vector2.ZERO, -1, 1.0, mapping)


# The source already has a slight bend. Close the fan at the knuckles and
# let the little finger curl more than the index in a relaxed hand.
const FAN := [-0.265, 0.06, 0.24, 0.365]
const RELAXED := [
	Vector3(-0.14, 0.01, 0.02), Vector3(-0.19, 0.05, 0.06),
	Vector3(-0.11, 0.09, 0.07), Vector3(-0.09, 0.13, 0.10),
]
const CLOSED := [
	Vector3(0.81, 1.05, 0.58), Vector3(0.78, 1.15, 0.66),
	Vector3(0.85, 1.18, 0.75), Vector3(0.86, 1.20, 0.78),
]


func set_grip(left: float, right: float) -> void:
	for i in 2:
		var curl := clampf(left if i == 0 else right, 0.0, 1.0)
		var sign_x := 1.0 if i == 0 else -1.0
		var changed := not is_equal_approx(_curl[i], curl)
		if _wrist_adjusted[i] or changed:
			set_bone_pose(_palms[i], Transform3D(Basis(Vector3.BACK, sign_x * curl * 0.09), Vector3.ZERO))
			_wrist_adjusted[i] = false
		if not changed:
			continue
		_curl[i] = curl
		var digits := _digits[i]
		for finger in 4:
			var angles: Vector3 = RELAXED[finger].lerp(CLOSED[finger], curl)
			for segment in 3:
				var rotation := Quaternion(Vector3.BACK, sign_x * angles[segment])
				if segment == 0:
					rotation = rotation * Quaternion(Vector3.RIGHT, FAN[finger])
				set_bone_pose_rotation(digits[3 * finger + segment], rotation)
		# The thumb opposes the palm on a different axis from the fingers.
		var opposition := Quaternion(Vector3.UP, -sign_x * 1.10 * curl)
		var thumb := Quaternion(Vector3.RIGHT, -0.48 + 1.44 * curl) * opposition
		set_bone_pose_rotation(digits[12], thumb)
		set_bone_pose_rotation(digits[13], Quaternion(Vector3.RIGHT, -0.24 - 0.51 * curl))
		set_bone_pose_rotation(digits[14], Quaternion(Vector3.RIGHT, -0.53 * curl))


# Shoulder protraction takes up the remaining reach of the support arm.
# sync_pose restores the authored shoulder every frame.
func reach_left(shift: Vector3) -> void:
	var upper := _left_upper_arm
	var parent := _drivers[upper].get_parent() as Node3D
	set_bone_pose_position(upper, get_bone_pose_position(upper) + parent.global_basis.inverse() * shift)


func pose_palm(index: int, orientation: Basis, offset: Vector3, weight: float) -> void:
	var palm := _palms[index]
	var local := _drivers[_hand_bones[index]].global_basis.orthonormalized().inverse() * orientation
	var target := Transform3D(local * Basis(Vector3.RIGHT, PI * 0.5), local * offset)
	set_bone_pose(palm, get_bone_pose(palm).interpolate_with(target, weight))
	_wrist_adjusted[index] = true


func fist_position(index: int) -> Vector3:
	var hand := _hand_bones[index]
	# Read the hand's driver with the same bind offset as the skin, before
	# Skeleton3D commits its deferred pose update for rendering.
	return _drivers[hand].to_global(_offsets[hand] + Vector3(0, -0.035, 0))


func right_hand_equipment_socket() -> BoneAttachment3D:
	if _right_hand_equipment == null:
		_right_hand_equipment = BoneAttachment3D.new()
		_right_hand_equipment.name = "RightHandEquipment"
		_right_hand_equipment.bone_idx = _hand_bones[1]
		add_child(_right_hand_equipment)
	return _right_hand_equipment


func stowed_equipment_socket(slot: int) -> Node3D:
	if not _stowed_equipment.has(slot):
		var back := slot == 2
		if not back and _redesigned:
			if _weapon_belt == null:
				_weapon_belt = BoneAttachment3D.new()
				_weapon_belt.name = "WeaponBelt"
				_weapon_belt.bone_idx = find_bone("Hips")
				add_child(_weapon_belt)
				HeroCostume.fit_weapon_belt(_weapon_belt)
			_stowed_equipment[slot] = HeroCostume.fit_weapon_carrier(_weapon_belt, slot == 3)
			return _stowed_equipment[slot]
		var attachment := BoneAttachment3D.new()
		attachment.name = "StowedWeapon%d" % slot
		attachment.bone_idx = find_bone("Spine" if back else "Hips")
		add_child(attachment)
		var socket := Node3D.new()
		attachment.add_child(socket)
		if back:
			socket.position = Vector3(-0.08, 0.034, 0.180) if _redesigned else Vector3(-0.08, 0.07, 0.24)
			socket.basis = Basis(Vector3.BACK, -0.57 if _redesigned else -0.40) * Basis(Vector3.RIGHT, 1.37)
		else:
			socket.position = Vector3(0.255 if slot == 1 else -0.215, -0.085, 0.035)
			socket.rotation = Vector3(-1.43, 0, 0)
		_stowed_equipment[slot] = socket
	return _stowed_equipment[slot]


func set_sidearm_carriers(has_revolver: bool, has_knife: bool) -> void:
	if _weapon_belt == null:
		return
	_weapon_belt.visible = has_revolver or has_knife
	if _stowed_equipment.has(1):
		_stowed_equipment[1].get_parent().visible = has_revolver
	if _stowed_equipment.has(3):
		_stowed_equipment[3].get_parent().visible = has_knife


func sync_pose() -> void:
	# Most drivers are already in bone space. Only spine, neck/head and
	# shoulder attachments need a change of origin. Still publish every pose.
	for bone in _local_bones:
		set_bone_pose(bone, _drivers[bone].transform)
	for bone in _offset_bones:
		set_bone_pose(bone, _local_pose(bone, get_bone_parent(bone)))


# Only used between consecutive normal seated driver poses. Descendants inherit
# these transforms from their existing bone hierarchy: no other local pose changes.
func sync_driver_steering() -> void:
	for bone in _steering_bones:
		set_bone_pose(bone, _local_pose(bone, get_bone_parent(bone)))


func _joint(label: String, parent_index: int, driver: Node3D, offset := Vector3.ZERO) -> int:
	var bone := add_bone(label)
	_drivers.append(driver)
	_offsets.append(offset)
	set_bone_parent(bone, parent_index)
	if parent_index >= 0:
		var parent_driver := _drivers[parent_index]
		if driver != parent_driver:
			assert(driver.get_parent() == parent_driver, "Driver hierarchy must match the skeleton.")
			if offset == Vector3.ZERO and _offsets[parent_index] == Vector3.ZERO:
				_local_bones.append(bone)
			else:
				_offset_bones.append(bone)
		var pose := _local_pose(bone, parent_index)
		set_bone_rest(bone, pose)
		set_bone_pose(bone, pose)
	return bone


func _local_pose(bone: int, parent_index: int) -> Transform3D:
	var driver := _drivers[bone]
	var parent_offset := _offsets[parent_index]
	if driver == _drivers[parent_index]:
		return Transform3D(Basis.IDENTITY, _offsets[bone] - parent_offset)
	# Both drivers are already in the same local hierarchy, regardless of outfit scale.
	return driver.transform.translated(-parent_offset).translated_local(_offsets[bone])


func _add_part(part: MeshInstance3D, primary: int, secondary := -1, blend_range := Vector2.ZERO) -> void:
	if not part.visible:
		return
	var surface_mesh := part.mesh
	var bind := global_transform.affine_inverse() * part.global_transform
	var sewn := part.name == &"CoatTorso" or part.name == &"UpperSleeve"
	_add_geometry(surface_mesh, bind, part.material_override, primary, secondary, blend_range,
			-1, 1.0, PackedInt32Array(), sewn)
	_hidden_parts.append(part)


func _add_geometry(mesh: Mesh, bind: Transform3D, material: Material, primary: int,
		secondary: int, blend_range: Vector2, right_secondary := -1, blend_strength := 1.0,
		bone_map := PackedInt32Array(), sewn := false) -> void:
	var slot := _swatches.find(material)
	if slot == -1:
		slot = _swatches.size()
		_swatches.append(material)
	# Round only the cache key to 0.1 mm. Reconstructing a local transform
	# via global coordinates at the edge of the city incurs several microns
	# of roundoff. Keep the actual bind at full precision.
	var grid := Vector3.ONE * .0001
	_fittings.append([mesh.get_instance_id(), bind.origin.snapped(grid),
			bind.basis.x.snapped(grid), bind.basis.y.snapped(grid), bind.basis.z.snapped(grid),
			slot, primary, secondary, blend_range, right_secondary, blend_strength, bone_map, sewn])
	_cuts.append([mesh, bind, slot, primary, secondary, blend_range, right_secondary, blend_strength, bone_map, sewn])


func _assemble() -> ArrayMesh:
	# Key on every contributing mesh, bind, material partition and weight,
	# not outfit names. This includes the bespoke Baranov alterations.
	var pattern := _fittings
	_fittings = []
	if _tailored_shells.has(pattern):
		return _tailored_shells[pattern]
	var buffers: Array[SwatchBuffer] = []
	for swatch in _swatches:
		buffers.append(SwatchBuffer.new())
	for cut in _cuts:
		buffers[cut[2]].stitch(cut[0], cut[1], cut[3], cut[4], cut[5], cut[6], cut[7], cut[8], cut[9])
	var mesh := ArrayMesh.new()
	for buffer in buffers:
		buffer.commit(mesh)
	if _tailored_shells.size() < SHELL_LIMIT:
		_tailored_shells[pattern] = mesh
	return mesh


# One temporary buffer per material, not one GDScript → SurfaceTool call
# per attribute per vertex. Surface batches, topology, joint order and
# weights are independent of the cloth projection. Each actor retains its Skin.
class SwatchBuffer:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	var indices := PackedInt32Array()
	var panels: Array[Vector2i] = []

	func commit(mesh: ArrayMesh) -> void:
		var colors := PackedColorArray()
		colors.resize(vertices.size())
		colors.fill(Color(1.0, 1.0, 1.0, 0.5))
		# Reuse the bind flag: sewn panels have both cloth and seam coordinates.
		for span in panels:
			for i in range(span.x, span.y):
				colors[i] = Color(1.0, 1.0, 1.0, 0.25)
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_TEX_UV] = uv
		arrays[Mesh.ARRAY_TEX_UV2] = uv2
		arrays[Mesh.ARRAY_BONES] = bones
		arrays[Mesh.ARRAY_WEIGHTS] = weights
		arrays[Mesh.ARRAY_INDEX] = indices
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	func stitch(mesh: Mesh, bind: Transform3D, primary: int,
			secondary: int, blend_range: Vector2, right_secondary: int, blend_strength: float,
			bone_map: PackedInt32Array, sewn: bool) -> void:
		var base := vertices.size()
		var arrays := mesh.surface_get_arrays(0)
		var points: PackedVector3Array = bind * arrays[Mesh.ARRAY_VERTEX]
		vertices.append_array(points)
		var source_normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var source_uv = arrays[Mesh.ARRAY_TEX_UV]
		var source_weights = arrays[Mesh.ARRAY_WEIGHTS]
		var source_indices = arrays[Mesh.ARRAY_INDEX]
		var normal_basis := bind.basis.inverse().transposed()
		var joint_ids := PackedInt32Array([primary, maxi(0, secondary), maxi(0, right_secondary), 0])
		var remap := not bone_map.is_empty()
		var has_weights: bool = source_weights != null and not source_weights.is_empty()
		if remap:
			# Hands and authored trousers are already weighted in blocks of four.
			for joint in arrays[Mesh.ARRAY_BONES]:
				bones.append(bone_map[joint])
			weights.append_array(source_weights)
		var authored: bool = source_uv != null and not source_uv.is_empty()
		if sewn and not authored:
			panels.append(Vector2i(base, base + points.size()))
			_cut_panel(arrays[Mesh.ARRAY_VERTEX], points, bind, mesh.get_aabb())
		else:
			if authored:
				uv.append_array(source_uv)
			else:
				uv.resize(base + points.size())
			for point in points:
				uv2.append(Vector2(point.x + point.z * 0.71, point.y + point.z * 0.55))
		for normal in source_normals:
			normals.append((normal_basis * normal).normalized())
		_append_indices(source_indices, base, points.size())
		if remap:
			return
		var rear: float = mesh.get_meta(&"rear_drape", blend_strength)
		for i in points.size():
			var blend := 0.0
			if has_weights:
				blend = source_weights[i * 4 + 1]
			elif blend_range.y > blend_range.x:
				var strength := blend_strength
				if rear != blend_strength:
					strength = lerpf(blend_strength, rear, smoothstep(.08, .21, points[i].z))
				blend = (1.0 - smoothstep(blend_range.x, blend_range.y, points[i].y)) * strength
			var right := blend * smoothstep(-0.09, 0.09, points[i].x) if right_secondary >= 0 else 0.0
			bones.append_array(joint_ids)
			weights.append(1.0 - blend)
			weights.append(blend - right)
			weights.append(right)
			weights.append(0.0)

	# The two cloth panels turn at their side seams. Unroll each half from
	# its centre line in metres, rather than projecting diagonally through
	# the whole body. A fitted sleeve follows its own axis. A gored skirt
	# is cut with Z down and rotated onto the hips. Only run on cache misses.
	func _cut_panel(raw: PackedVector3Array, points: PackedVector3Array,
			bind: Transform3D, bounds: AABB) -> void:
		var centre := bounds.get_center()
		var scale_m := bind.basis.get_scale().abs()
		var skirt := absf(bind.basis.z.normalized().y) > .7
		for i in raw.size():
			var offset := (raw[i] - centre) * scale_m
			var depth := offset.y if skirt else offset.z
			var rise := (bounds.end.z - raw[i].z) * scale_m.z if skirt else (raw[i].y - bounds.position.y) * scale_m.y
			var arc := atan2(offset.x, absf(depth)) * Vector2(offset.x, depth).length()
			uv.append(Vector2(depth, rise))
			uv2.append(Vector2(arc, points[i].y))

	func _append_indices(source_indices: Variant, base: int, count: int) -> void:
		if source_indices == null or source_indices.is_empty():
			for i in count:
				indices.append(base + i)
		else:
			for i in source_indices:
				indices.append(base + i)


func _trouser_leg(side: float, tucked := false) -> ArrayMesh:
	var rings: Array[PackedVector3Array] = []
	var uv := PackedVector2Array()
	for section: Vector4 in TROUSER_SECTIONS:
		if tucked and section.x < -0.565:
			continue
		var ring := PackedVector3Array()
		var taper := lerpf(0.66, 1.0, smoothstep(-0.565, -0.486, section.x)) if tucked else 1.0
		for i in 25:
			var across := float(i) / 24.0
			var angle := TAU * float(i % 24) / 24.0 + (PI if side > 0.0 else 0.0)
			var x := cos(angle)
			var z := sin(angle)
			var crease := pow(absf(z), 14.0) * 0.005
			var drape := sin(section.x * 91.0 + x * 1.5 + side * 0.6)
			var fold := drape * (0.003 * exp(-pow((section.x + 0.79) / 0.058, 2.0))
					+ 0.0025 * exp(-pow((section.x + 0.43) / 0.069, 2.0)))
			ring.append(Vector3(x * (section.y + fold) * taper,
					section.x, section.w + z * (section.z + crease + fold) * taper))
			uv.append(Vector2(across, section.x))
		rings.append(ring)
	var arrays := MeshProfiles.mesh_rings(rings, false, true, false).surface_get_arrays(0)
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	for row in rings.size():
		var first := row * 25
		var last := first + 24
		var common := (normals[first] + normals[last]).normalized()
		normals[first] = common
		normals[last] = common
	uv.append(Vector2(0.5, uv[0].y))
	uv.append(Vector2(0.5, TROUSER_SECTIONS[-1].x))
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uv
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
