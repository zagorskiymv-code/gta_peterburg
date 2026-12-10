extends RefCounted

enum Mode { ARCADE, REALISTIC, SIMULATION }

const Profile = preload("res://scripts/vehicles/vehicle_physics_profile.gd")
const Suspension = preload("res://scripts/vehicles/vehicle_suspension.gd")
const Damage = preload("res://scripts/vehicles/vehicle_damage.gd")

var planar_velocity := Vector3.ZERO
var yaw_rate := 0.0
var lateral_speed := 0.0
var longitudinal_speed := 0.0
var slip_angle := 0.0
var acceleration := Vector2.ZERO
var steering := 0.0
var rear_lock := 0.0
var loads := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var grips := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var wheel_speeds := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var tire_slip := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var mode := Mode.REALISTIC
var brake_distance := 0.0
var _braking := false
var _yaw_step := 0.0


func reset() -> void:
	planar_velocity = Vector3.ZERO
	yaw_rate = 0.0
	steering = 0.0
	rear_lock = 0.0
	acceleration = Vector2.ZERO
	brake_distance = 0.0
	_braking = false
	refresh(Basis.IDENTITY)


func refresh(basis: Basis) -> void:
	longitudinal_speed = planar_velocity.dot(-basis.z)
	lateral_speed = planar_velocity.dot(basis.x)
	slip_angle = atan2(lateral_speed, maxf(absf(longitudinal_speed), 0.15))


func advance(spec: Profile, road: Suspension, damage: Damage, basis: Basis, delta: float,
		drive_force: float, turn: float, service_brake: bool, handbrake: bool, gravity: float, external_force := Vector3.ZERO) -> float:
	refresh(basis)
	var speed := planar_velocity.length()
	var relative_speed := clampf(speed * 3.6 / spec.top_speed_kmh, 0.0, 1.2)
	var steering_limit := spec.max_steer * lerpf(1.0, 0.59 if mode == Mode.ARCADE else 0.68, relative_speed)
	var steer_target := turn * steering_limit
	if mode == Mode.ARCADE and speed > 2.0:
		steer_target += clampf(-slip_angle * 0.30, -0.16, 0.16)
	steering = move_toward(steering, steer_target, delta * spec.steer_rate)
	var lock_target := 1.0 if handbrake and (speed > 2.8 or (rear_lock > 0.55 and speed > 0.22)) else 0.0
	var rear_surface := (road.surfaces[2].x + road.surfaces[3].x) * 0.5
	var recovery := lerpf(2.5, 6.0, clampf(rear_surface, 0.0, 1.0))
	rear_lock = move_toward(rear_lock, lock_target, delta * (15.0 if lock_target > rear_lock else recovery))

	var brakes := service_brake or handbrake
	if brakes and not _braking:
		brake_distance = 0.0
	_braking = brakes
	var grade := road.normal * (gravity * road.normal.y)
	grade.y = 0.0
	grade += external_force / spec.mass
	var soft_ground := minf(road.surfaces[2].y, road.surfaces[3].y)
	var breakaway := spec.mass * gravity * spec.rolling_resistance * soft_ground * 0.75
	var can_rest := grade.length() < 0.28
	if speed < 0.14 and brakes:
		can_rest = _can_hold_grade(spec, road, damage, basis, service_brake, handbrake, gravity, grade)
	if speed < 0.14 and absf(drive_force) < breakaway and external_force.is_zero_approx() and can_rest:
		planar_velocity = Vector3.ZERO
		yaw_rate = 0.0
		acceleration = acceleration.lerp(Vector2.ZERO, 1.0 - exp(-delta * 9.0))
		wheel_speeds.fill(0.0)
		tire_slip.fill(0.0)
		return 0.0

	var wheel_angle := Vector2(cos(steering), sin(steering))
	var steps := maxi(1, ceili(delta * 120.0))
	var dt := delta / steps
	var pose := basis
	_yaw_step = 0.0
	for index in steps:
		var step_angle := _integrate(spec, road, damage, pose, wheel_angle, drive_force,
				service_brake, handbrake, gravity, grade, dt)
		_yaw_step += step_angle
		pose = Basis(Vector3.UP, step_angle) * pose
	return _yaw_step


func _can_hold_grade(spec: Profile, road: Suspension, damage: Damage, basis: Basis,
		service_brake: bool, handbrake: bool, gravity: float, grade: Vector3) -> bool:
	var required := Vector2(grade.dot(-basis.z), grade.dot(basis.x)) * spec.mass
	if required.is_zero_approx():
		return true
	var weight := spec.mass * gravity * road.normal.y
	if weight <= 0.0:
		return false
	# At rest the brakes oppose gravity, transferring load toward the downhill axle.
	var front_share := clampf(spec.front_weight + required.x * spec.center_height / (weight * spec.wheelbase),
			0.14, 0.84)
	var longitudinal_fraction := absf(required.normalized().x)
	var capacity := 0.0
	for index in 4:
		var front := index < 2
		var share := front_share if front else 1.0 - front_share
		var load := weight * share * 0.5 * road.contacts[index]
		var grip := _contact_grip(spec, damage, index, load, road.surfaces[index].x)
		var brake_limit := _brake_request(spec, front, service_brake, handbrake) * road.surfaces[index].z
		capacity += minf(grip, brake_limit / maxf(longitudinal_fraction, 0.001))
	return required.length() <= capacity


func _contact_grip(spec: Profile, damage: Damage, index: int, load: float, surface_grip: float) -> float:
	var axle_grip := spec.front_grip if index < 2 else spec.rear_grip
	var tyre_condition := damage.wheels[index]
	if spec.full_performance_condition > 0.0:
		tyre_condition = lerpf(tyre_condition, 1.0, spec.performance_condition(damage.engine))
	return load * axle_grip * surface_grip * lerpf(0.56, 1.0, tyre_condition) * (1.13 if mode == Mode.ARCADE else 1.0)


func _brake_request(spec: Profile, front: bool, service_brake: bool, handbrake: bool) -> float:
	var brake_request := spec.mass * spec.brake_deceleration * (0.30 if front else 0.20)
	if not service_brake and handbrake:
		brake_request *= 0.37 if front else 1.8
	return brake_request


func _integrate(spec: Profile, road: Suspension, damage: Damage, basis: Basis, wheel_angle: Vector2,
		drive_force: float, service_brake: bool, handbrake: bool, gravity: float, grade: Vector3, dt: float) -> float:
	var forward := -basis.z
	var right := basis.x
	var local_speed := Vector2(planar_velocity.dot(forward), planar_velocity.dot(right))
	var speed := local_speed.length()
	var weight := spec.mass * gravity * road.normal.y
	var front_load := clampf(weight * spec.front_weight - spec.mass * acceleration.x * spec.center_height / spec.wheelbase,
			weight * 0.14, weight * 0.84)
	var weight_shift := spec.mass * acceleration.y * spec.center_height / spec.track_width
	var total := Vector2.ZERO
	var moment := 0.0
	var braking := service_brake or handbrake
	for index in 4:
		var front := index < 2
		var share := spec.front_weight if front else 1.0 - spec.front_weight
		var z := spec.wheelbase * (-(1.0 - spec.front_weight) if front else spec.front_weight)
		var x := spec.track_width * (0.5 if index % 2 else -0.5)
		var axle_load := front_load if front else weight - front_load
		var load := maxf(axle_load * 0.08, axle_load * 0.5 - signf(x) * weight_shift * share)
		loads[index] = load * road.contacts[index]
		var tire_speed := local_speed + Vector2(yaw_rate * x, yaw_rate * z)
		var wheel_heading := wheel_angle if front else Vector2.RIGHT
		var rolling_speed := tire_speed.dot(Vector2(wheel_heading.x, -wheel_heading.y))
		var sideways_speed := tire_speed.dot(Vector2(wheel_heading.y, wheel_heading.x))
		wheel_speeds[index] = rolling_speed
		var surface := road.surfaces[index]
		var grip := _contact_grip(spec, damage, index, loads[index], surface.x)
		grips[index] = grip

		var lateral_ratio := sideways_speed / maxf(absf(rolling_speed), 1.45)
		var longitudinal := drive_force * 0.5 if not front and not braking else 0.0
		if braking:
			var brake_request := _brake_request(spec, front, service_brake, handbrake)
			longitudinal -= clampf(rolling_speed * spec.mass * 0.23 / dt, -brake_request, brake_request) * surface.z
		var rolling_drag := loads[index] * spec.rolling_resistance * surface.y
		longitudinal -= clampf(rolling_speed * spec.mass * 0.08, -rolling_drag, rolling_drag)

		# Locked rubber slides along its actual contact velocity. Blending the grip recovery
		# makes release continuous without assigning a heading or injecting a yaw moment.
		var lateral := -lateral_ratio * spec.corner_stiffness * grip
		var tire_force := Vector2(longitudinal, lateral).limit_length(grip)
		var low_grip := 1.0 - clampf(surface.x, 0.0, 1.0)
		# Give slippery surfaces more lateral grip without raising their braking limit.
		tire_force.y *= 1.0 + low_grip * 0.55
		if not front and rear_lock > 0.0:
			var locked_velocity := Vector2(rolling_speed, sideways_speed)
			var sliding_grip := grip * lerpf(0.64, 0.44, 1.0 - clampf(surface.x, 0.0, 1.0))
			var sliding := -locked_velocity / maxf(locked_velocity.length(), 0.6) * sliding_grip
			sliding.y *= lerpf(0.93, 0.48, low_grip)
			tire_force = tire_force.lerp(sliding, rear_lock)
		tire_slip[index] = maxf(absf(lateral_ratio), rear_lock if not front else 0.0)
		var force := Vector2(tire_force.x * wheel_heading.x + tire_force.y * wheel_heading.y,
				tire_force.y * wheel_heading.x - tire_force.x * wheel_heading.y)
		total += force
		moment += z * force.y + x * force.x

	var drag := local_speed * (0.60 * spec.drag_area * speed)
	var tire_acceleration := (total - drag) / spec.mass
	acceleration = acceleration.lerp(tire_acceleration, 1.0 - exp(-12.0 * dt))
	planar_velocity += (forward * tire_acceleration.x + right * tire_acceleration.y + grade) * dt
	# Clamp a sign change during braking, but allow gravity to start a slide from rest.
	if braking and speed > 0.00001 and speed < 0.3 and planar_velocity.dot(forward * local_speed.x + right * local_speed.y) <= 0.0:
		planar_velocity = Vector3.ZERO
	yaw_rate += moment / (spec.mass * spec.yaw_radius * spec.yaw_radius) * dt
	var low_speed_damping := 9.0 * (1.0 - smoothstep(0.0, 1.4, speed))
	var assistance := 0.66 if mode == Mode.ARCADE else (0.22 if mode == Mode.REALISTIC else 0.0)
	yaw_rate *= exp(-(low_speed_damping + assistance) * dt)
	return yaw_rate * dt
