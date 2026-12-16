extends AnimatableBody3D

const Arch = preload("res://scripts/world/arched_bridge.gd")
const RouteLinks = preload("res://scripts/world/district_route_links.gd")

enum Deck { STREET, CANAL, SOUTH }

enum Profile { AUTOMOBILE, CARRIAGE, BICYCLE }

# Width, overall length, cruising speed, acceleration, comfortable braking.
const PROFILES := {
	Profile.AUTOMOBILE: [1.80, 3.16, 5.3, 1.30, 2.8],
	Profile.CARRIAGE: [1.82, 5.78, 2.60, 0.85, 2.1],
	Profile.BICYCLE: [0.72, 1.80, 5.0, 1.25, 2.9],
}
const SENSOR_HEIGHT := 0.85
const STOP_MARGIN := 0.36
const PASS_OFFSET := 2.36
const LOOKAHEAD := 14.5
const PROBE_PERIOD := 0.30
const PLAN_STEP := 0.72
const CORRIDOR_LENGTH := 9.0
# Keep every potentially visible nearby wheel/driver and its dynamic shadow at
# the normal cadence. The longest city directional shadow range is 170 m;
# this *signed distance behind the view plane* also leaves room for the body.
const REAR_POSE_GUARD := 180.0
const ROAD_GROUP := &"traffic_road_agents"
const ROAD_TAGS := ["NevskyRoad", "BypassRoad", "CrossStreet", "DeckCollision", "MainSouth", "MainToCrossing",
	"Carriageway", "EastBankBend", "UpperBridgeLink", "EastQuayLane", "GardenLane", "WorkshopLane",
	"SouthQuarterStreet", "LaneToMain", "LaneCollision", "EastBankCarriageway", "OuterBankStreet",
	"SouthCrossStreetWest", "SouthCrossStreetEast"]

var lane: Path3D
var looping := false
var progress := 0.0
var speed := 0.0
var at_terminal := false
var blocked := false
var braking := false
var distance_driven := 0.0
var passing := false
var city_incident_speed := 1.0
var passenger_occupied := false

var _alternatives: Array[Path3D] = []
var _driver_factor := 1.0
var _stop_requested := false
var _driver_lost := false
var _lateral := 0.0
var _lateral_goal := 0.0
var _traffic_wait := 0.0
var _check_again := 0.0
var _route_again := 16.0
var _shift_from := 0.0
var _shift_start := 0.0
var _shift_length := 0.0
var _hold_odometer := INF
var _pass_target: WeakRef
var _pass_point := Vector3.ZERO
var _lead_point := Vector3.ZERO
var _floor_ray := PhysicsRayQueryParameters3D.new()
var _lead_ray := PhysicsRayQueryParameters3D.new()
var _forecast_lane: Path3D
var _forecast_frame := -1
var _forecast_distance := 0.0
var _forecast_odometer := 0.0
var _forecast_progress := 0.0
var _rear_pose_skipped := false

var _profile: Array
var _height := SENSOR_HEIGHT
var _shape := BoxShape3D.new()
var _sensing := PhysicsShapeQueryParameters3D.new()
var _corridor: PhysicsShapeQueryParameters3D


func setup(path: Path3D, profile: Profile, offset := 0.0, loop := false) -> void:
	lane = path
	looping = loop
	_profile = PROFILES[profile]
	progress = clampf(offset, 0.0, lane.curve.get_baked_length())
	# The body can be seen by the player and by other traffic sensors.
	collision_layer = 1 | 8
	collision_mask = 0
	sync_to_physics = false
	match profile:
		Profile.AUTOMOBILE:
			_height = 1.50
		Profile.CARRIAGE:
			_height = 2.55
		Profile.BICYCLE:
			_height = SENSOR_HEIGHT
	_shape.size = Vector3(_profile[0], _height, _profile[1])
	var shape := CollisionShape3D.new()
	shape.name = "VehicleFootprint"
	shape.shape = _shape
	shape.position.y = _height * 0.5 + 0.10
	add_child(shape)
	_sensing.shape = _shape
	_sensing.collision_mask = 1 | 2 | 4 | 8
	_sensing.exclude = [get_rid()]
	_sensing.margin = 0.035
	_corridor = null
	_lead_ray.collision_mask = 1 | 2 | 4 | 8
	_lead_ray.exclude = [get_rid()]
	_apply_pose()


func enable_roaming(routes: Array[Path3D], driver_factor: float) -> void:
	_alternatives = routes
	_driver_factor = driver_factor
	_route_again = 8.0 + fmod(driver_factor * 91.0, 16.0)
	_floor_ray.collision_mask = 1
	_floor_ray.exclude = [get_rid()]
	add_to_group(ROAD_GROUP)
	_apply_pose() # An actor can spawn on an arched deck, not only on a level lane.


func request_service_stop(value: bool) -> void:
	_stop_requested = value


func lose_driver() -> void:
	_driver_lost = true


func has_driver() -> bool:
	return not _driver_lost


func stationary() -> bool:
	return speed < 0.13


func visual_update_due(skip_distant_rear_pose := false) -> bool:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return true
	var offset := global_position - camera.global_position
	var distance_sq := offset.length_squared()
	# Opt-in only for an accumulating decorative rig. Carriage hoof sounds,
	# gait and passenger attachments continue at their original cadence.
	if skip_distant_rear_pose:
		if distance_sq > REAR_POSE_GUARD * REAR_POSE_GUARD \
				and offset.dot(camera.get_camera_transform().basis.z.normalized()) > REAR_POSE_GUARD:
			_rear_pose_skipped = true
			return false
		if _rear_pose_skipped:
			_rear_pose_skipped = false
			return true # Publish accumulated travel on the first eligible tick.
	var stride := 4 if distance_sq > 70.0 * 70.0 else (2 if distance_sq > 38.0 * 38.0 else 1)
	return stride == 1 or posmod(Engine.get_physics_frames() + get_instance_id(), stride) == 0


# Changes of lane are functions of distance travelled, never independent
# translations of a stationary vehicle. The derivative orients hull AND wheels.
func _shift_pose(distance: float, start_offset: float, goal: float, travel: float, span: float) -> Transform3D:
	var t := clampf(travel / span, 0.0, 1.0)
	var eased := t * t * t * (10.0 + t * (-15.0 + 6.0 * t))
	var slope := (goal - start_offset) * 30.0 * t * t * (1.0 - t) * (1.0 - t) / span
	return _lane_pose(distance, lerpf(start_offset, goal, eased), slope)


func _finish_shift_if_due() -> void:
	if _shift_length > 0.0 and distance_driven - _shift_start >= _shift_length:
		_lateral = _lateral_goal
		_shift_length = 0.0


func _consider_pass(delta: float) -> void:
	_check_again -= delta
	if _check_again > 0.0:
		return
	_check_again = PROBE_PERIOD
	_hold_odometer = INF
	if _driver_lost or _stop_requested or _shift_length > 0.0:
		return
	if not is_zero_approx(_lateral):
		# Don't steer back in front of the obstacle's nose just because
		# the adjacent lane has become clear. Dynamic leads keep moving.
		var lead := _pass_target.get_ref() as PhysicsBody3D if _pass_target else null
		var point := _pass_point
		var margin := float(_profile[1]) * 0.5 + 2.2
		if lead is AnimatableBody3D or lead is CharacterBody3D:
			point = lead.global_position
			margin += float(lead._profile[1]) * 0.5 if lead.is_in_group(ROAD_GROUP) else 1.6
		if _pass_target and is_instance_valid(lead) and (-global_basis.z).dot(global_position - point) < margin:
			return
		if _try_shift(0.0, 4.0):
			passing = false
			_pass_target = null
		return

	var desired_speed := float(_profile[2]) * _driver_factor * city_incident_speed
	if _profile != PROFILES[Profile.AUTOMOBILE] and not blocked:
		return
	var current := _pose_at(progress)
	if (not looping and lane.curve.get_baked_length() - progress < 9.0) or bridge_section(current) != Deck.STREET:
		return
	var heading := current.basis.z
	if heading.dot(_pose_at(progress + 12.0).basis.z) < 0.965:
		return # Stay in lane near a tight turn or a directed lane terminal.
	var lead := _lead_ahead(heading)
	if not lead:
		return
	if lead.has_method(&"yield_to_traffic") or (lead.collision_layer & (2 | 4)) != 0:
		# Pedestrians (including the player) are never treated as passable props.
		if blocked and _traffic_wait > 0.5 and lead.has_method(&"yield_to_traffic"):
			lead.call(&"yield_to_traffic", global_position, -heading)
		return
	var oncoming := lead.is_in_group(ROAD_GROUP) and heading.dot(lead.global_basis.z) < -0.65
	if oncoming:
		if _try_shift(-1.06, 3.0):
			_remember_lead(lead)
		return
	if _profile != PROFILES[Profile.AUTOMOBILE]:
		return
	if lead.is_in_group(ROAD_GROUP):
		if heading.dot(lead.global_basis.z) < 0.92 or (not blocked and lead.speed > desired_speed * 0.83):
			return # Crossing/turning traffic belongs to a junction, not a passing lane.
	if not (lead is StaticBody3D) and (lead.collision_layer & 8) == 0:
		return
	# The side lane must stay clear through the obstacle, not just at the
	# first metre of steering. Use one legal overtaking side for vehicles.
	# For an immobile prop try the other side too, but only on carriageway.
	var neighbours := get_tree().get_nodes_in_group(ROAD_GROUP)
	for agent in neighbours:
		if agent != self and agent.passing and global_position.distance_squared_to(agent.global_position) < 22.0 * 22.0:
			return
	var preferred := PASS_OFFSET
	if lead is StaticBody3D and (lead.collision_layer & 8) == 0:
		if (_lead_point - global_position).dot(current.basis.x) > 0.30:
			preferred = -PASS_OFFSET
		if _try_pass_side(preferred, neighbours) or _try_pass_side(-preferred, neighbours):
			passing = true
			_remember_lead(lead)
			return
	elif _try_pass_side(preferred, neighbours):
		passing = true
		_remember_lead(lead)
		return
	if blocked:
		_check_again = 0.58 # Failed road-edge/corridor checks need not run every physics tick.


func _try_pass_side(offset: float, neighbours: Array[Node]) -> bool:
	# A snapshot sweep alone cannot see opposing traffic still approaching
	# the passing corridor. Keep our lane rather than initiating a standoff.
	for other in neighbours:
		if other == self or global_basis.z.dot(other.global_basis.z) > -0.75:
			continue
		var rel: Vector3 = other.global_position - global_position
		var ahead := -global_basis.z.dot(rel)
		var opposing_speed := maxf(float(other.speed), float(other._profile[2]) * float(other._driver_factor) * 0.7)
		var window := clampf(LOOKAHEAD + opposing_speed * 5.0, 25.0, 48.0)
		if absf(rel.y) < 2.0 and ahead > 0.0 and ahead < window \
				and absf(global_basis.x.dot(rel) - offset) < (float(_profile[0]) + float(other._profile[0])) * 0.5 + 0.28:
			# Leave enough room to steer once the oncoming vehicle passes,
			# instead of stopping nose-to-tail and then being unable to turn.
			var gap := -global_basis.z.dot(_lead_point - global_position)
			_hold_odometer = minf(_hold_odometer, distance_driven + maxf(0.0, gap - 9.0))
			return false
	var along := -global_basis.z.dot(_lead_point - global_position)
	return _try_shift(offset, maxf(8.0, along + 2.3 - absf(offset) * 3.0))


func _remember_lead(lead: PhysicsBody3D) -> void:
	_hold_odometer = INF
	_pass_target = weakref(lead)
	_pass_point = _lead_point


func _lead_ahead(lane_heading: Vector3) -> PhysicsBody3D:
	var space := get_world_3d().direct_space_state
	var nearest := LOOKAHEAD
	var selected: PhysicsBody3D
	for side: float in [0.0, -0.75, 0.75]:
		var origin := global_position + Vector3.UP * 0.55 + global_basis.x * side
		_lead_ray.from = origin
		_lead_ray.to = origin - lane_heading * nearest
		var hit := space.intersect_ray(_lead_ray)
		if not hit.is_empty():
			selected = hit.collider as PhysicsBody3D
			_lead_point = hit.position
			nearest = origin.distance_to(_lead_point)
	return selected


func _try_shift(goal: float, extra_distance: float) -> bool:
	var start := _pose_at(progress)
	var span := maxf(4.5, absf(goal - _lateral) * 3.0)
	var distance := span + extra_distance
	if not looping and lane.curve.get_baked_length() - progress < span:
		return false
	var steps := ceili(distance / PLAN_STEP)
	var previous := start
	for i in range(1, steps + 1):
		var travel := distance * i / steps
		var next := _shift_pose(progress + travel, _lateral, goal, travel, span)
		if bridge_section(next) != Deck.STREET or start.basis.z.dot(next.basis.z) < 0.79:
			return false
		if _free_step(previous, next, true) < 0.999 or not _road_supports(next):
			return false
		previous = next
	_shift_from = _lateral
	_lateral_goal = goal
	_shift_start = distance_driven
	_shift_length = span
	_forecast_frame = -1
	return true


func _road_supports(pose: Transform3D) -> bool:
	# Both axles and both sides of the hull must stay on authored carriageway,
	# not just the centre. Never cut the corner across a sidewalk or water.
	var side := float(_profile[0]) * 0.49
	var end := float(_profile[1]) * 0.49
	for x: float in [-side, side]:
		for z: float in [-end, end]:
			var point := pose * Vector3(x, 0, z)
			_floor_ray.from = point + Vector3.UP * 0.8
			_floor_ray.to = point - Vector3.UP * 0.38
			var hit := get_world_3d().direct_space_state.intersect_ray(_floor_ray)
			if hit.is_empty() or hit.normal.y < 0.72:
				return false
			var label: String = hit.collider.name
			if not hit.collider.is_in_group(&"traffic_drivable_surface") and not ROAD_TAGS.any(func(tag: String) -> bool: return label.begins_with(tag)):
				return false
	return true


func _pick_other_route(delta: float) -> void:
	if speed < 0.6 or blocked or passing or _shift_length > 0.0 or absf(_lateral) > 0.12 or _driver_lost or _stop_requested:
		return
	_route_again -= delta
	if _route_again > 0.0:
		return
	_route_again = 1.0
	var candidates: Array[Path3D] = []
	for candidate in _alternatives:
		if candidate == lane:
			continue
		var at := candidate.curve.get_closest_offset(candidate.to_local(global_position))
		var local_point := candidate.curve.sample_baked(at)
		var point := candidate.to_global(local_point)
		if point.slide(Vector3.UP).distance_to(global_position.slide(Vector3.UP)) > 0.63:
			continue
		var remainder := candidate.curve.get_baked_length()
		var tangent := candidate.to_global(candidate.curve.sample_baked(fposmod(at + 0.9, remainder))) - point
		if -global_basis.z.dot(tangent.normalized()) > 0.985:
			candidates.append(candidate)
	if candidates.is_empty():
		return
	var choice: Path3D = candidates.pick_random()
	var at := choice.curve.get_closest_offset(choice.to_local(global_position))
	var before := global_position
	lane = choice
	progress = at
	_lateral = (before - _lane_pose(progress, 0.0, 0.0).origin).dot(global_basis.x)
	_lateral_goal = _lateral
	_pass_target = null
	_route_again = randf_range(21.0, 44.0)


func _physics_process(delta: float) -> void:
	if not is_instance_valid(lane) or at_terminal:
		braking = false
		return
	if (_stop_requested or _driver_lost) and stationary():
		speed = 0.0
		braking = _stop_requested and not _driver_lost
		return
	var roaming := not _alternatives.is_empty()
	var length := lane.curve.get_baked_length()
	var remaining := length if looping else length - progress
	var deceleration: float = _profile[4]
	var horizon := minf(remaining, maxf(1.2, speed * speed / (2.0 * deceleration) + 1.8))
	var start := _pose_at(progress)
	var available := _braking_distance(horizon, remaining, start)
	blocked = available + 0.01 < horizon
	var clearance := minf(remaining, maxf(0.0, available - STOP_MARGIN)) if blocked else remaining
	var target := minf(_profile[2] * _driver_factor * city_incident_speed, sqrt(2.0 * deceleration * clearance))
	if roaming:
		_traffic_wait = _traffic_wait + delta if blocked else 0.0
		_consider_pass(delta)
		if is_finite(_hold_odometer):
			clearance = minf(clearance, maxf(0.0, _hold_odometer - distance_driven))
			target = minf(target, sqrt(2.0 * deceleration * clearance))
			blocked = true
	if _stop_requested or _driver_lost:
		target = 0.0
	# A newly accepted shift has zero displacement and slope at its start.
	var bend_start := start.basis.z
	var bend_end := _pose_at(progress + minf(3.0, remaining)).basis.z
	target *= lerpf(0.45, 1.0, clampf(bend_start.dot(bend_end), 0.0, 1.0))
	braking = speed > target + 0.04 or (blocked and clearance <= 0.01)
	var rate: float = deceleration if speed > target else _profile[3]
	if _stop_requested:
		rate = maxf(rate, 3.8)
	speed = move_toward(speed, target, rate * delta)
	var travel := minf(speed * delta, clearance)
	progress += travel
	distance_driven += travel
	_finish_shift_if_due()
	if looping:
		progress = fposmod(progress, length)
	if travel > 0.0:
		_apply_pose()
	elif blocked:
		speed = 0.0
	if roaming:
		_pick_other_route(delta)
	if not looping and remaining - travel <= 0.005:
		at_terminal = true
		speed = 0.0


func _braking_distance(horizon: float, route_remaining: float, start: Transform3D) -> float:
	var camera := get_viewport().get_camera_3d()
	var frame := Engine.get_physics_frames()
	var can_reuse := _roaming_forecast_allowed(camera) and horizon > 0.9
	if can_reuse and _forecast_lane == lane and _forecast_frame >= 0 \
			and frame - _forecast_frame < 3 and posmod(frame + get_instance_id(), 3) != 0:
		var travel := distance_driven - _forecast_odometer
		var expected := _forecast_progress + travel
		if looping:
			expected = fposmod(expected, route_remaining)
		if is_equal_approx(expected, progress) and _forecast_distance - travel >= horizon:
			# Check the immediate sweep every tick, including obstacles that just moved into the lane.
			var immediate := _clear_distance(0.9, start)
			if immediate >= 0.9:
				return horizon
	var extended := minf(horizon + 0.35, route_remaining) if can_reuse else horizon
	var distance := _clear_distance(extended, start)
	# Reuse a forecast only after a fully clear sweep. Obstructions get a fresh full sweep.
	_forecast_frame = frame if can_reuse and distance >= extended else -1
	_forecast_lane = lane
	_forecast_distance = distance
	_forecast_odometer = distance_driven
	_forecast_progress = progress
	return minf(horizon, distance)


func _roaming_forecast_allowed(camera: Camera3D) -> bool:
	return camera != null and not _alternatives.is_empty() and not passing \
			and _shift_length <= 0.0 and is_zero_approx(_lateral) and is_zero_approx(_lateral_goal) \
			and global_position.distance_squared_to(camera.global_position) > 38.0 * 38.0


func _clear_distance(horizon: float, start: Transform3D) -> float:
	if horizon <= 0.0:
		return 0.0
	# Never replace the immediate 0.9 m safety sweep. Longer level sweeps
	# can be proved clear by one fresh superset query, not a cached result.
	if horizon >= 1.8 and horizon <= CORRIDOR_LENGTH and _shift_length <= 0.0 \
			and _empty_corridor(horizon, start):
		return horizon
	var checked := 0.0
	while checked < horizon:
		var next := minf(checked + 0.9, horizon)
		var finish := _pose_at(progress + next)
		var fraction := _free_step(start, finish, _shift_length > 0.0)
		if fraction < 1.0:
			return lerpf(checked, next, fraction)
		checked = next
		start = finish
	return horizon


func _empty_corridor(horizon: float, start: Transform3D) -> bool:
	# All stock hulls have half-diagonal < 3.4 m. Only accept near-rigid,
	# level poses and verify every knot used by _free_step, not just the end.
	# In the start frame a centre may deviate 8 cm; each horizontal axis may
	# change by 0.02 (<= 8 cm on the longest hull). The extra 25 cm on each
	# side covers both, the 3.5 cm sensing margin and numerical tolerance.
	# With <= 2 mm vertical drift, 9 cm extra height per side covers grade
	# roundoff as well. Linear translation between knots stays inside the box.
	var axes := start.basis
	if not axes.y.is_equal_approx(Vector3.UP) or not axes.is_conformal():
		return false
	# Cover only the swept prefix, not the next nine metres regardless of
	# stopping distance. Round up to whole metres to avoid resizing the
	# private query shape while speed oscillates within the same interval.
	# Every sampled knot must still fit inside this shorter proof volume.
	var reach := ceilf(horizon)
	var extent := _shape.size + Vector3(0.50, 0.18, reach + 0.50)
	if not _corridor:
		_corridor = PhysicsShapeQueryParameters3D.new()
		_corridor.shape = BoxShape3D.new()
		_corridor.collision_mask = _sensing.collision_mask
		_corridor.exclude = _sensing.exclude
	var box := _corridor.shape as BoxShape3D
	if box.size != extent:
		box.size = extent
	_corridor.transform = start.translated(Vector3.UP * (_height * 0.5 + 0.10) - axes.z * (reach * 0.5))
	if not get_world_3d().direct_space_state.intersect_shape(_corridor, 1).is_empty():
		return false # May be off-lane or just beyond the horizon. Resolve exactly.
	var travel := 0.0
	while travel < horizon:
		travel = minf(travel + 0.9, horizon)
		var pose := _pose_at(progress + travel)
		var offset := pose.origin - start.origin
		var along := -offset.dot(axes.z)
		if absf(offset.y) > 0.002 or absf(offset.dot(axes.x)) > 0.08 \
				or along < -0.08 or along > reach + 0.08 \
				or not pose.basis.y.is_equal_approx(Vector3.UP) \
				or absf(pose.basis.x.y) > 0.00001 or absf(pose.basis.z.y) > 0.00001 \
				or axes.x.distance_squared_to(pose.basis.x) > 0.0004 \
				or axes.z.distance_squared_to(pose.basis.z) > 0.0004:
			return false
	return true


func _free_step(start: Transform3D, finish: Transform3D, turning_maneuver := false) -> float:
	var space := get_world_3d().direct_space_state
	_sensing.transform = start.translated(Vector3.UP * (_height * 0.5 + 0.10))
	_sensing.motion = Vector3.ZERO
	# cast_motion ignores shapes already intersecting the query.
	if not space.intersect_shape(_sensing, 1).is_empty():
		return 0.0
	_sensing.motion = finish.origin - start.origin
	var safe: float = space.cast_motion(_sensing)[0]
	if turning_maneuver and safe >= 0.999 and start.basis.z.dot(finish.basis.z) < 0.99995:
		# A cast translates its starting hull; also test the turned endpoint.
		_sensing.motion = Vector3.ZERO
		_sensing.transform = finish.translated(Vector3.UP * (_height * 0.5 + 0.10))
		if not space.intersect_shape(_sensing, 1).is_empty():
			return 0.0
	return safe


func _pose_at(distance: float) -> Transform3D:
	if _shift_length > 0.0:
		return _shift_pose(distance, _shift_from, _lateral_goal,
			distance_driven - _shift_start + (distance - progress), _shift_length)
	return _lane_pose(distance, _lateral, 0.0)


func _lane_pose(distance: float, lateral: float, slope: float) -> Transform3D:
	var curve := lane.curve
	var length := curve.get_baked_length()
	if not looping:
		distance = clampf(distance, 0.0, length)
	var point := curve.sample_baked(fposmod(distance, length) if looping else distance, true)
	var before := curve.sample_baked(fposmod(distance - 0.35, length) if looping else maxf(0.0, distance - 0.35), true)
	var after := curve.sample_baked(fposmod(distance + 0.35, length) if looping else minf(length, distance + 0.35), true)
	var pose := lane.global_transform * Transform3D(Basis.looking_at((after - before).normalized(), Vector3.UP), point)
	pose.origin += pose.basis.x * lateral
	if not is_zero_approx(slope):
		pose.basis = Basis.looking_at((-pose.basis.z + pose.basis.x * slope).normalized(), Vector3.UP)
	if not _alternatives.is_empty():
		var x := pose.origin.x
		var forward := -pose.basis.z
		var section := bridge_section(pose)
		if section == Deck.CANAL:
			var ramp := PI * clampf((x - 48.0) / 14.0, 0.0, 1.0)
			var grade := 1.55 * PI / 14.0 * sin(2.0 * ramp)
			var height := _bridge_height(x)
			var axle_span := float(_profile[1]) * 0.52 * absf(forward.x)
			# Raise clear of the rising deck where a long wheelbase straddles the ramp.
			var rise := maxf(_bridge_height(x - axle_span) - height + grade * axle_span,
					_bridge_height(x + axle_span) - height - grade * axle_span)
			forward.y = forward.x * grade
			pose.basis = Basis.looking_at(forward.normalized())
			pose.origin.y += height + maxf(0.0, rise)
		elif section == Deck.SOUTH:
			# Sample the very same arch used for the rendered mesh and collision shape.
			# Lane y already includes the nominal road clearance at both flat approaches.
			var grade := RouteLinks.south_bridge_grade(x)
			var deck := RouteLinks.south_bridge_height(x)
			var span := float(_profile[1]) * 0.52 * absf(forward.x)
			var support := maxf(RouteLinks.south_bridge_height(x - span) - deck + grade * span,
					RouteLinks.south_bridge_height(x + span) - deck - grade * span)
			forward.y = forward.x * grade
			pose.basis = Basis.looking_at(forward.normalized())
			pose.origin.y += deck - RouteLinks.SOUTH_BRIDGE_BASE + maxf(0.0, support)
	return pose


func bridge_section(pose: Transform3D) -> Deck:
	if _alternatives.is_empty() or absf(pose.basis.z.x) <= 0.8:
		return Deck.STREET
	var x := pose.origin.x
	if x > 44.8 and x < 65.2 and absf(pose.origin.z + 27.0) < 4.8:
		return Deck.CANAL
	if absf(pose.origin.z - RouteLinks.SOUTH_BRIDGE_Z) < RouteLinks.SOUTH_BRIDGE_HALF_WIDTH \
			and x > RouteLinks.SOUTH_BRIDGE_WEST_X - 3.0 \
			and x < RouteLinks.SOUTH_BRIDGE_WEST_X + RouteLinks.SOUTH_BRIDGE_LENGTH + 3.0:
		return Deck.SOUTH
	return Deck.STREET


func tyre_surface(section: Deck, x: float) -> Vector2:
	# Return the actual planar segment, not the tangent of an ideal smooth arc.
	var west := RouteLinks.SOUTH_BRIDGE_WEST_X if section == Deck.SOUTH else 48.0
	var length := RouteLinks.SOUTH_BRIDGE_LENGTH if section == Deck.SOUTH else 14.0
	var count := RouteLinks.SOUTH_BRIDGE_SEGMENTS if section == Deck.SOUTH else Arch.SPAN_SEGMENTS
	var dx := length / count
	var cell := clampf((x - west) / dx, 0.0, count)
	var left := mini(floori(cell), count - 1)
	var a := west + left * dx
	var b := a + dx
	var ha := RouteLinks.south_bridge_height(a) if section == Deck.SOUTH else _bridge_height(a)
	var hb := RouteLinks.south_bridge_height(b) if section == Deck.SOUTH else _bridge_height(b)
	return Vector2(lerpf(ha, hb, cell - left), (hb - ha) / dx if x >= west and x <= west + length else 0.0)


func _bridge_height(x: float) -> float:
	return 1.55 * pow(sin(PI * clampf((x - 48.0) / 14.0, 0.0, 1.0)), 2.0)


func _apply_pose() -> void:
	var pose := _pose_at(progress)
	# setup is also usable before add_child when the parent is identity.
	if is_inside_tree():
		global_transform = pose
	else:
		transform = pose
