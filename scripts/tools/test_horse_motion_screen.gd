extends SceneTree

## godot --headless --fixed-fps 60 --script res://scripts/tools/test_horse_motion_screen.gd
## Production F5 scene, actual E/W/A/D/Shift/Space/S events and Jolt floor contacts.
## No city save, test animation or manual call to the gait solver.

const LEGS := ["LeftFore", "RightFore", "LeftHind", "RightHind"]
const EXTRA := ["LeftScapula", "RightScapula", "LeftHaunch", "RightHaunch",
		"NeckBase", "Poll", "LeftEar", "RightEar", "TailTip"]
const HEEL := Vector3(0.0, -0.087, 0.057)
const TOE := Vector3(0.0, -0.087, -0.096)

var _errors := {}
var _previous := {}
var _animated := {}
var _first := {}
var _hitch_error := 0.0
var _air_ticks := 0
var _paddock: Skeleton3D
var _start_heading: Vector3
var _turned := false
var _hoof_boxes: Array[AABB] = []
var _hoof_triangles: Array[TriangleMesh] = []
var _hoof_faces: Array[PackedVector3Array] = []


func _initialize() -> void:
	_run.call_deferred()


func _expect(ok: bool, reason: String) -> void:
	if not ok and not _errors.has(reason):
		_errors[reason] = true
		push_error(reason)


func _key(code: Key, down: bool) -> void:
	var input := InputEventKey.new()
	input.physical_keycode = code
	input.pressed = down
	Input.parse_input_event(input)
	Input.flush_buffered_events()


func _frames(n: int) -> void:
	for tick in n:
		await physics_frame


func _check_skin(rig: Skeleton3D) -> void:
	var weighted := {}
	for label in ["WeightedBarrel", "WeightedLegs", "WeightedManeAndTail"]:
		var part := rig.get_node(label) as MeshInstance3D
		_expect(part.skin.get_bind_count() == rig.get_bone_count(), label + " bind count")
		var arrays := part.mesh.surface_get_arrays(0)
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		_expect(bones.size() == weights.size() and bones.size() == 4 * vertices.size(), label + " weights")
		for i in vertices.size():
			var total := 0.0
			for j in range(i * 4, i * 4 + 4):
				var b := bones[j]
				_expect(b >= 0 and b < rig.get_bone_count(), label + " invalid bone")
				if weights[j] > 0.0001:
					weighted[rig.get_bone_name(b)] = true
				total += weights[j]
			_expect(vertices[i].is_finite() and absf(total - 1.0) < 0.001, label + " malformed skin")
	var required := EXTRA.duplicate()
	for leg in LEGS:
		required.append(leg + "Fetlock")
		var hoof := rig.find_bone(leg + "Hoof")
		_expect(hoof >= 0 and rig.get_bone_parent(hoof) == rig.find_bone(leg + "Fetlock"), leg + " chain")
		var socket := rig.get_node(leg + "HoofMesh") as BoneAttachment3D
		var shoe := socket.get_node("Hoof") as MeshInstance3D
		var faces: PackedVector3Array = shoe.transform * shoe.mesh.get_faces()
		var mesh := TriangleMesh.new()
		mesh.create_from_faces(faces)
		_hoof_boxes.append(shoe.transform * shoe.mesh.get_aabb())
		_hoof_faces.append(faces)
		_hoof_triangles.append(mesh)
		var edge: PackedVector3Array = shoe.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var has_toe := false
		var has_heel := false
		for vertex in edge:
			var point := shoe.transform * vertex
			has_toe = has_toe or point.distance_to(TOE) < 0.0001
			has_heel = has_heel or point.distance_to(HEEL) < 0.0001
			_expect(point.y >= TOE.y - 0.0001, leg + " mesh extends below the bearing edge")
		_expect(socket.bone_idx == hoof and has_heel and has_toe, leg + " incorrect bearing edge")
	for b in required:
		var index := rig.find_bone(b)
		_expect(index >= 0 and weighted.has(b), b + " missing or unweighted")
		if index >= 0:
			_first[index] = rig.get_bone_pose(index)
	print("HORSE SKIN bones=", rig.get_bone_count(), " weighted=", weighted.size())


func _harness(coach) -> void:
	for side in 2:
		var rein := coach._reins[side] as Node3D
		var shaft := coach._shafts[side] as Node3D
		var grip := coach._coachman.visual.rein_grip(side) as Node3D
		_hitch_error = maxf(_hitch_error, rein.to_global(Vector3.BACK * 0.5).distance_to(grip.global_position))
		_hitch_error = maxf(_hitch_error, rein.to_global(Vector3.FORWARD * 0.5).distance_to(
				coach._horse.bit_attachment(side).global_position))
		_hitch_error = maxf(_hitch_error, shaft.to_global(Vector3.FORWARD * 0.5).distance_to(
				coach._horse.shaft_attachment(side).global_position))


# Check actual moving shells, not distances between leg origins. On the
# extended trot a hind toe can pass through the fore heel on the same side.
func _pierces(a: int, b: int, relative: Transform3D) -> bool:
	var corners := relative * _hoof_faces[a]
	for j in range(0, corners.size(), 3):
		for k in 3:
			var hit := _hoof_triangles[b].intersect_segment(corners[j + k], corners[j + (k + 1) % 3])
			if not hit.is_empty():
				return true
	return false


func _check_clearance(rig: Skeleton3D, label: String, frame: int) -> void:
	var feet: Array[Transform3D] = []
	for i in LEGS.size():
		var foot := rig.get_bone_global_pose(rig.find_bone(LEGS[i] + "Hoof"))
		for j in feet.size():
			if not (foot * _hoof_boxes[i]).intersects(feet[j] * _hoof_boxes[j]):
				continue
			if _pierces(i, j, feet[j].affine_inverse() * foot) or _pierces(j, i, foot.affine_inverse() * feet[j]):
				_expect(false, "Hoof meshes intersect: %s %s/%s tick %d" % [label, LEGS[i], LEGS[j], frame])
		feet.append(foot)


func _sample(mount, rider: Node3D, ticks: int, label: String) -> void:
	var model = mount.horse
	var rig := model._rig as Skeleton3D
	var space := rig.get_world_3d().direct_space_state
	var start: Vector3 = mount.global_position
	var tack := mount.get_node_or_null("RiderTack") as MultiMeshInstance3D
	_expect(not rider or tack and tack.multimesh.instance_count > 0, "Missing rider tack")
	_expect(rider != null or tack == null, "Rider tack retained after dismount")
	var pairs := 0
	var max_slip := 0.0
	var max_ground_error := 0.0
	var max_lift := 0.0
	var contacts := PackedInt32Array()
	for frame in ticks:
		await physics_frame
		_expect(not rider or rider.get_parent() == mount and rider.transform.is_equal_approx(model.saddle_pose()),
				"Hero detached from the moving saddle")
		if tack:
			var strap := tack.get_node("Noseband") as Node3D
			_expect(strap.global_transform.is_equal_approx(model.head.global_transform), "Floating noseband")
		_check_clearance(rig, label, frame)
		# The loose horse pivots in place while the rider follows the street.
		# Its mesh is shared but unlike the mount its angular speed can be
		# large even with no forward motion, bringing opposite feet together.
		_check_clearance(_paddock, "paddock " + label, frame)
		_turned = _turned or _paddock.global_basis.z.dot(_start_heading) < -0.99
		for bone in rig.get_bone_count():
			var pose := rig.get_bone_pose(bone)
			_expect(pose.is_finite() and absf(pose.basis.determinant() - 1.0) < 0.002, "Invalid joint transform")
			if _first.has(bone) and not pose.is_equal_approx(_first[bone]):
				_animated[bone] = true
		if not mount.is_on_floor():
			_air_ticks += 1
			_expect(not model._hoof_support.has(true), "Support still active in flight")
			_previous.clear()
			continue
		var mask := 0
		for i in LEGS.size():
			# Sample the final skeleton, not requested IK positions. Heel and toe
			# exchange weight: compare the same bearing point on adjacent ticks.
			var foot := rig.global_transform * rig.get_bone_global_pose(rig.find_bone(LEGS[i] + "Hoof"))
			var heel := foot * HEEL
			var toe := foot * TOE
			# A ten-micron dead band avoids swapping pivots from float error on a flat sole.
			var on_heel := heel.y <= toe.y + 0.00001
			var contact := heel if on_heel else toe
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
					contact + Vector3.UP * 0.3, contact - Vector3.UP, 1, [mount.get_rid()]))
			_expect(not hit.is_empty(), "Missing road under " + label)
			if hit.is_empty():
				continue
			var gap: float = contact.y - hit.position.y
			max_lift = maxf(max_lift, gap)
			_expect(gap > -0.009, "Sole below pavement: " + label)
			if not model._hoof_support[i]:
				_previous.erase(i)
				continue
			mask |= 1 << i
			max_ground_error = maxf(max_ground_error, absf(gap))
			if _previous.has(i) and _previous[i].heel == on_heel:
				var travel: Vector3 = contact - _previous[i].point
				max_slip = maxf(max_slip, travel.slide(Vector3.UP).length())
				pairs += 1
			_previous[i] = {"heel": on_heel, "point": contact}
		if contacts.is_empty() or contacts[-1] != mask:
			contacts.append(mask)
	var moved: float = mount.global_position.distance_to(start)
	print("HORSE ", label, " distance=", moved, " speed=", mount._speed, " pairs=", pairs,
			" slip_mm=", max_slip * 1000.0, " gap_mm=", max_ground_error * 1000.0,
			" lift_mm=", max_lift * 1000.0, " supports=", contacts)
	_expect(max_ground_error < 0.010, "Support above pavement: " + label)
	_expect(max_slip < 0.010, "Sliding planted hoof: " + label)
	if label == "released_walk":
		_expect(absf(moved - 1.15 * ticks / 60.0) < 0.02, "Released horse failed to walk")
		_expect(contacts.has(7) and contacts.has(11) and contacts.has(13) and contacts.has(14),
				"Missing four-beat walk supports")
	if label in ["trot", "gallop"]:
		_expect(pairs >= 20 and max_lift > 0.10, label + " contact / lift")
		_expect(absf(moved * 60.0 / ticks - mount._speed) < 0.02, label + " obstructed")
		# Bits are LF=1, RF=2, LH=4, RH=8, zero means suspension.
		if label == "trot":
			for m in contacts:
				_expect(m in [0, 9, 6], "Incorrect steady trot contact")
			_expect(contacts.has(9) and contacts.has(6), "Missing diagonal trot beats")
		else:
			_expect(contacts.has(0) and contacts.has(1) and contacts.has(2)
					and contacts.has(4) and contacts.has(8), "Missing gallop beats or suspension")


func _run() -> void:
	seed(1899)
	var scene := load(ProjectSettings.get_setting("application/run/world_scene")) as PackedScene
	var world := scene.instantiate()
	world.set_meta(&"performance_benchmark", true)
	root.add_child(world)
	current_scene = world
	var stable := world.get_node("PalaceStables") as Node3D
	_paddock = stable.get_node("Horse05/HorseVisual/HorseSkeleton")
	_start_heading = _paddock.global_basis.z
	var riding := world.get_node("DistrictRiding")
	var player := world.get_node("PlayerSpawn/Player") as CharacterBody3D
	var fleet := world.get_node("DistrictTraffic/CarriageFleet").get_children()
	_expect(fleet.size() == 4 and get_nodes_in_group(&"street_citizens").size() >= 96, "Incomplete city")
	var leader := fleet[0] as Node3D
	player.global_position = leader.to_global(Vector3(3.5, 0.1, 1.0))
	var previous := leader.global_position
	for frame in 75:
		await physics_frame
		for agent in fleet:
			_harness(agent.get_node("HorseCarriage"))
	print("HORSE reins and shafts mm=", _hitch_error * 1000.0)
	_expect(_hitch_error < 0.0002 and previous.distance_to(leader.global_position) > 0.25, "Loose moving harness")
	var stall := stable.get_node("Horse04") as Node3D
	player.global_position = stable.to_global(Vector3(stall.position.x, 0.075, -0.41))
	await _frames(15)
	_key(KEY_E, true)
	await _frames(2)
	_key(KEY_E, false)
	await _frames(14)
	var mount = riding.mounted_transport()
	if not is_instance_valid(mount) or mount.bicycle:
		push_error("Failed to mount horse from aisle")
		quit(1)
		return
	# One setup placement on Main Street, facing the graded Nevsky approach. From here
	# only the real input controller moves or turns the horse.
	mount.global_transform = Transform3D(Basis.IDENTITY, Vector3(0.3, 0.10, 28))
	mount.reset_physics_interpolation()
	await _frames(14)
	var rider := player.character_visual as Node3D
	_check_skin(mount.horse._rig)
	_key(KEY_W, true)
	await _sample(mount, rider, 48, "start")
	_expect(is_equal_approx(mount._speed, 4.6), "Normal mounted speed changed")
	await _sample(mount, rider, 72, "trot")
	_key(KEY_SHIFT, true)
	await _sample(mount, rider, 100, "acceleration")
	_expect(is_equal_approx(mount._speed, 14.8), "Sprint speed changed")
	await _sample(mount, rider, 55, "gallop")
	var heading: float = mount.rotation.y
	_key(KEY_A, true)
	await _sample(mount, rider, 10, "turn_left")
	_key(KEY_A, false)
	_expect(absf(angle_difference(heading, mount.rotation.y)) > 0.20, "Cannot turn")
	_key(KEY_D, true)
	await _sample(mount, rider, 10, "turn_right")
	_key(KEY_D, false)
	_expect(absf(angle_difference(heading, mount.rotation.y)) < 0.02, "Return turn failed")
	_key(KEY_SPACE, true)
	await _sample(mount, rider, 2, "takeoff")
	_key(KEY_SPACE, false)
	await _sample(mount, rider, 74, "jump")
	_expect(_air_ticks > 20 and mount.is_on_floor(), "Jump or landing failed")
	_key(KEY_SHIFT, false)
	_key(KEY_W, false)
	await _sample(mount, rider, 141, "brake")
	_expect(is_zero_approx(mount._speed) and not mount.horse._hoof_support.has(false), "Stance after braking")
	_key(KEY_S, true)
	await _sample(mount, rider, 65, "reverse")
	_expect(is_equal_approx(mount._speed, -2.6), "Reverse speed changed")
	_key(KEY_S, false)
	await _sample(mount, rider, 64, "stop")
	_expect(_animated.size() == _first.size(), "Static extra joints")
	_key(KEY_E, true)
	await _frames(2)
	_key(KEY_E, false)
	await _frames(10)
	_expect(riding.mounted_transport() == null and player.is_physics_processing(), "Dismount failed")
	_previous.clear()
	await _frames(110)
	await _sample(mount, null, 118, "released_walk")
	_expect(_turned, "Did not exercise a complete stable pivot")
	print("HORSE MOTION: %d failures" % _errors.size())
	quit(int(not _errors.is_empty()))
