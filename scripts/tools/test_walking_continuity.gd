extends SceneTree

## Run at N = 30, 60 and 120:
## godot --headless --fixed-fps N --script res://scripts/tools/test_walking_continuity.gd -- --hz=N
## Use the actual CharacterBody3D controllers and two nearby independent citizens.
## Looking only at heel height on strike misses the last-swing knee/hip snap.

const Audio = preload("res://scripts/audio/audio_manager.gd")
const PlayerScene = preload("res://scenes/player/player.tscn")
const CitizenScene = preload("res://scenes/npc/citizen_npc.tscn")
const Player = preload("res://scripts/player/player_controller.gd")
const Citizen = preload("res://scripts/npc/citizen_npc.gd")
const Visual = preload("res://scripts/player/historical_character_visual.gd")
const Cycle = preload("res://scripts/player/hero_animation.gd")
const Shoe = preload("res://scripts/player/human_foot_placement.gd")

var hz := 60
var failures := 0


class Track:
	var prev_heel := Vector2.ZERO
	var prev_toe := Vector2.ZERO
	var prev_knee := Vector2.ZERO
	var prev_hip := 0.0
	var anchor := [Vector3.INF, Vector3.INF]
	var pivot := Vector2i.ZERO
	var strikes := Vector2i.ZERO
	var swing := Vector2.ZERO
	var peak_knee := 0.0
	var peak_hip := 0.0
	var peak_strike := 0.0
	var stop_knee := 0.0
	var stop_drop := 0.0
	var worst_landing := 0.0
	var slip := 0.0
	var loaded_gap := 0.0
	var contacts := 0
	var landing_errors := 0
	var backswing := Vector2(-INF, -INF)
	var forward_swing := Vector2(-INF, -INF)
	var weight_shift := Vector2(-INF, -INF)
	var early_flexion := Vector2.ZERO

	func sample(visual: Visual, rate: int, steady: bool, braking: bool) -> void:
		var hip := visual.body.global_position.y
		if steady:
			peak_hip = maxf(peak_hip, absf(hip - prev_hip) * rate)
		prev_hip = hip
		for leg in 2:
			var ankle := visual.ankles[leg]
			var knee := visual.knees[leg].rotation.x
			var heel := ankle.to_global(Shoe.HEEL)
			var toe := ankle.to_global(Shoe.TOE)
			var knee_speed := absf(knee - prev_knee[leg]) * rate
			var heel_rate := (prev_heel[leg] - heel.y) * rate
			var toe_rate := (prev_toe[leg] - toe.y) * rate
			prev_heel[leg] = heel.y
			prev_toe[leg] = toe.y
			prev_knee[leg] = knee
			if braking:
				stop_knee = maxf(stop_knee, knee_speed)
				# Distinguish deceleration at the floor from a fast heel tuck
				# high in the air. Track both so an isolated pop is not hidden.
				stop_drop = maxf(stop_drop, maxf(heel_rate, toe_rate))
				if heel.y < 0.012:
					worst_landing = maxf(worst_landing, heel_rate)
				if toe.y < 0.012:
					worst_landing = maxf(worst_landing, toe_rate)
			if not steady:
				continue
			peak_knee = maxf(peak_knee, knee_speed)
			swing[leg] = maxf(swing[leg], minf(heel.y, toe.y))
			var phase := fposmod(visual.phase + leg * 0.5, 1.0)
			# Measure actual hand travel in the actor frame. The hand on
			# the striking side should trail while its partner swings ahead.
			var hand := visual.elbows[leg].get_node("Hand") as Node3D
			var depth := visual.to_local(hand.global_position).z
			if phase < 0.12:
				backswing[leg] = maxf(backswing[leg], depth)
			if phase >= 0.50 and phase < 0.62:
				forward_swing[leg] = maxf(forward_swing[leg], -depth)
			if phase >= 0.30 and phase < 0.40:
				var side := -1.0 if leg == 0 else 1.0
				weight_shift[leg] = maxf(weight_shift[leg], side * visual.body.position.x)
			if phase >= 0.70 and phase < 0.76:
				early_flexion[leg] = maxf(early_flexion[leg], absf(knee))
			if not visual._foot_placement.contacts[leg].is_empty():
				strikes[leg] += 1
				peak_strike = maxf(peak_strike, absf(heel_rate))
				if heel.y > 0.006 or toe.y < heel.y + 0.007 or phase > 0.05:
					landing_errors += 1
			if phase >= Cycle.WALK_STANCE:
				pivot[leg] = 0
				continue
			# Measure the geometry, not the IK's requested goal: check displacement
			# from the first loaded sample, not just adjacent-frame differences.
			var end := 1 if phase < 0.5 * Cycle.WALK_STANCE else 2
			var point := heel if end == 1 else toe
			loaded_gap = maxf(loaded_gap, absf(point.y))
			if pivot[leg] != end:
				pivot[leg] = end
				anchor[leg] = point
			else:
				slip = maxf(slip, point.distance_to(anchor[leg]))
				contacts += 1


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--hz="):
			hz = int(arg.trim_prefix("--hz="))
	assert(hz in [30, 60, 120])
	Engine.physics_ticks_per_second = hz
	_run.call_deferred()


func _expect(ok: bool, reason: String) -> void:
	if not ok:
		failures += 1
		push_error(reason)


func _resident(identity: int, x: float, shopper := false) -> Citizen:
	var start := Vector3(x, 0, 0)
	var path := Path3D.new()
	path.curve = Curve3D.new()
	path.curve.add_point(start)
	path.curve.add_point(start + Vector3.FORWARD * 30.0)
	root.add_child(path)
	var actor: Citizen = CitizenScene.instantiate()
	actor.name = "Walker%d" % identity
	actor.variation_seed = identity
	if shopper:
		actor.outfit = Citizen.Wardrobe.Outfit.TOWNSWOMAN
		actor.walk_speed = 1.11
	actor.position = start + Vector3.UP * 0.035
	actor.activity_radius = 100.0
	actor.crowd_lod = true
	actor.wait_time = 0.0
	actor.route = path
	actor._waypoint = 1
	actor._last_stop = 0
	root.add_child(actor)
	actor.pause_for_city(0.4)
	return actor


func _verify(label: String, track: Track, carrying: int) -> void:
	var sweep := track.backswing + track.forward_swing
	print("POSE ", label, " behind=", track.backswing, " ahead=", track.forward_swing,
			" shift=", track.weight_shift, " knee=", track.early_flexion)
	for side in 2:
		_expect(track.weight_shift[side] > 0.020, label + ": mass does not reach supporting side")
		_expect(track.early_flexion[side] > deg_to_rad(50.0), label + ": late knee recovery")
		if side == carrying:
			_expect(sweep[side] < sweep[1 - side] * 0.65, label + ": bag swings like a free hand")
		else:
			_expect(track.backswing[side] > 0.05 and track.forward_swing[side] > 0.10,
					label + ": free arm does not counter the leading leg")
	print("WALK %dHz %s knee=%.3f hip=%.3f landing=%.3f stop_knee=%.3f free_drop=%.3f stop_touch=%.3f slip_mm=%.4f gap_mm=%.3f strikes=%s" % [
			hz, label, track.peak_knee, track.peak_hip, track.peak_strike, track.stop_knee, track.stop_drop, track.worst_landing,
			track.slip * 1000, track.loaded_gap * 1000, track.strikes])
	_expect(track.peak_knee < 12.0 and track.peak_hip < 0.95, label + ": abrupt knee extension or hip plunge")
	_expect(track.peak_strike < 0.32 and track.landing_errors == 0, label + ": hard or mistimed heel contact")
	_expect(track.stop_knee < 15.0 and track.stop_drop < 1.90 and track.worst_landing < 0.60, label + ": boot snaps into rest")
	_expect(track.contacts > 2 * hz and track.slip < 0.001 and track.loaded_gap < 0.005,
			label + ": planted foot drifts or loses ground contact")
	_expect(mini(track.strikes.x, track.strikes.y) >= 2 and minf(track.swing.x, track.swing.y) > 0.065,
			label + ": missing alternating strides")


func _run() -> void:
	seed(1660)
	var floor_body := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	floor_body.position = Vector3(0, -0.1, 0)
	shape.size = Vector3(90, 0.2, 90)
	collider.shape = shape
	floor_body.add_child(collider)
	root.add_child(floor_body)
	# Release W on different parts of the step; do not change the
	# actor's phase or reposition its legs to make a good contact.
	for seconds in [3.6, 3.75, 3.9]:
		await _trial(seconds)
	await _trial(3.75, true)
	await _turn()
	await _landing()
	# Fixed simulation time can outrun the threaded audio mixer. Let it
	# release the final cobblestone samples before the scene tree exits.
	for frame in 36:
		OS.delay_msec(10)
		await process_frame
	print("WALKING CONTINUITY %dHz: %d failures" % [hz, failures])
	quit(int(failures > 0))


func _turn() -> void:
	# A pedestrian resumes a route after looking back at another citizen.
	# On Nevsky, replacing the planted orientation outright at release
	# whipped a still-low toe sideways by more than 10 cm in one tick.
	var player: Player = PlayerScene.instantiate()
	root.add_child(player)
	var actor := _resident(71, 3.0, true)
	actor.rotation.y = -2.6
	var previous := [Vector3.INF, Vector3.INF]
	var loaded := [false, false]
	var yaw := Vector2.ZERO
	var count := 0
	var peak_yaw := 0.0
	var peak_toe := 0.0
	for tick in hz * 2:
		await physics_frame
		for i in 2:
			var ankle := actor.visual.ankles[i]
			var toe := ankle.to_global(Shoe.TOE)
			var back := ankle.global_basis.z
			var angle := atan2(back.x, back.z)
			var planted := actor.visual._foot_placement.support[i].is_finite()
			if loaded[i] and not planted and fposmod(actor.visual.phase + i * 0.5, 1.0) >= Cycle.WALK_STANCE:
				peak_yaw = maxf(peak_yaw, absf(angle_difference(angle, yaw[i])) * hz)
				peak_toe = maxf(peak_toe, toe.distance_to(previous[i]) * hz)
				count += 1
			previous[i] = toe
			yaw[i] = angle
			loaded[i] = planted
	print("TURN %dHz releases=%d yaw=%.3f toe=%.3f" % [hz, count, peak_yaw, peak_toe])
	_expect(count >= 3 and actor.position.z < -1.0 and absf(actor.rotation.y) < 0.1, "Resident did not turn and walk")
	_expect(peak_yaw < 12.0 and peak_toe < 2.5, "Toe jerks sideways when the foot unlocks")
	actor.route.queue_free()
	actor.queue_free()
	player.queue_free()
	await process_frame


func _landing() -> void:
	# A soft stop must not suppress real impact. The falling clip retains
	# a small lift on landing, even when the capsule is already grounded.
	var player: Player = PlayerScene.instantiate()
	root.add_child(player)
	var visual := player.character_visual
	var prefix := "%s:step/" % visual.get_instance_id()
	for i in roundi(hz * 0.45):
		await physics_frame
	Input.action_press(&"move_forward")
	for i in roundi(hz * 0.8):
		await physics_frame
	Input.action_press(&"jump")
	await physics_frame
	Input.action_release(&"jump")
	var airborne := false
	var heard := false
	for i in hz * 2:
		await physics_frame
		if not player.is_on_floor():
			airborne = true
			continue
		if not airborne:
			continue
		# Check that the mixer actually accepted the impact at the boot.
		for point in visual._foot_placement.support:
			if not point.is_finite():
				continue
			for voice in Audio.instance._voices:
				if voice.identity.begins_with(prefix) and voice.player.global_position.distance_to(point) < 0.005:
					heard = true
		break
	Input.action_release(&"move_forward")
	_expect(airborne and heard, "Silent jump landing while walking")
	player.queue_free()
	await process_frame


func _trial(seconds: float, shopper := false) -> void:
	var player: Player = PlayerScene.instantiate()
	root.add_child(player)
	var left := _resident(71, -3.0)
	var right := _resident(343, 3.0, shopper)
	var actors: Array[CharacterBody3D] = [player, left, right]
	var visuals: Array[Visual] = [player.character_visual, left.visual, right.visual]
	var tracks := [Track.new(), Track.new(), Track.new()]
	# The workers carry a bag in their right hand. The shopper wears a waist pouch.
	var carrying := [-1, 1, -1 if shopper else 1]
	var stop := roundi(hz * seconds)
	for tick in range(-roundi(hz * 0.4), roundi(hz * (seconds + 1.8))):
		if tick == 0:
			Input.action_press(&"move_forward")
		if tick == stop:
			Input.action_release(&"move_forward")
			left.pause_for_city(3.0)
			right.pause_for_city(3.0)
		await physics_frame
		if tick == 0:
			_expect(player.velocity.z < 0.0, "Input was delayed")
		for i in actors.size():
			var steady := tick >= roundi(hz * 0.9) and tick < stop
			tracks[i].sample(visuals[i], hz, steady, tick >= stop)
			if tick == stop - 1:
				_expect(-actors[i].velocity.z > 1.0 and (i != 0 or absf(-player.velocity.z - Player.WALK_SPEED) < 0.01),
						"Walk speed or route lost")
	for i in actors.size():
		_verify("%s@%.2f" % [actors[i].name, seconds], tracks[i], carrying[i])
		_expect(actors[i].velocity.length() < 0.01 and visuals[i].is_motion_settled(), "Did not finish stopping")
		actors[i].queue_free()
	left.route.queue_free()
	right.route.queue_free()
	await process_frame
	for stream in root.find_children("*", "AudioStreamPlayer3D", true, false):
		stream.stop()
	for tick in roundi(0.4 * hz):
		await physics_frame
