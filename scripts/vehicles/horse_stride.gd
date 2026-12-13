extends RefCounted

## Distance-driven footfalls. One clock per horse, one persistent contact per hoof.
## Order: left fore, right fore, left hind, right hind. Keep offsets unwrapped:
## the right fore goes from .75 to 1, not backwards through the other three beats.
const WALK := [0.25, 0.75, 0.0, 0.5]
const TROT := [0.5, 1.0, 0.0, 0.5]
const CANTER := [0.25, 0.51, 0.0, 0.25]
const GALLOP := [0.38, 0.55, 0.0, 0.17]

class Step:
	var phase := 0.0
	var planted := true
	var center := Vector3.ZERO
	var carry := Vector3.ZERO
	var heading := 0.0
	var release_heading := 0.0
	var ground := INF
	var probe := false
	var pitch := 0.0
	var lift := 0.0
	var pastern := 0.36
	var rest_center := Vector3.ZERO
	var rest_pitch := 0.0
	var rest_lift := 0.0
	var rest_pastern := 0.0
	var delay := 0.0


var feet: Array[Step] = [Step.new(), Step.new(), Step.new(), Step.new()]
var phase := 0.14
var trot := 0.0
var canter := 0.0
var flight := 0.0
var motion := 0.0
var airborne := 0.0
var moving := false
var settled := false
var _previous := Transform3D.IDENTITY
var _started := false
var _reverse := 0.0
var _blend := 0.0
var _stop := 1.0
var _speed := 0.0
var _advance := 0.0
var _duty := 0.62
var _stride := 1.62
var _yaw := 0.0
var _turn := 0.0
var _drive := 1.0
var _travel := Transform3D.IDENTITY


func advance(pose: Transform3D, dt: float, distance: float, fast: bool, jumping: bool, trotting: bool) -> void:
	dt = maxf(dt, 0.00001)
	var unchanged := _started and pose == _previous
	settled = false
	_travel = pose.affine_inverse() * _previous if _started else Transform3D.IDENTITY
	_previous = pose
	# A mount reparent or respawn can change both the root and its orientation.
	var warp := not _started or _travel.origin.length_squared() > 4.0 or _travel.basis.z.z < 0.5
	if warp:
		_travel = Transform3D.IDENTITY
		_started = true
		moving = false
		motion = 0.0
		_blend = 0.0
		_stop = 1.0
		for foot in feet:
			foot.probe = true
			foot.ground = INF
			foot.planted = true
			foot.carry = Vector3.ZERO
	# The stable turns in place. Moving the shoulders around a turn requires steps
	# even when the controller advances no linear distance.
	_turn = atan2(-_travel.basis.z.x, _travel.basis.z.z)
	var travel := maxf(absf(distance), absf(_turn) * 0.63)
	if _travel.origin.length_squared() < 0.00000001:
		_travel.origin.z = distance # same distance input in an in-place preview
	var was_moving := moving
	moving = travel > dt * 0.025
	var speed := absf(distance) / dt
	airborne = move_toward(airborne, float(jumping), dt * (6.5 if jumping else 9.0))
	_blend = move_toward(_blend, float(moving), dt * (3.4 if moving else 2.9))
	motion = smoothstep(0.0, 1.0, _blend)
	if not moving:
		_stop = 0.0 if was_moving else minf(1.0, _stop + dt)
		if was_moving or warp:
			for i in feet.size():
				var foot := feet[i]
				foot.rest_center = foot.center
				foot.release_heading = foot.heading
				foot.rest_pitch = foot.pitch
				foot.rest_lift = foot.lift
				foot.rest_pastern = foot.pastern
				# Set the free limbs down before squaring up the remaining feet.
				foot.delay = 0.0 if not foot.planted else (0.19 if i == 0 or i == 3 else 0.38)
		trot = move_toward(trot, 0.0, dt * 3.2)
		canter = move_toward(canter, 0.0, dt * 2.75)
		_speed = 0.0
		_yaw = 0.0
		settled = unchanged and _stop >= 0.65 and not jumping and airborne == 0.0
		return
	if not was_moving:
		phase = 0.14
		_reverse = float(distance < 0.0)
		_speed = speed
		_drive = distance / travel
		for foot in feet:
			foot.carry = Vector3.ZERO
	# Actual travel controls both cadence and stance length. The full-speed
	# gallop covers about 6.5 m in .44 s instead of cycling at 3.25 Hz.
	_speed = lerpf(_speed, speed, 1.0 - exp(-dt * 10.0))
	_reverse = move_toward(_reverse, float(distance < 0.0), dt * 6.0)
	var target_trot := 1.0 if trotting else smoothstep(1.86, 2.46, _speed)
	trot = move_toward(trot, target_trot * (1.0 - _reverse), dt * 3.2)
	canter = move_toward(canter, float(fast), dt * 2.75)
	flight = smoothstep(8.0, 12.0, _speed) * canter
	var walk_length := lerpf(0.94, 1.76, smoothstep(0.20, 1.75, _speed))
	var trot_length := clampf(1.69 + 0.26 * _speed, 2.08, 3.21)
	_stride = lerpf(lerpf(walk_length, trot_length, trot), 3.56 + maxf(_speed - 6.0, 0.0) * 0.335, canter)
	_stride = lerpf(_stride, 1.32, _reverse)
	# Pivot on short, alternating steps. A full walking stride rotates the
	# body so far between opposite footfalls that the shoes cross under it.
	var pivot := 1.0 - smoothstep(0.15, 0.85, absf(_drive))
	_stride = lerpf(_stride, 0.51, pivot)
	var support := lerpf(lerpf(0.62, 0.435, trot), lerpf(0.32, 0.202, flight), canter)
	var old_duty := _duty
	_duty = minf(lerpf(support, 0.66, _reverse), 1.32 / (_stride + 0.38 * absf(_yaw)))
	_advance = travel / _stride
	phase = fposmod(phase + _advance, 1.0)
	_drive = lerpf(_drive, distance / travel, 1.0 - exp(-dt * 14.0))
	_yaw = lerpf(_yaw, clampf(_turn / maxf(_advance, 0.001), -1.65, 1.65), 1.0 - exp(-dt * 14.0))
	for i in feet.size():
		var foot := feet[i]
		var beat := lerpf(lerpf(WALK[i], TROT[i], trot), lerpf(CANTER[i], GALLOP[i], flight), canter)
		var time := fposmod(phase - beat, 1.0)
		if was_moving:
			# Preserve the fraction of the current *stroke* when duty changes.
			# Synchronise only unloaded feet. Slowing a loaded foot to catch a
			# new beat otherwise drags it past the end of its reach on braking.
			if foot.planted:
				time = fposmod(foot.phase / old_duty * _duty + _advance, 1.0)
			else:
				var swing := (foot.phase - old_duty) / (1.0 - old_duty)
				var next := lerpf(_duty, 1.0, swing) + _advance
				var error := wrapf(time - next, -0.5, 0.5)
				time = fposmod(next + clampf(error, -_advance * 0.44, _advance * 0.44), 1.0)
		elif time < _duty:
			# Starting in a square stance leaves only half a stroke behind us.
			time = maxf(time, 0.5 * _duty + _advance)
		if not foot.planted and time < _duty and motion < 1.0:
			time = lerpf(0.5 * _duty, time, motion)
		foot.phase = time


func sample(i: int, rest: Vector3) -> Step:
	var foot := feet[i]
	if not moving:
		_settle(foot, rest)
		return foot
	var fore := i < 2
	var was_down := foot.planted
	var t := foot.phase
	var anchor := _travel * foot.center
	if was_down and t < _duty:
		# Turn-in-place after braking: begin breakover before the forefeet
		# can cross, rather than dragging the supporting leg sideways.
		var spread := anchor.x - rest.x
		if spread * (anchor.x - foot.center.x) > 0.0:
			t = maxf(t, _duty * smoothstep(0.14, 0.29, absf(spread)))
			foot.phase = t
	var stance := minf(t / _duty, 1.0)
	var swing := maxf(0.0, (t - _duty) / (1.0 - _duty))
	foot.planted = t < _duty
	var shaft := lerpf(1.0, -1.0, _reverse)
	# Match the velocity of the ground at both ends of swing. The terminal
	# retraction stops the hoof just before touch rather than at mid stance.
	var transfer := smoothstep(0.0, 1.0, swing)
	var progress := t - 0.5 * _duty - transfer
	if not foot.planted:
		# Limit overshoot when the horse lengthens its stride at gallop.
		var ease := swing * (1.0 - swing)
		progress -= 2.7 * ease * ease * (1.0 - 2.0 * swing) * flight
	# When the hind foot overtakes the breaking-over front shoe on the
	# same side, its track passes outside the forefoot rather than through
	# the lifted heel. Pick the lane before touchdown, never while loaded.
	var track := rest
	var passing := maxf(trot, canter) * motion
	track.x += signf(rest.x) * (-0.11 if fore else 0.05) * passing
	track.z += (-0.035 if fore else 0.035) * passing
	var desired := track.rotated(Vector3.UP, -_yaw * progress)
	var dz := progress * _stride * _drive
	desired.x -= 0.5 * _yaw * progress * dz
	desired.z += dz
	if foot.planted:
		if was_down:
			foot.center = anchor
			foot.center.y = 0.0
			foot.heading -= _turn
		else:
			foot.heading = _yaw * 0.5 * _duty
			foot.center = desired
			foot.probe = true
		# A teleport, reversal or a very sharp steering correction can put
		# a previous contact outside the reach of a planted limb.
		foot.center.z = clampf(foot.center.z, rest.z - 0.84, rest.z + 0.84)
		foot.center.x = clampf(foot.center.x, rest.x - 0.40, rest.x + 0.40)
		foot.release_heading = foot.heading
	else:
		foot.heading = lerpf(foot.release_heading, _yaw * 0.5 * _duty, transfer)
		foot.center = desired + foot.carry * (1.0 - transfer)
		if motion < 1.0:
			foot.center = rest.lerp(foot.center, motion)
		foot.center.z = clampf(foot.center.z, rest.z - 0.89, rest.z + 0.89)
	# When the hindquarters pivot in place, lift the free hoof around its
	# opposite instead of sweeping both through the midline on braking.
	if not fore and not foot.planted and absf(_drive) < 0.7:
		var outer := signf(rest.x)
		var pivot := 1.0 - smoothstep(0.15, 0.7, absf(_drive))
		var apex := smoothstep(0.0, 0.22, swing) * (1.0 - smoothstep(0.83, 1.0, swing))
		foot.center.x += outer * maxf(0.0, 0.11 - outer * foot.center.x) * pivot * apex
	# A bend can take a planted forefoot across the new line of travel.
	# Lead the free hind shoe around it, fading the correction in on approach.
	if not fore and passing > 0.0 and not (was_down and foot.planted):
		var gap := foot.center - feet[i - 2].center
		var side := signf(rest.x)
		var approach := 1.0 - smoothstep(0.23, 0.65, absf(gap.z))
		var clearance := 0.16 + 0.04 * smoothstep(0.0, 0.6, absf(_yaw))
		foot.center.x += side * clampf(clearance - side * gap.x, 0.0, 0.22) * approach * passing
	if foot.planted:
		foot.carry = foot.center - desired
	var toe_off := 0.35 if fore else 0.40
	var touch := 0.067 if fore else 0.041
	var flex := sin(PI * (swing + (0.35 if fore else 0.51) * swing * (1.0 - swing)))
	var height := lerpf((0.142 if fore else 0.165) + 0.054 * trot, 0.355 if fore else 0.325, canter)
	foot.lift = flex * flex * lerpf(height, 0.105, _reverse) * motion
	if foot.planted:
		foot.pitch = touch * (1.0 - smoothstep(0.0, 0.15, stance)) - toe_off * smoothstep(0.79, 1.0, stance)
	else:
		foot.pitch = lerpf(-toe_off, touch, smoothstep(0.22, 0.87, swing)) - flex * flex * 0.39
	foot.pitch *= motion * shaft
	# A yielding fetlock loads in the middle of stance and folds back with
	# the lifted hoof. This is a separate articulated pastern, not foot tilt.
	var load := sin(PI * stance)
	foot.pastern = 0.36 + motion * (load * load * (0.19 + trot * 0.08) - flex * flex * 0.63 + foot.pitch * 0.32)
	return foot


func _settle(foot: Step, rest: Vector3) -> void:
	if _stop >= 0.65:
		foot.center = rest
		foot.planted = true
		foot.pitch = 0.0
		foot.lift = 0.0
		foot.pastern = 0.36
		foot.heading = 0.0
		return
	var t := clampf((_stop - foot.delay) / 0.23, 0.0, 1.0)
	var blend := smoothstep(0.0, 1.0, t)
	var lift := sin(PI * t)
	foot.center = foot.rest_center.lerp(rest, blend)
	foot.heading = foot.release_heading * (1.0 - blend)
	foot.pitch = foot.rest_pitch * (1.0 - blend)
	foot.pastern = lerpf(foot.rest_pastern, 0.36, blend)
	foot.lift = foot.rest_lift * (1.0 - blend) + 0.064 * lift * lift * smoothstep(0.01, 0.31, rest.distance_to(foot.rest_center))
	if t > 0.0:
		if not foot.planted and t == 1.0:
			foot.probe = true
		foot.planted = t == 1.0
