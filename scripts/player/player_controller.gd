extends CharacterBody3D

signal died(reason: StringName)

var is_dead := false
var interior_location := ""
var interior_entrance := Vector3.ZERO

const WALK_SPEED := 1.28
const SPRINT_SPEED := 3.75
const GROUND_ACCELERATION := 5.2
const GROUND_BRAKING := 9.0
const AIR_ACCELERATION := 2.0
const JUMP_SPEED := 4.2
const MAX_STEP_HEIGHT := 0.19
const STEP_MARGIN := 0.005
const MOUSE_SENSITIVITY := 0.0025
const MIN_CAMERA_PITCH := -70.0
const MAX_CAMERA_PITCH := 30.0

@onready var camera_pivot: Node3D = $CameraPivot
@onready var spring_arm: SpringArm3D = $CameraPivot/SpringArm3D

@onready var _pivot_height := camera_pivot.position.y
@onready var _camera_distance := spring_arm.spring_length

@onready var character_visual := $CharacterVisual
@onready var _capsule_radius: float = $CollisionShape3D.shape.radius

var camera_yaw := 0.0
var camera_pitch := 0.0
var camera_pitch_limit := MAX_CAMERA_PITCH
var _interior_camera_clearance := INF
var _step_collision := KinematicCollision3D.new()


func _ready() -> void:
	camera_yaw = rotation.y + camera_pivot.rotation.y
	camera_pitch = camera_pivot.rotation.x
	spring_arm.add_excluded_object(get_rid())
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	if is_dead:
		return
	if event.is_action_pressed(&"ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		camera_yaw = wrapf(camera_yaw - event.screen_relative.x * MOUSE_SENSITIVITY, -PI, PI)
		camera_pitch = clampf(
			camera_pitch - event.screen_relative.y * MOUSE_SENSITIVITY,
			deg_to_rad(MIN_CAMERA_PITCH),
			deg_to_rad(camera_pitch_limit)
		)
		_update_camera_pivot()


func _physics_process(delta: float) -> void:
	if is_dead:
		return
	var move_input := Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_backward")
	var direction := Vector3(move_input.x, 0.0, move_input.y).rotated(Vector3.UP, camera_yaw)
	var sprinting := Input.is_action_pressed(&"sprint")
	var speed := SPRINT_SPEED if sprinting else WALK_SPEED
	var grounded := is_on_floor()
	var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	var target := direction * speed
	var acceleration := GROUND_ACCELERATION
	if target.length_squared() < horizontal.length_squared() or horizontal.dot(target) < 0.0:
		acceleration = GROUND_BRAKING
	if not grounded:
		acceleration = AIR_ACCELERATION
	elif not target.is_zero_approx() and horizontal.length_squared() > 0.8 * 0.8 \
			and horizontal.normalized().dot(target.normalized()) < 0.40:
		# Brake along the old heading before pushing off across it.
		target = Vector3.ZERO
		acceleration = GROUND_BRAKING
	elif horizontal.length_squared() <= 0.8 * 0.8 and not target.is_zero_approx() \
			and (-character_visual.global_basis.z).dot(target.normalized()) < 0.20:
		target = Vector3.ZERO
		acceleration = GROUND_BRAKING
	horizontal = horizontal.move_toward(target, acceleration * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.z

	if not grounded:
		velocity += get_gravity() * delta
	elif Input.is_action_just_pressed(&"jump"):
		velocity.y = JUMP_SPEED

	var start := global_position
	var stepped := grounded and velocity.y <= 0.0 and _try_step_up(horizontal * delta)
	move_and_slide()
	if stepped:
		apply_floor_snap()
	var travel := global_position - start
	var facing := travel.slide(Vector3.UP)
	if facing.length_squared() < pow(0.8 * delta, 2.0) and not direction.is_zero_approx():
		facing = direction
	character_visual.animate(delta, travel, facing,
			is_on_floor(), get_floor_normal() if is_on_floor() else Vector3.UP,
			velocity.y, sprinting, 1.0, true)


func _try_step_up(motion: Vector3) -> bool:
	if motion.length_squared() < 0.0000001:
		return false
	# The edge can cancel horizontal velocity in the previous physics tick.
	# Probe slightly ahead even when the remaining motion is very small.
	var forward := motion.normalized()
	var probe := forward * maxf(motion.length(), 0.035)
	if not test_move(global_transform, probe, _step_collision, STEP_MARGIN):
		return false
	if _step_collision.get_normal().y >= cos(floor_max_angle) or not _step_collision.get_collider() is StaticBody3D \
			or _step_collision.get_collider() is AnimatableBody3D:
		return false
	var rise := Vector3.UP * (MAX_STEP_HEIGHT + STEP_MARGIN)
	if test_move(global_transform, rise, null, STEP_MARGIN):
		return false
	var raised := global_transform.translated(rise)
	if test_move(raised, motion, null, STEP_MARGIN):
		return false

	# Look past the rounded nose of the capsule for the actual tread.
	var nose := global_position + probe + forward * _capsule_radius
	var query := PhysicsRayQueryParameters3D.create(nose + rise, nose - Vector3.UP * STEP_MARGIN, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty() or hit.normal.y < cos(floor_max_angle):
		return false
	var step_height: float = hit.position.y - global_position.y
	if step_height <= STEP_MARGIN or step_height > MAX_STEP_HEIGHT:
		return false
	global_position.y += step_height + STEP_MARGIN
	return true


func set_camera_pitch_limit(degrees: float = MAX_CAMERA_PITCH) -> void:
	camera_pitch_limit = degrees
	camera_pitch = minf(camera_pitch, deg_to_rad(degrees))
	_update_camera_pivot()


func set_interior_camera_clearance(distance: float) -> void:
	if distance == _interior_camera_clearance:
		return
	_interior_camera_clearance = distance
	_update_camera_pivot()


func _update_camera_pivot() -> void:
	var upward_view := smoothstep(deg_to_rad(44.0), deg_to_rad(66.0), camera_pitch)
	camera_pivot.position.y = _pivot_height + 0.66 * upward_view
	spring_arm.spring_length = minf(lerpf(_camera_distance, 0.45, upward_view), _interior_camera_clearance)
	camera_pivot.rotation = Vector3(camera_pitch, camera_yaw - rotation.y, 0.0)



func die(reason: StringName) -> void:
	if is_dead:
		return
	is_dead = true
	velocity = Vector3.ZERO
	died.emit(reason)


func respawn_at(destination: Vector3) -> void:
	global_position = destination
	velocity = Vector3.ZERO
	character_visual.reset_locomotion()
	reset_physics_interpolation()
	is_dead = false


func map_position() -> Vector3:
	return global_position if interior_location.is_empty() else interior_entrance
