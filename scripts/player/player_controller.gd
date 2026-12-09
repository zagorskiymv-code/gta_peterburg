extends CharacterBody3D

signal died(reason: StringName)

var is_dead := false
var interior_location := ""
var interior_entrance := Vector3.ZERO

const WALK_SPEED := 1.55
const SPRINT_SPEED := 4.35
const GROUND_ACCELERATION := 5.2
const GROUND_BRAKING := 9.0
const AIR_ACCELERATION := 2.0
const JUMP_SPEED := 4.2
const MOUSE_SENSITIVITY := 0.0025
const MIN_CAMERA_PITCH := -70.0
const MAX_CAMERA_PITCH := 30.0

@onready var camera_pivot: Node3D = $CameraPivot
@onready var spring_arm: SpringArm3D = $CameraPivot/SpringArm3D

@onready var _pivot_height := camera_pivot.position.y
@onready var _camera_distance := spring_arm.spring_length

@onready var character_visual := $CharacterVisual

var camera_yaw := 0.0
var camera_pitch := 0.0
var camera_pitch_limit := MAX_CAMERA_PITCH
var _interior_camera_clearance := INF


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
	horizontal = horizontal.move_toward(target, acceleration * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.z

	if not grounded:
		velocity += get_gravity() * delta
	elif Input.is_action_just_pressed(&"jump"):
		velocity.y = JUMP_SPEED

	move_and_slide()
	var travel := get_position_delta()
	var facing := Vector3(travel.x, 0.0, travel.z) if travel.length_squared() > 0.000004 else direction
	character_visual.animate(delta, travel, facing,
			is_on_floor(), get_floor_normal() if is_on_floor() else Vector3.UP, velocity.y, sprinting)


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
