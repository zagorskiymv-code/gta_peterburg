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
var _clear_time := 0.0
var _yield_left := 0.0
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


func _refresh_lateral(delta: float) -> void:
	var step := move_toward(_lateral, _lateral_goal, delta * 1.45)
	if is_equal_approx(step, _lateral):
		return
	var current := _pose_at(progress)
	var next := current.translated(current.basis.x * (step - _lateral))
	if _free_step(current, next) >= 0.999 and _road_supports(next):
		_lateral = step
		_apply_pose()


func _consider_pass(delta: float) -> void:
	_check_again -= delta
	_yield_left = maxf(0.0, _yield_left - delta)
	if _check_again > 0.0:
		return
	_check_again = 0.24
	if _driver_lost or _stop_requested:
		return
	if passing:
		# Return only after enough room opens up for the whole vehicle.
		_clear_time = 0.0 if blocked else _clear_time + 0.24
		if _clear_time > 0.70 and _clear_lane_side(0.0, 5.4):
			passing = false
			_lateral_goal = 0.0
			_traffic_wait = 0.0
		return

	if not blocked:
		if _yield_left <= 0.0 and (is_zero_approx(_lateral_goal) or _clear_lane_side(0.0, 4.5)):
			_lateral_goal = 0.0
		return
	if _traffic_wait < 0.50:
		return
	var lane_heading := _pose_at(progress).basis.z
	var lead := _lead_ahead(lane_heading)
	if not lead:
		return
	if (lead.collision_layer & 8) == 0:
		if lead.has_method(&"yield_to_traffic"):
			lead.call(&"yield_to_traffic", global_position, -lane_heading)
		return
	if lead.is_in_group(ROAD_GROUP) and lane_heading.dot(lead.global_basis.z) < -0.65:
		if _clear_lane_side(-1.06, 0.0):
			_lateral_goal = -1.06
			_yield_left = 2.25
		return
	if _profile != PROFILES[Profile.AUTOMOBILE] or lane_heading.dot(_pose_at(progress + 12.0).basis.z) < 0.965:
		return
	for agent in get_tree().get_nodes_in_group(ROAD_GROUP):
		if agent != self and agent.passing and global_position.distance_squared_to(agent.global_position) < 22.0 * 22.0:
			return
	var horizon := 16.0 if _traffic_wait < 2.0 else 13.0
	if _clear_lane_side(PASS_OFFSET, horizon):
		passing = true
		_clear_time = 0.0
		_lateral_goal = PASS_OFFSET


func _lead_ahead(lane_heading: Vector3) -> PhysicsBody3D:
	var space := get_world_3d().direct_space_state
	var nearest := 8.5
	var selected: PhysicsBody3D
	_lead_ray.collision_mask = 2 | 4 | 8
	_lead_ray.exclude = [get_rid()]
	for side: float in [0.0, -0.75, 0.75]:
		var origin := global_position + Vector3.UP * 0.92 + global_basis.x * side
		_lead_ray.from = origin
		_lead_ray.to = origin - lane_heading * nearest
		var hit := space.intersect_ray(_lead_ray)
		if not hit.is_empty():
			selected = hit.collider as PhysicsBody3D
			nearest = origin.distance_to(hit.position)
	return selected


func _clear_lane_side(offset: float, length: float) -> bool:
	var start := _pose_at(progress)
	var previous := start
	var lateral_travel := offset - _lateral
	var side_steps := maxi(1, ceili(absf(lateral_travel) / 0.46))
	for step in range(1, side_steps + 1):
		var point := start.translated(start.basis.x * lateral_travel * step / side_steps)
		if _free_step(previous, point) < 0.999 or not _road_supports(point):
			return false
		previous = point
	var steps := ceili(length / 1.15)
	for step in range(1, steps + 1):
		var point := _pose_at(progress + length * step / steps)
		point.origin += point.basis.x * lateral_travel
		if _free_step(previous, point) < 0.999 or not _road_supports(point):
			return false
		previous = point
	return true


func _road_supports(pose: Transform3D) -> bool:
	for side: float in [-0.86, 0.86]:
		var point := pose.origin + pose.basis.x * side
		_floor_ray.from = point + Vector3.UP * 0.8
		_floor_ray.to = point - Vector3.UP * 0.38
		var hit := get_world_3d().direct_space_state.intersect_ray(_floor_ray)
		if hit.is_empty() or hit.normal.y < 0.72:
			return false
		var label: String = hit.collider.name
		if not ROAD_TAGS.any(func(tag: String) -> bool: return label.begins_with(tag)):
			return false
	return true


func _pick_other_route(delta: float) -> void:
	if speed < 0.6 or blocked or passing or absf(_lateral) > 0.12 or _driver_lost or _stop_requested:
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
	_lateral = (before - _pose_at(progress).origin).dot(global_basis.x)
	_lateral_goal = 0.0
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
	if roaming:
		_refresh_lateral(delta)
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
	if _stop_requested or _driver_lost:
		target = 0.0
	# A pass may apply a lateral change while probing, but cannot change the path heading.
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
			and is_zero_approx(_lateral) and is_zero_approx(_lateral_goal) \
			and global_position.distance_squared_to(camera.global_position) > 38.0 * 38.0


func _clear_distance(horizon: float, start: Transform3D) -> float:
	if horizon <= 0.0:
		return 0.0
	var checked := 0.0
	while checked < horizon:
		var next := minf(checked + 0.9, horizon)
		var finish := _pose_at(progress + next)
		var fraction := _free_step(start, finish)
		if fraction < 1.0:
			return lerpf(checked, next, fraction)
		checked = next
		start = finish
	return horizon


func _free_step(start: Transform3D, finish: Transform3D) -> float:
	var space := get_world_3d().direct_space_state
	_sensing.transform = start.translated(Vector3.UP * (_height * 0.5 + 0.10))
	_sensing.motion = Vector3.ZERO
	# cast_motion ignores shapes already intersecting the query.
	if not space.intersect_shape(_sensing, 1).is_empty():
		return 0.0
	_sensing.motion = finish.origin - start.origin
	return space.cast_motion(_sensing)[0]

func _pose_at(distance: float) -> Transform3D:
	var length := lane.curve.get_baked_length()
	var point := _sample(distance, length)
	var before := _sample(distance - 0.35, length)
	var after := _sample(distance + 0.35, length)
	var pose := lane.global_transform * Transform3D(Basis.looking_at((after - before).normalized(), Vector3.UP), point)
	pose.origin += pose.basis.x * _lateral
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


func _sample(distance: float, length: float) -> Vector3:
	return lane.curve.sample_baked(fposmod(distance, length) if looping else clampf(distance, 0.0, length), true)


func _apply_pose() -> void:
	var pose := _pose_at(progress)
	# setup is also usable before add_child when the parent is identity.
	if is_inside_tree():
		global_transform = pose
	else:
		transform = pose
