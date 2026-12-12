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


func _directional_step(travel: Vector3) -> void:
	# Same aligned-facing path used by citizens and the player in directed movement.
	actor.respawn_at(Vector3(0, 0, 0))
	visual.rotation.y = 0.0
	var dt := 1.0 / hz
	var highest_projection := -INF
	var minimum_span := INF
	for i in 3 * hz:
		var motion := travel * 0.90 * dt
		actor.position += motion
		visual.animate(dt, motion, Vector3.FORWARD, true, Vector3.UP, 0.0, false, 1.0, true, true)
		if i < hz:
			continue
		var separation := visual.ankles[1].global_position - visual.ankles[0].global_position
		minimum_span = minf(minimum_span, separation.x)
		for side in 2:
			var cycle := fposmod(visual.phase + side * 0.5, 1.0)
			if cycle < 0.04:
				var rel := visual.ankles[side].global_position - actor.global_position
				rel.x -= (-1.0 if side == 0 else 1.0) * Visual.WALK_HALF_WIDTH
				highest_projection = maxf(highest_projection, rel.dot(travel))
	print("DIRECTION axis=%s lead_mm=%.2f width_mm=%.2f" % [travel, highest_projection * 1000, minimum_span * 1000])
	_expect(highest_projection > 0.055, "Boot must lead along actual velocity, not fixed -Z")
	_expect(minimum_span >= 0.065, "Crossed ankles on short step")


func _run() -> void:
	_box(Vector3(0, -0.25, 0), Vector3(60, 0.5, 80))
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
	Input.action_release(&"sprint")
	Input.action_release(&"move_forward")
	await _wait(1.4)
	_expect(visual.is_motion_settled(), "Stance never recovers")
	actor.set_physics_process(false)
	_directional_step(Vector3.RIGHT)
	_directional_step(Vector3.BACK)
	print("HUMAN LOCOMOTION %d Hz: %d failures" % [hz, failures])
	quit(int(failures > 0))
