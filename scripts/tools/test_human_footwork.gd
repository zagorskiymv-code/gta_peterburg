extends SceneTree

## godot --headless --path . --fixed-fps 60 --script res://scripts/tools/test_human_footwork.gd

const Player = preload("res://scenes/player/player.tscn")
const Gait = preload("res://scripts/player/hero_animation.gd")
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


func _check_straight_support() -> void:
	var visual = _player.character_visual
	var previous: Vector3 = visual.ankles[0].global_position
	var previous_flat := false
	var accumulated := 0
	var max_slip := 0.0
	for frame in 64:
		await physics_frame
		var point: Vector3 = visual.ankles[0].global_position
		var flat: bool = visual.phase > Gait.WALK_STANCE * 0.26 and visual.phase < Gait.WALK_STANCE * 0.51
		if flat and previous_flat:
			max_slip = maxf(max_slip, point.distance_to(previous))
			accumulated += 1
		previous_flat = flat
		previous = point
	_expect(accumulated >= 5 and max_slip < 0.003, "Walking support foot stays fixed on level ground")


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
	_expect(_player.velocity.x > 1.45 and forward.dot(Vector3.RIGHT) > 0.98, "Player faces the new path")
	Input.action_release("move_right")
	await _frames(40)


func _check_stairs() -> void:
	_player.respawn_at(Vector3(5, 0.01, 0))
	await _frames(10)
	Input.action_press("move_forward")
	var max_height := 0.0
	var different_treads := false
	var step_floor_frames := 0
	var min_clearance := 0.0
	var visual = _player.character_visual
	for frame in 165:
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
		var left: float = visual.ankles[0].global_position.y
		var right: float = visual.ankles[1].global_position.y
		var low := minf(left, right) - 0.108
		var high := maxf(left, right) - 0.108
		different_treads = different_treads or (_player.position.z < -1.0 and
				absf(high - low - 0.15) < 0.025 and low > 0.09 and high < 0.56)
		if _player.position.z < -1.1 and _player.is_on_floor():
			step_floor_frames += 1
	_expect(max_height > 0.43 and _player.position.z < -3.4, "Player climbs three 15 cm treads without jumping")
	_expect(different_treads and step_floor_frames > 40, "Feet reach separate treads while the capsule stays grounded")
	_expect(min_clearance > -0.025, "Soles clear the edges of the treads")
	Input.action_release("move_forward")
	Input.action_press("move_backward")
	await _frames(200)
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
	Input.action_press("move_forward")
	await _frames(48)
	await _check_straight_support()
	await _check_reversal()
	await _check_right_angle()
	await _check_stairs()
	print("HUMAN FOOTWORK: %d failures" % _failures)
	quit(int(_failures > 0))
