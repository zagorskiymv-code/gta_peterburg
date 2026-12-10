extends SceneTree

## godot --headless --path . --fixed-fps 60 --script res://scripts/tools/test_human_footwork.gd

const Player = preload("res://scenes/player/player.tscn")
const Gait = preload("res://scripts/player/hero_animation.gd")
const Foot = preload("res://scripts/player/human_foot_placement.gd")
const Controller = preload("res://scripts/player/player_controller.gd")

var _player: CharacterBody3D
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)


func _floor_box(center: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.position = center
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collider.shape = shape
	body.add_child(collider)
	root.add_child(body)


func _frames(count: int) -> void:
	for frame in count:
		await physics_frame


func _sole_height(ankle: Node3D) -> float:
	return minf(ankle.to_global(Foot.HEEL).y, ankle.to_global(Foot.TOE).y)


func _ankle_width() -> float:
	var visual = _player.character_visual
	var across: Vector3 = visual.global_basis.x
	var span: Vector3 = visual.ankles[1].global_position - visual.ankles[0].global_position
	return span.dot(across.normalized())


func _check_standing_feet() -> void:
	var visual = _player.character_visual
	var right: Vector3 = visual.global_basis.x.normalized()
	var forward: Vector3 = -visual.global_basis.z.normalized()
	_expect(_ankle_width() > 0.145 and _ankle_width() < 0.192, "Standing uses a compact stance")
	for index in 2:
		var boot_forward: Vector3 = -visual.ankles[index].global_basis.z.normalized()
		var outward := -right if index == 0 else right
		var toe_out := rad_to_deg(atan2(boot_forward.dot(outward), boot_forward.dot(forward)))
		_expect(toe_out > 4.0 and toe_out < 14.0, "Each standing boot points slightly outward")
		_expect(absf(rad_to_deg(visual.knees[index].rotation.x)) < 14.0,
				"The standing hero keeps a slight bend in each knee")


func _check_hero_skin() -> void:
	var visual := _player.get_node("CharacterVisual")
	var rig := visual.get_node("HeroSkeleton") as Skeleton3D
	var costume := rig.get_node("TailoredCostume") as MeshInstance3D
	var face := rig.get_node("Portrait/AnatomicalFace") as MeshInstance3D
	var socket: BoneAttachment3D = visual.right_hand_equipment_socket()
	var fingers := rig.find_bone("RightFingers")
	_expect(fingers >= 0 and rig.get_bone_parent(fingers) == socket.bone_idx
			and rig.get_bone_name(socket.bone_idx) == &"RightHand", "Finger curl does not move the weapon socket")
	_expect(costume.skin.get_bind_count() == rig.get_bone_count(), "The costume binds every gameplay and detail joint")
	_expect(face.mesh.get_blend_shape_count() == 1 and face.mesh.blend_shape_mode == Mesh.BLEND_SHAPE_MODE_NORMALIZED,
			"Blinking interpolates the portrait rather than adding absolute head coordinates")
	_expect(not rig.get_node("Portrait/BowlerCrown").visible and not visual.upper_body.get_node("CoatHem").visible,
			"The default hero uses the shirt and uncovered head")
	visual.remove_head()
	_expect(not face.visible and costume.visible, "The portrait follows the existing damage response")
	visual.clear_blood_and_restore_head()
	_expect(face.visible and not rig.get_node("Portrait/BowlerCrown").visible, "Restoring the portrait retains the selected costume")
	for surface in costume.mesh.get_surface_count():
		var arrays := costume.mesh.surface_get_arrays(surface)
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		for i in range(0, weights.size(), 4):
			var total := weights[i] + weights[i + 1] + weights[i + 2] + weights[i + 3]
			if absf(total - 1.0) > 0.001:
				_expect(false, "All costume surfaces use valid normalized skin weights")
				return
			for j in range(i, i + 4):
				if weights[j] > 0.0 and (bones[j] < 0 or bones[j] >= rig.get_bone_count()):
					_expect(false, "Each active skin influence references a valid bone")
					return


func _check_straight_support() -> void:
	var visual = _player.character_visual
	var previous: Vector3 = visual.ankles[0].global_position
	var previous_flat := false
	var accumulated := 0
	var max_slip := 0.0
	var lift := Vector2.ZERO
	var double_support := 0
	var max_contact_width := 0.0
	var min_contact_width := INF
	var max_passing_width := 0.0
	var highest_support := 0.0
	var phase_traveled := 0.0
	var greatest_support_flexion := 0.0
	var previous_phase: float = visual.phase
	var start := _player.position
	for frame in 120:
		await physics_frame
		var point: Vector3 = visual.ankles[0].global_position
		var left := _sole_height(visual.ankles[0])
		var right := _sole_height(visual.ankles[1])
		lift = Vector2(maxf(lift.x, left), maxf(lift.y, right))
		highest_support = maxf(highest_support, minf(left, right))
		var width := _ankle_width()
		if maxf(left, right) < 0.012:
			double_support += 1
			min_contact_width = minf(min_contact_width, width)
			max_contact_width = maxf(max_contact_width, width)
		if maxf(left, right) > 0.07:
			max_passing_width = maxf(max_passing_width, width)
		phase_traveled += fposmod(visual.phase - previous_phase, 1.0)
		previous_phase = visual.phase
		var flat: bool = visual.phase > Gait.WALK_STANCE * 0.26 and visual.phase < Gait.WALK_STANCE * 0.51
		if flat:
			greatest_support_flexion = maxf(greatest_support_flexion, absf(rad_to_deg(visual.knees[0].rotation.x)))
		if flat and previous_flat:
			max_slip = maxf(max_slip, point.distance_to(previous))
			accumulated += 1
		previous_flat = flat
		previous = point
	var step_length := start.distance_to(_player.position) / (phase_traveled * 2.0)
	_expect(accumulated >= 5 and max_slip < 0.003, "Walking support foot stays fixed on level ground")
	_expect(greatest_support_flexion < 21.0, "The support knee extends naturally during midstance")
	_expect(step_length >= 0.58 and step_length <= 0.67, "Walking uses compact steps")
	_expect(minf(lift.x, lift.y) > 0.085, "Each walking boot clears the ground during swing")
	_expect(highest_support < 0.012 and double_support >= 12, "Walking retains its double support periods")
	_expect(min_contact_width > 0.12 and max_contact_width < 0.15, "Walking contacts land on a narrow track")
	_expect(max_passing_width > min_contact_width + 0.010 and max_passing_width < 0.17,
			"The swinging boot clears its partner and returns toward the center before contact")


func _check_running_suspension() -> void:
	var visual = _player.character_visual
	var consecutive := 0
	var flights := 0
	var max_clearance := 0.0
	var highest_hip := -INF
	var lowest_hip := INF
	var maximum_landing_reach := 0.0
	Input.action_press("sprint")
	await _frames(55)
	for frame in 120:
		await physics_frame
		var left := _sole_height(visual.ankles[0])
		var right := _sole_height(visual.ankles[1])
		var clearance := minf(left, right)
		max_clearance = maxf(max_clearance, clearance)
		consecutive = consecutive + 1 if clearance > 0.020 else 0
		if consecutive == 5:
			flights += 1
		var height: float = visual.body.position.y
		highest_hip = maxf(highest_hip, height)
		lowest_hip = minf(lowest_hip, height)
		for index in 2:
			if fposmod(visual.phase + index * 0.5, 1.0) < 0.028:
				var ankle: Node3D = visual.ankles[index]
				maximum_landing_reach = maxf(maximum_landing_reach, -_player.to_local(ankle.global_position).z)
	_expect(flights >= 5 and max_clearance > 0.07, "Running has a sustained flight phase on both steps")
	_expect(highest_hip - lowest_hip > 0.045, "Pelvis rises and compresses through the running cycle")
	_expect(maximum_landing_reach > 0.12 and maximum_landing_reach < 0.32, "Running foot lands close to the pelvis")


func _check_reversal() -> void:
	Input.action_press("sprint")
	await _frames(55)
	var visual = _player.character_visual
	var start := _player.position
	Input.action_release("move_forward")
	Input.action_press("move_backward")
	await _frames(12)
	_expect(_player.position.z < start.z - 0.45, "Reversal first brakes along the incoming path")
	_expect(_player.velocity.z < -1.5, "Velocity is still forward during the braking step")
	var pivot := false
	var both_planted := false
	for frame in 100:
		await physics_frame
		var forward: Vector3 = -visual.global_basis.z
		pivot = pivot or (absf(_player.velocity.z) < 0.15 and absf(forward.x) > 0.4)
		both_planted = both_planted or (visual.ankles[0].global_position.y < 0.125 and visual.ankles[1].global_position.y < 0.125)
	_expect(pivot and both_planted, "Reversal passes through a supported pivot at low speed")
	_expect(_player.velocity.z > Controller.SPRINT_SPEED - 0.08 and visual.global_basis.z.z < -0.98,
			"Player accelerates into the new direction")
	Input.action_release("sprint")
	Input.action_release("move_backward")
	await _frames(75)
	_expect(visual.is_motion_settled(), "Finishing steps settle after the player brakes")
	_check_standing_feet()


func _check_right_angle() -> void:
	_player.respawn_at(Vector3(-5, 0.01, 0))
	await _frames(12)
	Input.action_press("move_forward")
	await _frames(55)
	var start := _player.position
	Input.action_release("move_forward")
	Input.action_press("move_right")
	await _frames(5)
	_expect(absf(_player.position.x - start.x) < 0.02 and _player.position.z < start.z - 0.06,
			"A right-angle turn plants a braking step before moving sideways")
	await _frames(65)
	var forward: Vector3 = -_player.character_visual.global_basis.z
	_expect(_player.velocity.x > Controller.WALK_SPEED - 0.08 and forward.dot(Vector3.RIGHT) > 0.98, "Player faces the new path")
	Input.action_release("move_right")
	await _frames(40)


func _check_stairs() -> void:
	_player.respawn_at(Vector3(5, 0.01, 0))
	await _frames(10)
	Input.action_press("move_forward")
	var max_height := 0.0
	var treads_touched: Dictionary[int, bool] = {}
	var step_floor_frames := 0
	var min_clearance := 0.0
	var visual = _player.character_visual
	for frame in 210:
		await physics_frame
		max_height = maxf(max_height, _player.position.y)
		for foot: Node3D in visual.ankles:
			for z in [-0.168, -0.05, 0.057]:
				var point := foot.to_global(Vector3(0, -0.105, z))
				var query := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 0.25,
						point - Vector3.UP * 0.04, 1)
				var hit := _player.get_world_3d().direct_space_state.intersect_ray(query)
				if not hit.is_empty():
					min_clearance = minf(min_clearance, point.y - hit.position.y)
			var sole := _sole_height(foot)
			var tread := roundi(sole / 0.15)
			var far_edge := -1.0 - 0.4 * tread
			if tread >= 1 and tread <= 3 and foot.global_position.z < far_edge + 0.45 \
					and absf(sole - 0.15 * tread) < 0.018:
				treads_touched[tread] = true
		if _player.position.z < -1.1 and _player.is_on_floor():
			step_floor_frames += 1
	_expect(max_height > 0.43 and _player.position.z < -3.4, "Player climbs three 15 cm treads without jumping")
	_expect(treads_touched.size() >= 2 and step_floor_frames > 40,
			"Feet reach separate treads while the capsule stays grounded")
	_expect(min_clearance > -0.025, "Soles clear the edges of the treads")
	Input.action_release("move_forward")
	Input.action_press("move_backward")
	await _frames(245)
	_expect(_player.position.z > -1.0 and _player.position.y < 0.02 and _player.is_on_floor(), "Player descends the stairs")
	Input.action_release("move_backward")
	_player.respawn_at(Vector3(8, 0.01, 0))
	await _frames(12)
	Input.action_press("move_forward")
	await _frames(110)
	_expect(_player.position.z > -1.4 and _player.position.y < 0.02, "Tall obstacles remain solid")
	Input.action_release("move_forward")


func _run() -> void:
	_floor_box(Vector3(0, -0.5, 0), Vector3(30, 1, 100))
	# Three exposed treads with 40 cm going and 15 cm rise.
	_floor_box(Vector3(5, 0.075, -3.5), Vector3(2, 0.15, 5))
	_floor_box(Vector3(5, 0.15, -3.7), Vector3(2, 0.30, 4.6))
	_floor_box(Vector3(5, 0.225, -3.9), Vector3(2, 0.45, 4.2))
	_floor_box(Vector3(8, 0.30, -1.8), Vector3(2, 0.6, 0.6))
	_player = Player.instantiate() as CharacterBody3D
	root.add_child(_player)
	await _frames(12)
	_check_hero_skin()
	_check_standing_feet()
	Input.action_press("move_forward")
	await _frames(48)
	await _check_straight_support()
	await _check_running_suspension()
	await _check_reversal()
	await _check_right_angle()
	await _check_stairs()
	print("HUMAN FOOTWORK: %d failures" % _failures)
	quit(int(_failures > 0))
