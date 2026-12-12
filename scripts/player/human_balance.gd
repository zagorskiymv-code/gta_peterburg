extends RefCounted

## Additive balance layer, not a second motion controller. The capsule and floor
## solver own translation; this layer consumes actual world travel after slides.
var velocity := Vector3.ZERO
var direction := Vector3.FORWARD
var inertia := Vector3.ZERO
var catch_step := Vector3.ZERO
var turn := 0.0
var _heading := Vector3.ZERO
var _previous_accel := Vector3.ZERO


func reset() -> void:
	velocity = Vector3.ZERO
	direction = Vector3.FORWARD
	inertia = Vector3.ZERO
	catch_step = Vector3.ZERO
	turn = 0.0
	_heading = Vector3.ZERO
	_previous_accel = Vector3.ZERO


func advance(delta: float, travel: Vector3, orientation: Basis, grounded: bool,
		impulse: Vector3) -> void:
	var next := travel / delta
	# Teleports and remote animation wake-ups aren't collisions.
	if travel.length_squared() > 1.0 or delta > 0.25:
		reset()
		velocity = next
		return
	var previous := velocity.slide(Vector3.UP)
	velocity = next
	var horizontal := next.slide(Vector3.UP)
	var inverse := orientation.transposed()
	var local := inverse * horizontal
	if horizontal.length_squared() > 0.002:
		direction = local.normalized()
	elif catch_step.length_squared() < 0.0001:
		direction = Vector3.FORWARD

	# Includes turns of the parent citizen body with no explicit facing input.
	var yaw_speed := 0.0
	if not _heading.is_zero_approx() and grounded:
		yaw_speed = _heading.signed_angle_to(-orientation.z, Vector3.UP) / delta
	_heading = -orientation.z
	turn = lerpf(turn, clampf(yaw_speed / 5.5, -1.0, 1.0), 1.0 - exp(-delta * 15.0))

	# Two short time constants let the pelvis lead the chest on push-off. A
	# sudden loss of momentum also reaches for support with the leading foot.
	var lost := inverse * (previous - horizontal)
	var accel := (lost / delta).limit_length(12.0) if grounded else Vector3.ZERO
	_previous_accel = _previous_accel.lerp(accel, 1.0 - exp(-delta * 23.0))
	inertia = inertia.lerp(_previous_accel * (1.0 / 12.0), 1.0 - exp(-delta * 12.0))
	catch_step *= exp(-delta * 6.0)
	if grounded and previous.length_squared() > 0.6 and lost.length() > maxf(0.38, delta * 12.0):
		catch_step = lost.limit_length(2.3) * 0.058
	elif grounded and impulse.length_squared() > 0.02:
		catch_step = catch_step.lerp(impulse * 0.14, 1.0 - exp(-delta * 30.0))
