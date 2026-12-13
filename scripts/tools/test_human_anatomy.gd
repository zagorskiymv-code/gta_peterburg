extends SceneTree

## Geometry, scene and deformation checks on the production packed scenes.
## godot --headless --path . --fixed-fps 60 --script res://scripts/tools/test_human_anatomy.gd
const Appearance = preload("res://scripts/player/human_appearance.gd")
const Portrait = preload("res://scripts/player/character_head.gd")
const Wardrobe = preload("res://scripts/npc/citizen_wardrobe.gd")
const Citizen = preload("res://scripts/npc/citizen_npc.gd")
const PLAYER := preload("res://scenes/player/player.tscn")
const CITIZEN := preload("res://scenes/npc/citizen_npc.tscn")
const LINEUP := preload("res://scenes/npc/citizen_lineup.tscn")
const BARANOV := preload("res://scenes/npc/baranov.tscn")

var failures := 0
var _checked := 0
var _minimum_rms := INF
var _people := {}
var _meshes := {}
var _builds := {}
var _face_points: Array[PackedVector3Array] = []
var _weight_samples := 0
var _min_stature := INF
var _max_stature := 0.
var _min_lid := INF
var _min_jaw := INF


func _initialize() -> void:
	_run.call_deferred()


func _expect(condition: bool, description: String) -> void:
	_checked += 1
	if not condition:
		failures += 1
		push_error(description)


func _run() -> void:
	_expect(Appearance.Role == Wardrobe.Outfit, "Wardrobe and human casting role keys stay synchronized")
	_verify_player_hands()
	var selected := {}
	var by_build := {}
	for i in range(1, 513):
		for outfit in [Wardrobe.Outfit.WORKER, Wardrobe.Outfit.LADY_IN_DRESS]:
			var person := Appearance.create(0, Color.WHITE, Color.BLACK, i, outfit)
			var same := Appearance.create(0, Color.WHITE, Color.BLACK, i, outfit)
			var fingerprint := _identity(person)
			_expect(fingerprint == _identity(same), "Deterministic identity for role %d seed %d" % [outfit, i])
			_people[fingerprint] = true
			if not by_build.has(person.build_id):
				by_build[person.build_id] = Vector2i(i, outfit)
			if not selected.has(person.face_id):
				selected[person.face_id] = Vector2i(i, outfit)
	_expect(_people.size() > 750 and selected.size() == 32, "Independent pigment, shape and build assignments")
	for key: int in selected:
		var info: Vector2i = selected[key]
		var actor := _actor(info.x, info.y)
		var v := actor.visual
		var returned := _actor(info.x, info.y)
		_expect(_identity(returned.visual.appearance) == _identity(v.appearance), "Respawn retains identity")
		_expect(v.appearance.face_id == key, "Gameplay uses the requested face")
		_expect(v._portrait.mesh == returned.visual._portrait.mesh and v._eyes.mesh == returned.visual._eyes.mesh
				and v._portrait.material_override == returned.visual._portrait.material_override,
				"Respawn shares geometry and skin, not copies")
		var first := v.get_node("HumanoidSkeleton/TailoredCostume") as MeshInstance3D
		var second := returned.visual.get_node("HumanoidSkeleton/TailoredCostume") as MeshInstance3D
		_expect(first.mesh == second.mesh and first.skin != second.skin, "Shared shell, independent skin")
		for slot in first.mesh.get_surface_count():
			_expect(first.get_active_material(slot) != null, "Every skinned surface has a material")
		_verify_portrait(actor)
		_verify_bind(actor)
		actor.free()
		returned.free()
	for id: int in by_build:
		var actor := _actor(by_build[id].x, by_build[id].y)
		var v := actor.visual
		_expect(v.appearance.build_id == id, "Production rig uses intended physique")
		_builds[Vector3(v.arms[1].position.x, v.arms[1].scale.y, v.arms[1].scale.z)] = true
		_verify_bind(actor)
		actor.free()
	_expect(_builds.size() == 8, "Eight actual arm socket/length/girth signatures")
	_expect(_meshes.size() == 32, "32 shared, distinct face meshes")
	_compare_heads()
	var stage := LINEUP.instantiate()
	root.add_child(stage)
	var unique := {}
	for citizen: Citizen in stage.get_node("Lineup").get_children():
		var visual := citizen.visual
		unique[visual._portrait.mesh] = true
		_expect(visual._portrait.mesh in _meshes, "Lineup uses the same atlas as the game")
		_expect(visual.appearance.feminine == (citizen.outfit in [Wardrobe.Outfit.LADY_IN_CAPE,
				Wardrobe.Outfit.LADY_IN_DRESS, Wardrobe.Outfit.TOWNSWOMAN]), "Fitted bodice assignments")
		if citizen.outfit == Wardrobe.Outfit.ELDER:
			_expect(visual.appearance.age >= 65 and visual.appearance.beard, "Age-specific face and hair")
	stage.free()
	var story := BARANOV.instantiate()
	root.add_child(story)
	_expect(story.visual.appearance.face_id == 10 and story.visual.appearance.beard,
			"Baranov's authored profile overrides the merchant cast")
	story.free()
	await process_frame
	print("HUMAN ANATOMY: checks=", _checked, " failures=", failures, " identities=", _people.size(),
			" meshes=", _meshes.size(), " builds=", _builds.size(), " lineup=", unique.size(),
			" min_face_rms_mm=", _minimum_rms * 1000., " min_blink_mm=", _min_lid * 1000.,
			" min_speech_mm=", _min_jaw * 1000., " skin_samples=", _weight_samples,
			" stature_m=", Vector2(_min_stature, _max_stature))
	quit(int(failures > 0))


func _identity(person: Appearance) -> Array:
	return [person.face_id, person.build_id, person.age, person.hair, person.iris, person.skin,
			person.height_scale, person.relative_mass, person.moustache, person.beard]


func _actor(person_seed: int, kind: int) -> Citizen:
	var actor := CITIZEN.instantiate() as Citizen
	actor.outfit = kind as Wardrobe.Outfit
	actor.variation_seed = person_seed
	root.add_child(actor)
	actor.set_physics_process(false)
	return actor


func _verify_eyes(eyes: ArrayMesh) -> void:
	# Both atlas islands must expose a dark pupil on the *outward* optical
	# surface. The discarded alpha hull sampled the blue-sky environment.
	var source := eyes.surface_get_arrays(0)
	var uv: PackedVector2Array = source[Mesh.ARRAY_TEX_UV]
	var normals: PackedVector3Array = source[Mesh.ARRAY_NORMAL]
	var seen := Vector2i.ZERO
	var valid := true
	for i in uv.size():
		var texel := uv[i] * 512.
		valid = valid and not (texel.x > 440. and texel.y > 440.)
		var left := texel.distance_to(Vector2(149., 360.)) < 13.
		var right := texel.distance_to(Vector2(361., 152.)) < 13.
		if left or right:
			valid = valid and normals[i].z < -.96
			seen += Vector2i(int(left), int(right))
	_expect(valid and seen.x > 2 and seen.y > 2, "Both optical centres keep pigment and outward curvature")
	var previous := eyes.surface_get_array_index_len(0)
	for reduced: PackedInt32Array in Portrait.BASE.get_meta("eyes_indices").values():
		_expect(reduced.size() < previous and reduced.size() % 3 == 0, "Cornea index LOD")
		previous = reduced.size()


func _verify_portrait(actor: Citizen) -> void:
	var v := actor.visual
	var skull: ArrayMesh = v._portrait.mesh
	_meshes[skull] = true
	var measurements := skull.get_aabb().size
	_expect(measurements.y > .19 and measurements.y < .243 and measurements.x > .149 and measurements.x < .21,
			"Portrait is anatomical scale in metres, not FBX source units")
	var height: float = v.head.to_global(Vector3.UP * skull.get_aabb().end.y).y
	_min_stature = minf(_min_stature, height)
	_max_stature = maxf(_max_stature, height)
	_expect(height > 1.49 and height < 1.92, "Fitted stature remains comparable to the existing capsule")
	var array := skull.surface_get_arrays(0)
	var points: PackedVector3Array = array[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = array[Mesh.ARRAY_TEX_UV]
	var normals: PackedVector3Array = array[Mesh.ARRAY_NORMAL]
	var valid := points.size() == normals.size() and points.size() == uv.size()
	var tip := Vector3.ZERO
	for i in points.size():
		valid = valid and points[i].is_finite() and uv[i].is_finite() and absf(normals[i].length() - 1.) < .002
		if points[i].z < tip.z:
			tip = points[i]
	_expect(valid and points.size() > 1500, "Finite UV, normalized normals and connected facial detail")
	_expect(absf(tip.x) < .016 and tip.y > .106 and tip.y < .145,
			"Nasal bridge points along local -Z")
	_face_points.append(points)
	var shapes := skull.surface_get_blend_shape_arrays(0)
	_expect(shapes.size() == 2 and skull.blend_shape_mode == Mesh.BLEND_SHAPE_MODE_NORMALIZED,
			"Two absolute blend shapes: lids and articulation")
	var blink: PackedVector3Array = shapes[0][Mesh.ARRAY_VERTEX]
	var speech: PackedVector3Array = shapes[1][Mesh.ARRAY_VERTEX]
	var lid := 0.
	var jaw := 0.
	for i in points.size():
		lid = maxf(lid, points[i].distance_to(blink[i]))
		jaw = maxf(jaw, points[i].distance_to(speech[i]))
	_min_lid = minf(_min_lid, lid)
	_min_jaw = minf(_min_jaw, jaw)
	_expect(lid > .003 and jaw > .003, "Lids and lips actually displace vertices")
	_verify_eyes(v._eyes.mesh)
	var before := _identity(v.appearance)
	for tier in [0,1,2,3,2,1,0]:
		v.set_portrait_lod(tier)
		v.pose_expression(Vector2(.7, .3), .75)
		v._set_blink(v._blink_period - .1)
		_expect(v._portrait.mesh == skull and before == _identity(v.appearance), "No identity swap on LOD")
		_expect((v._portrait.get_blend_shape_value(1) > .6) == (tier < 2)
				and (v._eyes.position.length() > .0005) == (tier < 2), "Motion budget follows LOD")
	v.remove_head()
	v.set_portrait_lod(3)
	_expect(not v._portrait.visible and v._portrait_root.get_node("Neck").visible, "Existing head visibility lifecycle")
	v.clear_blood_and_restore_head()
	v.set_portrait_lod(0)
	_expect(v._portrait.visible, "Head restoration after a LOD switch")
	var levels: Dictionary = Portrait.BASE.get_meta("face_indices")
	var previous := skull.surface_get_array_index_len(0)
	for threshold in levels:
		var ind: PackedInt32Array = levels[threshold]
		_expect(ind.size() < previous and ind.size() % 3 == 0, "Monotonic, complete triangle LOD indices")
		previous = ind.size()


func _verify_bind(actor: Citizen) -> void:
	var v := actor.visual
	var rig := v.get_node("HumanoidSkeleton") as Skeleton3D
	var costume := rig.get_node("TailoredCostume") as MeshInstance3D
	var digits := [rig.find_bone("LeftFingers"), rig.find_bone("RightFingers")]
	_expect(digits[0] >= 0 and digits[1] >= 0 and costume.skin.get_bind_count() == rig.get_bone_count(),
			"Both digit groups included in actor skin")
	var influence := Vector2i.ZERO
	var valid := true
	for surface in costume.mesh.get_surface_count():
		var a := costume.mesh.surface_get_arrays(surface)
		var bones: PackedInt32Array = a[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
		for i in range(0, bones.size(), 4):
			var total := 0.
			_weight_samples += 1
			for j in range(i, i+4):
				total += weights[j]
				if weights[j] > .0001:
					valid = valid and bones[j] >= 0 and bones[j] < rig.get_bone_count()
					if bones[j] == digits[0]:
						influence.x += 1
					if bones[j] == digits[1]:
						influence.y += 1
			valid = valid and absf(1. - total) < .001
	_expect(valid and influence.x > 50 and influence.y > 50, "Normalized influences include both fingers")
	var hand := v.right_hand_equipment_socket()
	var grip := rig.get_bone_global_pose(hand.bone_idx)
	_verify_digits(rig)
	var old := rig.get_bone_global_pose(digits[1])
	rig.set_grip(.67, .68)
	_expect(not old.is_equal_approx(rig.get_bone_global_pose(digits[1]))
			and grip.is_equal_approx(rig.get_bone_global_pose(hand.bone_idx)), "Curl isolates wrist socket")
	v.pose_seated(.12)
	v.pose_cycling(.6)
	v.pose_mounted()
	v.leave_seat()
	v.animate(1./60., Vector3.FORWARD * .02, Vector3.FORWARD, true, Vector3.UP, 0., false)
	for i in 2:
		_expect(v.rein_grip(i).global_position.is_equal_approx(v.elbows[i].get_node("Hand").global_position),
				"Retargeted hand and rein meet after mounted, vehicle and walking transitions")
		_expect(v.ankles[i].global_transform.is_finite() and v.knees[i].global_transform.is_finite(),
				"Retargeted knees and boots remain finite")


func _compare_heads() -> void:
	for i in _face_points.size():
		var a := _face_points[i]
		for j in i:
			var b := _face_points[j]
			var squared := 0.
			for k in a.size():
				squared += a[k].distance_squared_to(b[k])
			_minimum_rms = minf(_minimum_rms, sqrt(squared/a.size()))
	_expect(_minimum_rms > .0008, "Even nearest two casts differ in geometry, not merely pigment")


func _verify_digits(rig: Skeleton3D) -> void:
	var chains := true
	var weighted := {}
	var skin := rig.get_node("TailoredCostume") as MeshInstance3D
	for surface in skin.mesh.get_surface_count():
		var arrays := skin.mesh.surface_get_arrays(surface)
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		for j in weights.size():
			if weights[j] > 0.1:
				weighted[bones[j]] = true
	for side in ["Left", "Right"]:
		for digit in ["Index", "Middle", "Ring", "Pinky", "Thumb"]:
			var parent := rig.find_bone(side + "Fingers")
			for segment in range(1, 4):
				var bone := rig.find_bone(side + digit + str(segment))
				chains = chains and weighted.has(bone) and rig.get_bone_parent(bone) == parent
				parent = bone
	_expect(chains, "Three weighted joints per digit on both hands")


func _verify_player_hands() -> void:
	var actor := PLAYER.instantiate()
	root.add_child(actor)
	var visual = actor.character_visual
	var rig := visual.get_node("HeroSkeleton") as Skeleton3D
	_verify_digits(rig)
	var socket := rig.find_bone("RightHand")
	var palm := rig.find_bone("RightFingers")
	var index := rig.find_bone("RightIndex2")
	var pinky := rig.find_bone("RightPinky2")
	var prop := Marker3D.new()
	visual.right_hand_equipment_socket().add_child(prop)
	prop.rotation.x = 0.27
	var original := prop.transform
	var relaxed := rig.get_bone_pose(palm)
	for slot in [1, 2, 3]:
		visual.weapon_pose = [slot, 1.0, 0.8, 0.0, 0.0, 0.0, false, 0.0]
		visual.animate(1.0 / 60.0, Vector3.ZERO, Vector3.ZERO, true, Vector3.UP, 0.0, false)
		var wrist := rig.get_bone_global_pose(socket)
		visual.pose_held_item(prop)
		_expect(wrist.is_equal_approx(rig.get_bone_global_pose(socket)) and original == prop.transform,
				"Visual grip must leave the attachment unchanged")
		_expect(rig.get_bone_pose(palm).origin.length() > 0.01 and
				rig.get_bone_pose_rotation(index).angle_to(rig.get_bone_pose_rotation(pinky)) > 0.05,
				"Palm follows prop with independent finger flexion")
	visual.weapon_pose = []
	visual.animate(1.0 / 60.0, Vector3.ZERO, Vector3.ZERO, true, Vector3.UP, 0.0, false)
	_expect(rig.get_bone_pose(palm).is_equal_approx(relaxed), "Release restores the resting wrist")
	actor.free()
