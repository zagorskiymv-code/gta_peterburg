extends CharacterBody3D

const Citizen = preload("res://scripts/npc/citizen_npc.gd")
const Model = preload("res://scripts/vehicles/victoria_model.gd")
const Atmosphere = preload("res://scripts/world/district_atmosphere.gd")
const AudioLibrary = preload("res://scripts/audio/audio_library.gd")
const Profile = preload("res://scripts/vehicles/vehicle_physics_profile.gd")
const BridgeWheels = preload("res://scripts/vehicles/bridge_wheel_support.gd")
const Dynamics = preload("res://scripts/vehicles/vehicle_dynamics.gd")
const Suspension = preload("res://scripts/vehicles/vehicle_suspension.gd")
const Powertrain = preload("res://scripts/vehicles/vehicle_powertrain.gd")
const Damage = preload("res://scripts/vehicles/vehicle_damage.gd")
const Sound = preload("res://scripts/vehicles/vehicle_audio.gd")
const Effects = preload("res://scripts/vehicles/vehicle_effects.gd")
const Surface = preload("res://scripts/vehicles/vehicle_surface.gd")
const STOCK_PROFILE = preload("res://resources/vehicles/benz_victoria.tres")

const MAX_STEP_HEIGHT := 0.37
const MAX_COVERED_SEAM_HEIGHT := 0.10
const STEP_CLEARANCE := 0.008
const BRIDGE_JUMP_MIN_SPEED := 5.0
const BRIDGE_JUMP_BEFORE_CREST := 0.85

signal driver_died(reason: StringName)

@export var display_name := "Benz Victoria"
@export var profile: Profile = STOCK_PROFILE
var top_speed_kmh: float:
	get: return profile.top_speed_kmh
@export var paint := Model.Paint.BURGUNDY

@onready var model: Model = $Model
@onready var footprint: CollisionShape3D = $CollisionShape3D

var has_driver := false
var drive_speed := 0.0
var road_speed_kmh := 0.0
var steering := 0.0
var _throttle := 0.0
var _turn := 0.0
var wheels_locked := false
var _handbrake := false
var _service_brake := false
var _bridge_wheels := BridgeWheels.new()
var dynamics := Dynamics.new()
var suspension := Suspension.new()
var engine := Powertrain.new()
var damage := Damage.new()
var wetness := 0.0
var parking_brake := false
var _vertical_speed := 0.0
var _push := Vector3.ZERO
var _sound: Sound
var _last_audio_suspension := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var _effects: Effects
var _atmosphere: Atmosphere
var _turn_probe := PhysicsShapeQueryParameters3D.new()
var _step_contact := KinematicCollision3D.new()
var _bumper_probe := PhysicsRayQueryParameters3D.new()
var _bumper_outline := PackedVector2Array()
var _obstacle_normal := Vector3.ZERO


func _ready() -> void:
	add_to_group(&"player_drivable")
	model.set_paint(paint)
	engine.configure(profile)
	suspension.configure(get_rid())
	_bridge_wheels.configure(footprint)
	_atmosphere = get_tree().get_first_node_in_group(&"district_atmosphere") as Atmosphere
	var controller := get_tree().get_first_node_in_group(&"district_driving")
	if controller:
		dynamics.mode = controller.driving_mode
	_turn_probe.shape = footprint.shape
	_turn_probe.collision_mask = collision_mask
	_turn_probe.exclude = [get_rid()]
	_bumper_probe.collision_mask = 1
	_bumper_probe.exclude = _turn_probe.exclude
	var hull := footprint.shape as ConvexPolygonShape3D
	if hull:
		var projected := PackedVector2Array()
		for point in hull.points:
			projected.append(Vector2(point.x, point.z))
		_bumper_outline = Geometry2D.convex_hull(projected)


func set_driver_occupied(occupied: bool) -> void:
	has_driver = occupied
	if occupied and not _sound:
		_sound = Sound.new()
		_sound.engine_family = "racer" if profile == preload("res://resources/vehicles/racer_1899.tres") else "victoria"
		_sound.position = Vector3(0, 0.55, model.front_axle() * 0.70)
		add_child(_sound)
	if occupied and not _effects and DisplayServer.get_name() != "headless":
		_effects = Effects.new()
		add_child(_effects)
	# The existing water volumes monitor layer 2. Only a player-occupied car reports a death.
	set_deferred("collision_layer", 11 if occupied else 9)


func die(reason: StringName) -> void:
	if has_driver:
		driver_died.emit(reason)


func set_drive_input(throttle: float, turn: float, handbrake: bool, service_brake := false) -> void:
	_throttle = clampf(throttle, -1.0, 1.0)
	_turn = clampf(turn, -1.0, 1.0)
	_handbrake = handbrake
	_service_brake = service_brake


func driver_seat() -> Vector3:
	return model.transform * model.driver_seat()


func set_paint(choice: Model.Paint) -> void:
	paint = choice
	model.set_paint(paint)


func reset_drive(pose: Transform3D) -> void:
	_bridge_wheels.reset(model)
	global_transform = pose
	reset_physics_interpolation()
	road_speed_kmh = 0.0
	drive_speed = 0.0
	steering = 0.0
	wheels_locked = false
	dynamics.reset()
	suspension.reset()
	engine.reset_motion()
	_vertical_speed = 0.0
	parking_brake = false
	velocity = Vector3.ZERO
	set_drive_input(0.0, 0.0, false)
	model.set_brake_lights(false)
	model.animate_running_gear(0.0, 0.0)


func push(direction: Vector3) -> void:
	_push = direction


func horn() -> void:
	if _sound:
		_sound.horn()


func toggle_headlights() -> bool:
	model.set_headlights(not model.headlights_on)
	return model.headlights_on


func service_vehicle(refuel: bool, repair: bool) -> void:
	if refuel:
		engine.fuel = profile.tank_litres
	if repair:
		damage.repair()


func handbrake_engaged() -> bool:
	return _handbrake or parking_brake


func _physics_process(delta: float) -> void:
	var start := global_position
	var previous_motion := dynamics.planar_velocity
	var gravity := get_gravity()
	var on_floor := is_on_floor()
	var push_force := _push * 320.0 if on_floor and previous_motion.length() < 1.05 else Vector3.ZERO
	_push = Vector3.ZERO
	wetness = _atmosphere.surface_wetness() if is_instance_valid(_atmosphere) else 0.0
	suspension.sample(self, profile, model.front_axle(), model.rear_axle(), wetness, delta, _bridge_wheels.grade)
	_bridge_wheels.update(self, model, suspension)
	_turn_probe.shape = footprint.shape
	wetness = maxf(wetness, suspension.local_wetness)
	var handbrake := handbrake_engaged()
	var service_brake := _service_brake or (_throttle * drive_speed < -0.16 and absf(drive_speed) > 0.28)
	model.set_brake_lights(service_brake or (_handbrake and absf(drive_speed) > 0.10))
	var pedal := 0.0 if handbrake or service_brake else _throttle
	var uphill := suspension.normal.dot(global_basis.z) * signf(pedal)
	var drive_force := engine.force(drive_speed, pedal, damage.engine, dynamics.mode == Dynamics.Mode.ARCADE, delta, uphill)
	var turn := dynamics.advance(profile, suspension, damage, global_basis, delta, drive_force, _turn,
			service_brake, handbrake, gravity.length(), push_force)
	if absf(turn) > 0.00001 and not _turn_on_road(turn):
		dynamics.yaw_rate *= 0.32

	var motion := (previous_motion + dynamics.planar_velocity) * 0.5
	var launch_speed := _bridge_launch_speed(motion, delta) if on_floor else 0.0
	if on_floor:
		_vertical_speed = launch_speed if launch_speed > 0.0 else -0.7
	else:
		_vertical_speed += gravity.y * delta
	var stepped := on_floor and launch_speed == 0.0 and _try_step(motion * delta)
	if on_floor and not stepped and motion.length_squared() < 0.75 and not _obstacle_normal.is_zero_approx():
		# Hold a slow contact at the collision margin while preserving tangential movement.
		var inward := minf(0.0, dynamics.planar_velocity.dot(_obstacle_normal))
		dynamics.planar_velocity -= inward * _obstacle_normal
		motion -= minf(0.0, motion.dot(_obstacle_normal)) * _obstacle_normal
	velocity = (Vector3.ZERO if stepped else motion) + Vector3.UP * _vertical_speed
	move_and_slide()
	_resolve_impacts(motion, delta)
	if is_on_floor():
		if not on_floor:
			damage.impact(maxf(0.0, -_vertical_speed - 2.4), Vector2.ZERO, profile.durability)
		_vertical_speed = 0.0
	elif is_on_ceiling():
		_vertical_speed = minf(0.0, _vertical_speed)

	dynamics.refresh(global_basis)
	drive_speed = dynamics.longitudinal_speed
	steering = dynamics.steering
	wheels_locked = handbrake and dynamics.rear_lock > 0.55 and dynamics.planar_velocity.length() > 0.18
	var displacement := global_position - start
	if handbrake or service_brake:
		dynamics.brake_distance += displacement.slide(Vector3.UP).length()
	road_speed_kmh = displacement.slide(Vector3.UP).length() * 3.6 / delta
	suspension.update_body(profile, dynamics.acceleration, road_speed_kmh / 3.6, delta)
	model.animate_suspension(suspension.attitude, suspension.offsets, damage.wheels)
	_bridge_wheels.pose_wheels(model)
	model.animate_wheels(dynamics.wheel_speeds, steering, dynamics.rear_lock, delta)
	damage.impact_pulse = move_toward(damage.impact_pulse, 0.0, delta * 2.5)
	var speed := dynamics.planar_velocity.length()
	if _effects:
		_effects.update_effects(suspension, dynamics, damage, wetness, speed, engine.running, engine.throttle)
	if _sound:
		var tire_slip := 0.0
		var wheel_speed := 0.0
		var tire_support := 0.0
		var road_kind := suspension.kinds[2]
		var strongest_contact := 0.0
		for index in 4:
			var contact := suspension.contacts[index]
			tire_support += contact
			wheel_speed += absf(dynamics.wheel_speeds[index]) * contact
			tire_slip = maxf(tire_slip, dynamics.tire_slip[index] * contact)
			var wheel_load := dynamics.loads[index] * contact
			if wheel_load > strongest_contact:
				strongest_contact = wheel_load
				road_kind = suspension.kinds[index]
			var rebound := suspension.offsets[index] - _last_audio_suspension[index]
			if contact > 0.55 and rebound > delta * 1.8 and speed > 1.2:
				_sound.impact(suspension.points[index], speed * 0.42, &"cobble")
			_last_audio_suspension[index] = suspension.offsets[index]
		if dynamics.mode == Dynamics.Mode.ARCADE:
			wheel_speed = speed * tire_support
		_sound.update_audio(engine, wheel_speed / maxf(tire_support, 1.0),
				suspension.vibration, tire_slip, handbrake or service_brake, damage.engine,
				road_kind, suspension.local_wetness, delta)
	if has_driver and dynamics.mode != Dynamics.Mode.ARCADE:
		for index in 4:
			damage.wear(index, dynamics.tire_slip[index], absf(drive_speed), delta)


func _bridge_launch_speed(motion: Vector3, delta: float) -> float:
	var deck := suspension.bridge_deck
	if not is_instance_valid(deck) or motion.dot(-global_basis.z) < BRIDGE_JUMP_MIN_SPEED:
		return 0.0
	var local_motion := deck.global_basis.inverse() * motion
	var crossing_speed := absf(local_motion.x)
	if crossing_speed < BRIDGE_JUMP_MIN_SPEED:
		return 0.0
	var direction := signf(local_motion.x)
	var crest := float(deck.get_meta(&"bridge_crest_x"))
	var distance_to_launch := (crest - deck.to_local(global_position).x) * direction - BRIDGE_JUMP_BEFORE_CREST
	if distance_to_launch < 0.0 or distance_to_launch > crossing_speed * delta:
		return 0.0
	return clampf(crossing_speed * 0.25, 1.65, 3.2)


func _resolve_impacts(motion: Vector3, delta: float) -> void:
	for index in get_slide_collision_count():
		var hit := get_slide_collision(index)
		var normal := hit.get_normal()
		if absf(normal.y) > 0.62:
			continue
		normal = normal.slide(Vector3.UP).normalized()
		var relative := motion - hit.get_collider_velocity().slide(Vector3.UP)
		var closing := maxf(0.0, -relative.dot(normal))
		if closing < 0.04:
			continue
		var citizen := hit.get_collider() as Citizen
		if citizen and has_driver and closing > 0.35:
			citizen.fall_after_vehicle_impact(motion.normalized())
		var inward := minf(0.0, dynamics.planar_velocity.dot(normal))
		var impulse := normal * (-inward + maxf(0.0, closing - 2.0) * 0.09)
		dynamics.planar_velocity += impulse
		var arm := (hit.get_position() - global_position).slide(Vector3.UP)
		dynamics.yaw_rate += clampf(arm.cross(impulse).y / pow(profile.yaw_radius, 2.0), -1.5, 1.5) * 0.26
		if closing > 2.0:
			if _sound:
				_sound.impact(hit.get_position(), closing, AudioLibrary.material_at(hit.get_collider(), 0.0))
			var side := Vector2(normal.dot(global_basis.z), -normal.dot(global_basis.x))
			damage.impact(closing, side, profile.durability)
		elif motion.length_squared() < delta:
			dynamics.yaw_rate *= 0.75


func _try_step(motion: Vector3) -> bool:
	_obstacle_normal = Vector3.ZERO
	if motion.length_squared() < 0.0000001:
		return false
	# A sub-centimetre integration step can end inside the contact margin at a curb.
	var reach := motion.normalized() * maxf(motion.length(), 0.085)
	if not test_move(global_transform, reach, _step_contact, safe_margin, false, 6):
		return false
	# On a diagonal approach the tyre can touch road, kerb and paving together.
	var normal := Vector3.ZERO
	for index in _step_contact.get_collision_count():
		var candidate := _step_contact.get_normal(index)
		if candidate.dot(up_direction) >= cos(floor_max_angle):
			continue
		if not _step_contact.get_collider(index) is StaticBody3D:
			return false
		if candidate.dot(reach) < normal.dot(reach):
			normal = candidate
	if normal.is_zero_approx():
		return false
	# Open curbs use the existing margin probe; a low covered seam should not
	# gain any extra travel from that probe.
	if _step_to(global_transform.translated(reach), reach - motion):
		return true
	# A wall reaches bumper height. A tessellated road seam may register as a
	# vertical sweep contact below the bumper and must stay traversable.
	if _bumper_blocked(reach.normalized()):
		_obstacle_normal = normal.slide(Vector3.UP).normalized()
	return false


func _bumper_blocked(direction: Vector3) -> bool:
	var hull := footprint.shape as BoxShape3D
	var local_direction := global_basis.transposed() * direction
	var edge := 0.0
	if hull:
		var half := hull.size * 0.5
		edge = minf(half.x / maxf(absf(local_direction.x), 0.001), half.z / maxf(absf(local_direction.z), 0.001))
	else:
		var end := Vector2(local_direction.x, local_direction.z) * 5.0
		for index in range(_bumper_outline.size() - 1):
			var hit: Variant = Geometry2D.segment_intersects_segment(Vector2.ZERO, end,
					_bumper_outline[index], _bumper_outline[index + 1])
			if hit != null:
				edge = (hit as Vector2).length()
				break
		if edge <= 0.0:
			return false
	var offset := footprint.position
	offset.y = 0.38
	_bumper_probe.from = to_global(offset)
	_bumper_probe.to = _bumper_probe.from + direction * (edge + 0.075)
	return not get_world_3d().direct_space_state.intersect_ray(_bumper_probe).is_empty()


func _step_to(destination: Transform3D, probe_overshoot := Vector3.ZERO) -> bool:
	var floor_limit := cos(floor_max_angle)
	var max_height := MAX_STEP_HEIGHT
	var rise := up_direction * (MAX_STEP_HEIGHT + STEP_CLEARANCE)
	# Do not demand a full curb of empty headroom for a paving lip only a few
	# centimetres tall. Use the actual clearance under the arch, then sweep the
	# entire hull horizontally and down exactly as on an open road.
	if test_move(global_transform, rise, _step_contact):
		var clear_height := _step_contact.get_travel().dot(up_direction) - STEP_CLEARANCE
		if clear_height <= STEP_CLEARANCE:
			return false
		max_height = MAX_COVERED_SEAM_HEIGHT
		rise = up_direction * minf(clear_height, max_height + STEP_CLEARANCE)
		destination.origin -= probe_overshoot
	var raised := global_transform.translated(rise)
	var landing := destination.translated(rise)
	if test_move(raised, landing.origin - raised.origin):
		return false
	# The raised pose must also fit when the front of the car is turning onto the curb.
	_turn_probe.transform = landing * footprint.transform
	if not get_world_3d().direct_space_state.intersect_shape(_turn_probe, 1).is_empty():
		return false
	if not test_move(landing, -rise, _step_contact) or _step_contact.get_normal().dot(up_direction) < floor_limit:
		return false
	var step_up := (rise + _step_contact.get_travel()).dot(up_direction)
	if step_up < 0.002 or step_up > max_height:
		return false
	# Keep the hull on the sampled support. Pulling it back by the probe
	# margin leaves a slow reversing vehicle hanging in front of the kerb.
	global_transform = landing.translated(_step_contact.get_travel() + up_direction * STEP_CLEARANCE)
	return true


func _turn_on_road(angle: float) -> bool:
	var proposed := global_transform
	proposed.basis = Basis(Vector3.UP, angle) * proposed.basis
	_turn_probe.transform = proposed * footprint.transform
	_turn_probe.transform.origin += Vector3.UP * 0.018
	var obstacles := get_world_3d().direct_space_state.intersect_shape(_turn_probe, 1)
	if obstacles.is_empty():
		global_transform = proposed
		return true
	return is_on_floor() and obstacles[0].collider is StaticBody3D and _step_to(proposed)
