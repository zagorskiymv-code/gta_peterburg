extends RefCounted

const Profile = preload("res://scripts/vehicles/vehicle_physics_profile.gd")

var profile: Profile
var running := true
var stalled := false
var automatic := true
var gear := 1
var rpm := 0.0
var throttle := 0.0
var fuel := 0.0
var shift_left := 0.0
var _lug_time := 0.0


func configure(spec: Profile) -> void:
	profile = spec
	fuel = spec.tank_litres
	reset_motion()


func reset_motion() -> void:
	throttle = 0.0
	rpm = profile.idle_rpm if running else 0.0
	shift_left = 0.0
	_lug_time = 0.0
	gear = 1


func toggle(health: float) -> void:
	running = not running and fuel > 0.0 and health > 0.17
	stalled = false


func shift(direction: int) -> void:
	var next := clampi(gear + direction, 0, profile.gear_ratios.size())
	if gear != next:
		gear = next
		shift_left = 0.22


func force(speed: float, pedal: float, health: float, arcade: bool, delta: float, uphill := 0.0) -> float:
	shift_left = maxf(0.0, shift_left - delta)
	throttle = lerpf(throttle, absf(pedal), 1.0 - exp(-profile.throttle_response * delta))
	if running and not arcade and (fuel <= 0.0 or health <= 0.17):
		running = false
		stalled = true
	if not running:
		rpm = move_toward(rpm, 0.0, delta * 650.0)
		return 0.0
	if arcade:
		automatic = true
	if absf(speed) < 0.28 and pedal < -0.02:
		gear = -1
	elif absf(speed) < 0.28 and pedal > 0.02 and gear < 0:
		gear = 1

	var wheel_rpm := absf(speed) * 60.0 / (TAU * profile.drive_radius)
	if automatic and gear > 0 and shift_left <= 0.0:
		var coupled_rpm := wheel_rpm * profile.gear_ratios[gear - 1]
		var uphill_load := clampf(uphill * 7.0, 0.0, 1.0)
		var climb_resistance := profile.mass * 9.81 * (maxf(0.0, uphill) + profile.rolling_resistance)
		var torque_at_wheel := profile.torque_nm * 0.86 * maxf(0.73, throttle) / profile.drive_radius
		if gear < profile.gear_ratios.size() and coupled_rpm > profile.redline_rpm * 0.94:
			if torque_at_wheel * profile.gear_ratios[gear] > climb_resistance * 1.12:
				shift(1)
		elif gear > 1:
			var short_of_torque := climb_resistance > torque_at_wheel * profile.gear_ratios[gear - 1]
			if coupled_rpm < profile.redline_rpm * lerpf(0.21, 0.59, uphill_load) or (short_of_torque and coupled_rpm < profile.redline_rpm * 0.72):
				shift(-1)

	var ratio := profile.reverse_ratio if gear < 0 else (profile.gear_ratios[gear - 1] if gear > 0 else 0.0)
	var wheel_coupled := wheel_rpm * ratio
	var idle := profile.idle_rpm + (profile.redline_rpm - profile.idle_rpm) * throttle * (0.75 if gear == 0 else 0.30)
	var clutch := 1.0 if automatic or gear <= 1 else clampf(wheel_coupled / profile.idle_rpm, 0.18, 1.0)
	var rpm_target := clampf(maxf(idle, wheel_coupled), profile.idle_rpm, profile.redline_rpm * 1.1)
	rpm = lerpf(rpm, rpm_target, 1.0 - exp(-delta * 9.0))
	if not automatic and gear > 1 and throttle > 0.5 and wheel_coupled < profile.idle_rpm * 0.48:
		_lug_time += delta
	else:
		_lug_time = 0.0
	if _lug_time > 1.3:
		running = false
		stalled = true
		return 0.0

	if not arcade:
		fuel = maxf(0.0, fuel - (0.00019 + throttle * rpm / profile.redline_rpm * 0.00115) * delta)
	if shift_left > 0.0 or gear == 0:
		return 0.0
	if absf(pedal) < 0.02:
		return -signf(speed) * minf(absf(speed) * 75.0, ratio * 13.0) if absf(speed) > 0.10 else 0.0

	# A broad single-/twin-cylinder torque curve falls off toward the governor.
	var rev_fraction := rpm / profile.redline_rpm
	var torque_curve := maxf(0.28, 1.0 - 1.7 * pow(rev_fraction - 0.65, 2.0))
	var condition := 1.0 if arcade and profile.full_performance_condition <= 0.0 else profile.performance_condition(health)
	var health_factor := lerpf(0.37, 1.0, condition)
	var shaft_power := minf(profile.power_watts, profile.torque_nm * torque_curve * rpm * TAU / 60.0)
	var force_limit := shaft_power / maxf(absf(speed), 0.8)
	var drive := minf(profile.torque_nm * torque_curve * ratio * 0.86 / profile.drive_radius, force_limit)
	var speed_limit := 1.8 if gear < 0 else profile.top_speed_kmh / 3.6 * lerpf(0.48, 1.0, condition)
	# Near the rated speed the governor leaves enough power to overcome level-road drag.
	var cruise_drag := profile.mass * 9.81 * profile.rolling_resistance + 0.60 * profile.drag_area * speed * speed
	var governor := maxf(0.0, cruise_drag + profile.mass * (speed_limit - absf(speed)) * 1.75)
	return signf(float(gear)) * minf(drive * throttle * health_factor * clutch, governor)
