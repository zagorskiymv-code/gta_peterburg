extends Skeleton3D

const MeshProfiles = preload("res://scripts/player/character_head.gd")
const Materials = preload("res://scripts/player/character_materials.gd")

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

static var _trouser_meshes: Array[ArrayMesh] = []
static var _tucked_trouser_meshes: Array[ArrayMesh] = []

var _drivers: Array[Node3D] = []
var _offsets: Array[Vector3] = []
var _moving_bones: Array[int] = []
var _mesh_surfaces: Dictionary = {}
var _hidden_parts: Array[MeshInstance3D] = []
var _costume: MeshInstance3D
var _hand_surface := -1
var _hand_bones: Array[int] = []
var _right_hand_equipment: BoneAttachment3D
var _stowed_equipment: Dictionary[int, Node3D] = {}


func build(visual: Node3D, player_costume: bool) -> BoneAttachment3D:
	var root := _joint("Root", -1, visual)
	var hips := _joint("Hips", root, visual.body)
	var spine := _joint("Spine", hips, visual.upper_body, Vector3(0, 0.12, 0))
	var chest := _joint("Chest", spine, visual.upper_body, Vector3(0, 0.31, 0))
	var upper_chest := _joint("UpperChest", chest, visual.upper_body, Vector3(0, 0.44, 0))
	var neck := _joint("Neck", upper_chest, visual.upper_body, Vector3(0, 0.51, -0.012))
	var head_bone := _joint("Head", neck, visual.head)

	for part_name: String in ["CoatTorso", "CoatShoulders", "Waistcoat", "ShirtFront",
			"Cravat", "LeftLapel", "RightLapel", "LeftCollar", "RightCollar"]:
		var part: MeshInstance3D = visual.upper_body.get_node(part_name)
		# The waist and tails follow the hips toward the hem. Lapels and shirt follow the chest.
		var lower := hips if part_name == "CoatTorso" else chest
		_add_part(part, chest, lower, Vector2(0.96, 1.17))

	var thighs: Array[int] = []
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
		var lower_arm := _joint(side + "LowerArm", upper_arm, elbow)
		var hand_part: MeshInstance3D = elbow.get_node("Hand")
		var hand := _joint(side + "Hand", lower_arm, elbow, hand_part.position)
		_hand_bones.append(hand)
		_add_part(arm.get_node("UpperSleeve"), upper_arm, lower_arm)
		for part_name: String in ["Cuff", "ShirtCuff", "Hand", "Thumb"]:
			_add_part(elbow.get_node(part_name), hand if part_name in ["Hand", "Thumb"] else lower_arm)

		var leg: Node3D = visual.legs[i]
		var knee: Node3D = visual.knees[i]
		var ankle: Node3D = visual.ankles[i]
		var thigh := _joint(side + "UpperLeg", hips, leg)
		thighs.append(thigh)
		var shin := _joint(side + "LowerLeg", thigh, knee)
		var foot := _joint(side + "Foot", shin, ankle)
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

	var tails: MeshInstance3D = visual.upper_body.get_node("CoatHem")
	if tails.visible:
		var tails_bind := global_transform.affine_inverse() * tails.global_transform
		tails_bind.basis = tails_bind.basis.scaled_local(Vector3(1.13, 1.0, 1.19))
		_add_geometry(tails.mesh, tails_bind, tails.material_override, hips, thighs[0], Vector2(0.78, 0.94), thighs[1])
		_hidden_parts.append(tails)
	for garment_name: String in ["CoatSkirts", "GoredSkirt"]:
		var garment := visual.body.get_node_or_null(garment_name) as MeshInstance3D
		if garment != null and garment.visible:
			var garment_bind := global_transform.affine_inverse() * garment.global_transform
			_add_geometry(garment.mesh, garment_bind, garment.material_override, hips, thighs[0],
					Vector2(0.26, 0.90), thighs[1], 0.22 if garment_name == "GoredSkirt" else 0.45)
			_hidden_parts.append(garment)
	for part_name: String in ["GatheredApron", "ApronPocket"]:
		var apron := visual.upper_body.get_node_or_null(part_name) as MeshInstance3D
		if apron != null and apron.visible:
			var apron_bind := global_transform.affine_inverse() * apron.global_transform
			_add_geometry(apron.mesh, apron_bind, apron.material_override, chest, thighs[0],
					Vector2(0.68, 0.99), thighs[1], 0.84)
			_hidden_parts.append(apron)

	var hand_skin: Material = visual.elbows[0].get_node("Hand").material_override
	var mesh := ArrayMesh.new()
	for material: Material in _mesh_surfaces:
		var surface: SurfaceTool = _mesh_surfaces[material][0]
		surface.set_material(material)
		if material == hand_skin:
			_hand_surface = mesh.get_surface_count()
		surface.commit(mesh)
	_costume = MeshInstance3D.new()
	_costume.name = "TailoredCostume"
	_costume.mesh = mesh
	_costume.skin = create_skin_from_rest_transforms()
	_costume.skeleton = NodePath("..")
	# Seated and airborne limbs can extend beyond the standing bind pose.
	_costume.custom_aabb = AABB(Vector3(-0.8, -0.25, -1.0), Vector3(1.6, 2.45, 1.75))
	add_child(_costume)
	for part in _hidden_parts:
		part.hide()
	_hidden_parts.clear()
	_mesh_surfaces.clear()
	sync_pose()
	var portrait := BoneAttachment3D.new()
	portrait.name = "Portrait"
	portrait.bone_idx = head_bone
	add_child(portrait)
	for part in visual.head.get_children():
		part.reparent(portrait, false)
	return portrait


func set_hand_material(material: Material) -> void:
	if _hand_surface >= 0:
		_costume.set_surface_override_material(_hand_surface, material)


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
		var attachment := BoneAttachment3D.new()
		attachment.name = "StowedWeapon%d" % slot
		attachment.bone_idx = find_bone("Spine" if back else "Hips")
		add_child(attachment)
		var socket := Node3D.new()
		attachment.add_child(socket)
		if back:
			socket.position = Vector3(-0.08, 0.07, 0.24)
			socket.basis = Basis(Vector3.BACK, -0.40) * Basis(Vector3.RIGHT, 1.37)
		else:
			socket.position = Vector3(0.255 if slot == 1 else -0.215, -0.085, 0.035)
			socket.rotation = Vector3(-1.43, 0, 0)
		_stowed_equipment[slot] = socket
	return _stowed_equipment[slot]


func sync_pose() -> void:
	for bone in _moving_bones:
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
			_moving_bones.append(bone)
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
	_add_geometry(surface_mesh, bind, part.material_override, primary, secondary, blend_range)
	_hidden_parts.append(part)


func _add_geometry(mesh: Mesh, bind: Transform3D, material: Material, primary: int,
		secondary: int, blend_range: Vector2, right_secondary := -1, blend_strength := 1.0) -> void:
	if not _mesh_surfaces.has(material):
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		_mesh_surfaces[material] = [tool, 0]
	var surface: SurfaceTool = _mesh_surfaces[material][0]
	var base: int = _mesh_surfaces[material][1]
	var arrays := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var source_uv = arrays[Mesh.ARRAY_TEX_UV]
	var source_weights = arrays[Mesh.ARRAY_WEIGHTS]
	var source_indices = arrays[Mesh.ARRAY_INDEX]
	var has_uv: bool = source_uv != null and not source_uv.is_empty()
	var joint_ids := PackedInt32Array([primary, maxi(0, secondary), maxi(0, right_secondary), 0])
	var normal_basis := bind.basis.inverse().transposed()
	for i in vertices.size():
		var point := bind * vertices[i]
		var blend := 0.0
		if source_weights != null and not source_weights.is_empty():
			# The authored sleeves already have upper-arm and forearm weights, in that order.
			blend = source_weights[i * 4 + 1]
		elif blend_range.y > blend_range.x:
			blend = (1.0 - smoothstep(blend_range.x, blend_range.y, point.y)) * blend_strength
		var right := blend * smoothstep(-0.09, 0.09, point.x) if right_secondary >= 0 else 0.0
		surface.set_normal((normal_basis * normals[i]).normalized())
		surface.set_uv(source_uv[i] if has_uv else Vector2.ZERO)
		# Store the fabric projection at bind time so the weave follows the garment.
		surface.set_uv2(Vector2(point.x + point.z * 0.71, point.y + point.z * 0.55))
		surface.set_color(Color(1.0, 1.0, 1.0, 0.5))
		surface.set_bones(joint_ids)
		surface.set_weights(PackedFloat32Array([1.0 - blend, blend - right, right, 0.0]))
		surface.add_vertex(point)
	if source_indices == null or source_indices.is_empty():
		for i in vertices.size():
			surface.add_index(base + i)
	else:
		for i in source_indices:
			surface.add_index(base + i)
	_mesh_surfaces[material][1] = base + vertices.size()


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
