extends SceneTree

## Run once per cadence: godot --headless --fixed-fps 60 --script
## res://scripts/tools/test_human_locomotion.gd -- --hz=60
## Physics and presentation use the same rate, including at 30 and 120 Hz.
const PlayerScene = preload("res://scenes/player/player.tscn")
const Player = preload("res://scripts/player/player_controller.gd")
const Visual = preload("res://scripts/player/historical_character_visual.gd")
const Foot = preload("res://scripts/player/human_foot_placement.gd")
const Gait = preload("res://scripts/player/hero_animation.gd")

var actor: Player
var visual: Visual
var hz := 60
var failures := 0


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--hz="):
			hz = int(arg.trim_prefix("--hz="))
	assert(hz in [30, 60, 120])
	Engine.physics_ticks_per_second = hz
	_run.call_deferred()


func _expect(ok: bool, description: String) -> void:
	if not ok:
		failures += 1
		push_error(description)


func _box(center: Vector3, size: Vector3, pitch := 0.0) -> void:
	var floor_body := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	floor_body.position = center
	floor_body.rotation.x = pitch
	shape.size = size
	collider.shape = shape
	floor_body.add_child(collider)
	root.add_child(floor_body)


func _wait(seconds: float) -> void:
	for i in roundi(seconds * hz):
		await physics_frame


func _gait(running: bool) -> void:
	var stance := Gait.RUN_STANCE if running else Gait.WALK_STANCE
	var start := actor.position
	var knees := Vector2(visual.knees[0].rotation.x, visual.knees[1].rotation.x)
	var planted := Vector2i.ZERO
	var anchors := [Vector3.ZERO, Vector3.ZERO]
	var max_slip := 0.0
	var worst_contact := 0.0
	var flexion := 0.0
	var joint_speed := 0.0
	var pelvis_span := Vector2(INF, -INF)
	var samples := 0
	var strikes := 0
	var flight := 0
	for i in hz * 2:
		await physics_frame
		pelvis_span.x = minf(pelvis_span.x, visual.body.rotation.y)
		pelvis_span.y = maxf(pelvis_span.y, visual.body.rotation.y)
		var support := 0
		for leg in 2:
			var ankle := visual.ankles[leg]
			var knee := visual.knees[leg].rotation.x
			var heel := ankle.to_global(Foot.HEEL)
			var toe := ankle.to_global(Foot.TOE)
			var phase := fposmod(visual.phase + leg * 0.5, 1.0)
			joint_speed = maxf(joint_speed, absf(knee - knees[leg]) * hz)
			flexion = maxf(flexion, absf(knee))
			knees[leg] = knee
			if not visual._foot_placement.contacts[leg].is_empty():
				strikes += 1
				_expect(minf(heel.y, toe.y) < 0.012, "Audible plant above floor")
			if phase >= stance:
				planted[leg] = 0
				continue
			support += 1
			# Use one real point through heel-rocker and another through toe-off.
			var pivot := 1 if phase < stance * 0.5 else 2
			var point := heel if pivot == 1 else toe
			worst_contact = maxf(worst_contact, absf(point.y))
			if planted[leg] == pivot:
				max_slip = maxf(max_slip, point.distance_to(anchors[leg]))
				samples += 1
			else:
				anchors[leg] = point
				planted[leg] = pivot
		if support == 0:
			flight += 1
	var speed := actor.position.distance_to(start) * 0.5
	var yaw_span := rad_to_deg(pelvis_span.y - pelvis_span.x)
	print("GAIT hz=%d run=%s speed=%.3f slip_mm=%.3f contact_mm=%.3f samples=%d strikes=%d flight=%d knee_deg=%.2f peak_rad_s=%.2f pelvis_deg=%.2f" % [
			hz, running, speed, max_slip * 1000, worst_contact * 1000, samples, strikes, flight,
			rad_to_deg(flexion), joint_speed, yaw_span])
	_expect(absf(speed - (Player.SPRINT_SPEED if running else Player.WALK_SPEED)) < 0.02, "Incorrect speed")
	_expect(samples >= hz / 3.0 and max_slip < 0.002, "Support slides or is untested")
	_expect(worst_contact < 0.010 and strikes >= (5 if running else 3), "Contact height or count")
	_expect((flight > 0) == running, "Only running should contain flight")
	_expect(joint_speed < 25.0 and flexion < deg_to_rad(145), "Knee velocity or flexion discontinuity")
	_expect(yaw_span > 3.0 and yaw_span < 17.0, "Pelvis counter-rotation is not articulated")


func _directional_step(travel: Vector3, speed := 0.90) -> void:
	# Same aligned-facing path used by citizens and the player in directed movement.
	actor.respawn_at(Vector3(0, 0, 0))
	visual.rotation.y = 0.0
	var dt := 1.0 / hz
	var highest_projection := -INF
	var minimum_span := INF
	for i in 3 * hz:
		var motion := travel * speed * dt
		actor.position += motion
		visual.animate(dt, motion, Vector3.FORWARD, true, Vector3.UP, 0.0, speed > 2.0, 1.0, true, true)
		if i < hz:
			continue
		var separation := visual.ankles[1].global_position - visual.ankles[0].global_position
		minimum_span = minf(minimum_span, separation.x)
		for side in 2:
			# Sample touchdown, not a narrow phase bin that can be skipped at 30 Hz.
			if not visual._foot_placement.contacts[side].is_empty():
				var rel := visual.ankles[side].global_position - actor.global_position
				rel.x -= (-1.0 if side == 0 else 1.0) * Visual.WALK_HALF_WIDTH
				highest_projection = maxf(highest_projection, rel.dot(travel))
	print("DIRECTION v=%.2f axis=%s lead_mm=%.2f width_mm=%.2f" % [speed, travel, highest_projection * 1000, minimum_span * 1000])
	_expect(highest_projection > 0.055, "Boot must lead along actual velocity, not fixed -Z")
	_expect(minimum_span >= 0.065, "Crossed ankles on short step")


func _pivot() -> void:
	actor.respawn_at(Vector3.ZERO)
	visual.rotation.y = 0.0
	var dt := 1.0 / hz
	var worst_rate := 0.0
	var steps := 0
	var was_stepping := false
	var max_pressure := 0.0
	var pivot := false
	for i in hz * 2:
		var heading := Vector3.FORWARD if i < hz / 4.0 else Vector3.BACK
		var old := visual.global_rotation.y
		visual.animate(dt, Vector3.ZERO, heading, true, Vector3.UP, 0.0, false, 1.0, true)
		var info := visual.locomotion_snapshot()
		worst_rate = maxf(worst_rate, absf(angle_difference(old, visual.global_rotation.y)) * hz)
		var foot := visual._foot_placement
		var stepping := foot._step_index != -1
		_expect(foot.settling == (stepping or foot._step_progress > 0.0),
				"The published settling flag follows the actual foot solver")
		if stepping and not was_stepping:
			steps += 1
		was_stepping = stepping
		pivot = pivot or info.state == &"PIVOT"
		max_pressure = maxf(max_pressure, absf(visual._foot_placement.pressure))
		_expect(info.contacts[0].is_finite() or info.contacts[1].is_finite(), "Pivot lost both supports")
		_expect(visual._foot_placement.contacts[0].is_empty() and visual._foot_placement.contacts[1].is_empty(),
				"Stationary actor generated walking audio")
	print("PIVOT steps=%d max_rad_s=%.2f weight=%.3f" % [steps, worst_rate, max_pressure])
	_expect(pivot and steps >= 2 and max_pressure > 0.25 and worst_rate <= 4.51, "Pivot not weight-bearing")
	_expect(visual.is_motion_settled() and -visual.global_basis.z.z > 0.99, "Unfinished 180-degree turn")


func _terrain(x: float, stairs: bool) -> void:
	actor.respawn_at(Vector3(x, 0.01, 0))
	visual.rotation.y = 0.0
	await _wait(0.30)
	var query := PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.ZERO, 1)
	var low := INF
	var peak_error := 0.0
	var aligned := 0
	var supported := 0
	var stride := 1.0
	Input.action_press(&"move_forward")
	for i in hz * 3:
		await physics_frame
		stride = minf(stride, visual._foot_placement.stride_factor)
		for side in 2:
			var ankle := visual.ankles[side]
			for tip: Vector3 in [Foot.HEEL, Foot.TOE]:
				var end := ankle.to_global(tip)
				query.from = end + Vector3.UP * 0.25
				query.to = end - Vector3.UP * 0.09
				var surface := root.world_3d.direct_space_state.intersect_ray(query)
				if not surface.is_empty():
					low = minf(low, end.y - surface.position.y)
			var point := visual._foot_placement.support[side]
			if point.is_finite():
				supported += 1
				var heel := ankle.to_global(Foot.HEEL)
				var toe := ankle.to_global(Foot.TOE)
				peak_error = maxf(peak_error, minf(point.distance_to(heel), point.distance_to(toe)))
				if not stairs and actor.position.z < -1.6 and ankle.global_basis.y.z > 0.065:
					aligned += 1
	Input.action_release(&"move_forward")
	print("TERRAIN stairs=%s rise=%.3f min_gap_mm=%.2f loaded_error_mm=%.2f supports=%d aligned=%d stride=%.3f" % [
			stairs, actor.position.y, low * 1000, peak_error * 1000, supported, aligned, stride])
	_expect(actor.position.y > (0.42 if stairs else 0.20) and actor.position.z < -3.25, "Failed ascent")
	_expect(low >= -0.018 and peak_error < 0.020 and supported > hz, "Terrain contact out of tolerance")
	_expect(stride < 0.95 if stairs else aligned > hz / 2.0, "No tread adjustment or slope alignment")
	await _wait(0.65)


func _landing_and_wall() -> void:
	actor.respawn_at(Vector3(14, 0.01, 0))
	await _wait(0.30)
	Input.action_press(&"jump")
	await physics_frame
	Input.action_release(&"jump")
	var launch := false
	var impact := false
	var recovery := 0.0
	var dip := 0.0
	for i in roundi(hz * 1.5):
		await physics_frame
		if not actor.is_on_floor():
			launch = true
			_expect(visual._foot_placement.contacts[0].is_empty() and visual._foot_placement.contacts[1].is_empty(),
					"Step event in the air")
		if visual.pose == Visual.Pose.LAND:
			impact = true
			dip = maxf(dip, actor._pivot_origin.y - actor.camera_pivot.position.y)
	_expect(launch and impact and dip > 0.010 and dip < 0.08 and actor.is_on_floor(), "No bounded landing response")
	Input.action_press(&"move_forward")
	Input.action_press(&"sprint")
	for i in roundi(hz * 1.8):
		await physics_frame
		recovery = maxf(recovery, visual._balance.catch_step.length())
	Input.action_release(&"move_forward")
	Input.action_release(&"sprint")
	await _wait(1.0)
	print("IMPACT recovery_mm=%.2f camera_dip_mm=%.2f" % [recovery * 1000, dip * 1000])
	_expect(recovery > 0.035 and recovery <= 0.14 and actor.position.z > -2.3, "No bounded wall catch step")
	_expect(visual.is_motion_settled() and visual._balance.catch_step.length() < 0.002, "Persistent loss of balance")


func _camera_preference() -> void:
	const Preferences = preload("res://scripts/ui/game_preferences.gd")
	var settings := Preferences.new()
	var path := "user://hr5_walk_camera_test.cfg"
	_expect(actor.spring_arm.spring_length > actor._camera_distance + 0.05, "Running does not ease the camera back")
	actor.set_interior_camera_clearance(0.80)
	print("CAMERA limited_length=%.10f" % actor.spring_arm.spring_length)
	_expect(is_equal_approx(actor.spring_arm.spring_length, 0.80), "Camera ignored a narrow interior")
	actor.set_interior_camera_clearance(INF)
	settings.walk_camera = 0.0
	_expect(settings.save_values(path) == OK, "Camera preference could not be saved")
	var loaded := Preferences.new()
	loaded.load_values(path)
	_expect(loaded.walk_camera == 0.0, "Walk camera off preference not persisted")
	actor.set_walk_camera(loaded.walk_camera)
	await _wait(0.2)
	_expect(actor.camera_pivot.position.is_equal_approx(actor._pivot_origin)
			and actor.spring_arm.spring_length == actor._camera_distance, "Camera still moves with inertia off")
	actor.set_walk_camera(0.65)


func _profile_gaits() -> void:
	const Profile = preload("res://scripts/npc/gait_profile.gd")
	var smallest := INF
	var longest := -INF
	for kind in Profile.Kind.size():
		var gait := Profile.new(kind, 173)
		actor.respawn_at(Vector3.ZERO)
		visual.rotation.y = 0.0
		visual.gait_profile = gait
		var advance := 0.0
		for i in 2 * hz:
			var before := visual.phase
			var motion := Vector3.FORWARD * (0.80 / hz)
			actor.position += motion
			visual.animate(1.0 / hz, motion, Vector3.FORWARD, true, Vector3.UP, 0.0, false, gait.stride, true)
			if i >= hz:
				advance += fposmod(visual.phase - before, 1.0)
		_expect(absf(advance - 0.95 / gait.stride) < 0.01, "Profile ignored at low walking speed")
		_expect(visual.body.global_basis.is_finite(), "Body transform is invalid")
		smallest = minf(smallest, advance)
		longest = maxf(longest, advance)
	visual.gait_profile = null
	print("PROFILE slow_walk_cadence=%.3f..%.3f cycles/s" % [smallest, longest])
	_expect(longest - smallest > 0.06, "Identical slow-walking cadence")


func _run() -> void:
	_box(Vector3(0, -0.25, 0), Vector3(60, 0.5, 80))
	for tread in 3:
		_box(Vector3(8, 0.075 * (tread + 1), -3.5 - tread * 0.20),
				Vector3(2, 0.15 * (tread + 1), 5 - tread * 0.40))
	_box(Vector3(-6, 0.30, -5), Vector3(2, 0.20, 10), 0.10)
	_box(Vector3(14, 0.6, -2.5), Vector3(2, 1.2, 0.4))
	actor = PlayerScene.instantiate()
	root.add_child(actor)
	visual = actor.character_visual
	await _wait(0.4)
	Input.action_press(&"move_forward")
	await physics_frame
	_expect(actor.velocity.z < -0.001, "No immediate input response")
	await _wait(1.0)
	await _gait(false)
	Input.action_press(&"sprint")
	await _wait(1.1)
	await _gait(true)
	await _camera_preference()
	Input.action_release(&"sprint")
	Input.action_release(&"move_forward")
	await _wait(1.4)
	_expect(visual.is_motion_settled(), "Stance never recovers")
	await _terrain(8, true)
	await _terrain(-6, false)
	await _landing_and_wall()
	actor.set_physics_process(false)
	_pivot()
	_directional_step(Vector3.RIGHT)
	_directional_step(Vector3.BACK)
	_directional_step(Vector3.RIGHT, 2.45)
	_directional_step((Vector3.BACK + Vector3.LEFT).normalized(), 2.85)
	_profile_gaits()
	actor.queue_free()
	await process_frame
	await _drain_step_audio()
	print("HUMAN LOCOMOTION %d Hz: %d failures" % [hz, failures])
	quit(int(failures > 0))


func _drain_step_audio() -> void:
	var playbacks: Array[WeakRef] = []
	for driver: AudioStreamPlayer3D in root.find_children("*", "AudioStreamPlayer3D", true, false):
		var playback := driver.get_stream_playback() if driver.has_stream_playback() else null
		if playback:
			playbacks.append(weakref(playback))
		driver.stop()
		driver.stream = null
	await _wait(0.30)
	# Fixed-FPS tests can complete those simulated frames before the audio
	# thread processes a stopped playback. Leave actual time for its buffer
	# and wait for observed playback refs to leave the mixer.
	var start := Time.get_ticks_usec()
	var minimum := clampi(ceili(AudioServer.get_output_latency() * 3000000.0), 120000, 500000)
	var drained := func() -> bool:
		return playbacks.all(func(playback: WeakRef) -> bool: return playback.get_ref() == null)
	while Time.get_ticks_usec() - start < minimum + 750000:
		if Time.get_ticks_usec() - start >= minimum and drained.call():
			break
		OS.delay_msec(4)
		await process_frame
	_expect(drained.call(), "Stopped WAV playbacks drain before the test exits")
