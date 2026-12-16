extends SceneTree

## godot --headless --fixed-fps 60 --script res://scripts/tools/test_human_crowd.gd
## Real CharacterBody/Jolt steps on the same Citizen scene used by the district.
const Citizen = preload("res://scripts/npc/citizen_npc.gd")
const Gait = preload("res://scripts/npc/gait_profile.gd")
const Outfit = preload("res://scripts/npc/citizen_wardrobe.gd").Outfit
const Motion = preload("res://scripts/player/hero_animation.gd")
const Foot = preload("res://scripts/player/human_foot_placement.gd")
const Agent = preload("res://scripts/systems/traffic_agent.gd")
const SCENE := preload("res://scenes/npc/citizen_npc.tscn")

var _world: Node3D
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(1660)
	var original_rate := Engine.physics_ticks_per_second
	var brake_times := PackedFloat32Array()
	for rate in [30, 60, 120]:
		Engine.physics_ticks_per_second = rate
		await _arena()
		brake_times.append(await _brake(rate))
		await _arena()
		await _pass(rate)
		await _arena()
		await _walk_in_long_clothes(rate)
	Engine.physics_ticks_per_second = original_rate
	brake_times.sort()
	_expect(brake_times[-1] - brake_times[0] < 0.065, "Braking time agrees across tick rates")
	await _arena()
	await _obstacle()
	await _arena()
	await _parallel()
	await _arena()
	await _vehicle()
	await _arena()
	await _attention()
	await _arena()
	await _story()
	await _arena()
	await _automatic_lod()
	await _arena()
	await _crowd()
	await _arena()
	await _settled_wake()
	print("HUMAN CROWD: %d failures" % _failures)
	quit(int(_failures > 0))


func _arena() -> void:
	if is_instance_valid(_world):
		_world.queue_free()
		await process_frame
	_world = Node3D.new()
	_world.name = "CrowdTest"
	root.add_child(_world)
	_box(Vector3(0, -0.1, 0), Vector3(64, 0.2, 64))


func _box(origin: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.position = origin
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	collision.shape = box
	body.add_child(collision)
	_world.add_child(body)


func _person(label: String, identity: int, start: Vector3, end := Vector3.INF,
		outfit := Outfit.DEFAULT) -> Citizen:
	var actor: Citizen = SCENE.instantiate()
	actor.name = label
	actor.outfit = outfit
	actor.variation_seed = identity
	actor.position = start + Vector3.UP * 0.035
	actor.activity_radius = 100.0
	actor.crowd_lod = true
	actor.wait_time = 0.0
	if end.is_finite():
		var path := Path3D.new()
		path.curve = Curve3D.new()
		path.curve.add_point(start)
		path.curve.add_point(end)
		_world.add_child(path)
		actor.route = path
		actor._waypoint = 1
		actor._last_stop = 0
		actor.rotation.y = atan2(start.x - end.x, start.z - end.z)
	_world.add_child(actor)
	return actor


func _brake(rate: int) -> float:
	var walker := _person("SoftStop", 343, Vector3.BACK * 6, Vector3.FORWARD * 7)
	for frame in rate:
		await physics_frame
	var before := walker.velocity.slide(Vector3.UP).length()
	walker.pause_for_city(1.5)
	var previous := before
	var largest := 0.0
	var ticks := 0
	for frame in rate:
		await physics_frame
		var now := walker.velocity.slide(Vector3.UP).length()
		largest = maxf(largest, previous - now)
		ticks += 1
		previous = now
		if now < 0.0001:
			break
	_expect(before > 1.1 and previous < 0.0001 and largest * rate <= 4.55, "Gradual stop at %d Hz" % rate)
	print("BRAKE %d Hz %.3f m/s in %.3f s max %.3f m/s²" % [rate, before, float(ticks) / rate, largest * rate])
	return float(ticks) / rate


func _pass(rate: int) -> void:
	var a := _person("Outward", 71, Vector3.BACK * 4, Vector3.FORWARD * 6)
	var b := _person("Homeward", 43, Vector3.FORWARD * 4, Vector3.BACK * 6)
	var closest := INF
	var greatest_step := 0.0
	var previous := a.position
	var a_shift := 0.0
	var b_shift := 0.0
	for frame in rate * 10:
		await physics_frame
		var offset := a.position - b.position
		closest = minf(closest, offset.slide(Vector3.UP).length())
		a_shift = maxf(a_shift, a.position.x)
		b_shift = maxf(b_shift, -b.position.x)
		greatest_step = maxf(greatest_step, (a.position - previous).slide(Vector3.UP).length())
		previous = a.position
		if a._last_stop == 1 and b._last_stop == 1:
			break
	print("PASS %d Hz min %.3f m side %.3f %.3f end %s %s" % [rate, closest, a_shift, b_shift, a.position, b.position])
	_expect(closest >= 0.70 and a_shift >= 0.30 and b_shift >= 0.30, "Clear reciprocal pass at %d Hz" % rate)
	_expect(a._last_stop == 1 and b._last_stop == 1 and greatest_step * rate < 1.8, "Reach both ends without warping")
	_expect(absf(a.position.x) < 0.1 and absf(b.position.x) < 0.1, "Return to authored pavement")


func _walk_in_long_clothes(rate: int) -> void:
	# Actual wardrobe, steering and skeleton; measure phase against travel,
	# not just the nominal speed or a static outfit coefficient.
	for cut in [Outfit.TOWNSWOMAN, Outfit.MERCHANT, Outfit.OVERCOAT]:
		var walker := _person("Hem%d" % cut, 91 + cut, Vector3.BACK * 5, Vector3.FORWARD * 16, cut)
		walker.walk_speed = 1.28
		for tick in rate:
			await physics_frame
		var start := walker.position
		var visual := walker.visual
		var previous := visual.phase
		var cycles := 0.0
		var strikes := 0
		var gap := 0.0
		var slip := 0.0
		var anchors := [Vector3.ZERO, Vector3.ZERO]
		var pivots := Vector2i.ZERO
		for tick in rate * 2:
			await physics_frame
			cycles += fposmod(visual.phase - previous, 1.0)
			previous = visual.phase
			for leg in 2:
				if not visual._foot_placement.contacts[leg].is_empty():
					strikes += 1
				var phase := fposmod(visual.phase + leg * 0.5, 1.0)
				if phase >= Motion.WALK_STANCE:
					pivots[leg] = 0
					continue
				var pivot := 1 if phase < Motion.WALK_STANCE * 0.5 else 2
				var point := visual.ankles[leg].to_global(Foot.HEEL if pivot == 1 else Foot.TOE)
				gap = maxf(gap, absf(point.y))
				if pivots[leg] == pivot:
					slip = maxf(slip, point.distance_to(anchors[leg]))
				else:
					anchors[leg] = point
					pivots[leg] = pivot
		var travel := walker.position.distance_to(start)
		var steps_per_minute := cycles * 60.0
		print("LONG WALK %d Hz outfit %d: %.1f steps/min, %.3f m, %d strikes, gap %.2f mm, slip %.3f mm" %
				[rate, cut, steps_per_minute, travel, strikes, gap * 1000.0, slip * 1000.0])
		_expect(travel > 2.3 and travel < 2.85 and steps_per_minute > 100.0 and steps_per_minute < 165.0,
				"Walk at a natural cadence without slowing the itinerary")
		_expect(strikes >= 3 and strikes <= 6 and gap < 0.012 and slip < 0.002, "Grounded garment stride")
		walker.set_city_pursuit(Vector3.FORWARD * 16)
		for tick in roundi(rate * 0.5):
			await physics_frame
		_expect(walker.gait_profile.kind == Gait.Kind.URGENT and is_equal_approx(
				walker.stride_scale, walker._wardrobe_stride * walker.gait_profile.stride),
				"Urgent pace restores the original cut")
		walker.queue_free()
		await physics_frame


func _obstacle() -> void:
	_box(Vector3(0, 0.5, 0), Vector3(0.34, 1.0, 0.34))
	var walker := _person("Post", 88, Vector3.BACK * 4, Vector3.FORWARD * 5)
	var clearance := INF
	for frame in 550:
		await physics_frame
		clearance = minf(clearance, walker.position.slide(Vector3.UP).length())
		if walker._last_stop == 1:
			break
	print("FURNITURE min %.3f m end %s" % [clearance, walker.position])
	_expect(walker._last_stop == 1 and clearance > 0.51, "Go around a post and rejoin the route")


func _parallel() -> void:
	# Nevsky's neighbouring pavements are only 0.75 m apart. The standing
	# resident must not reserve an entire parallel through lane.
	var stationary := _person("Window", 11, Vector3(0.75, 0, -0.93))
	stationary.citizen_type = Citizen.CitizenType.SOLDIER
	var shopper := _person("Shopper", 12, Vector3.ZERO, Vector3.FORWARD * 5)
	var closest := INF
	for frame in 300:
		await physics_frame
		closest = minf(closest, (shopper.position - stationary.position).slide(Vector3.UP).length())
		if shopper._last_stop == 1:
			break
	_expect(shopper._last_stop == 1 and closest >= 0.74, "Parallel through lane stays open")


func _vehicle() -> void:
	var path := Path3D.new()
	path.curve = Curve3D.new()
	path.curve.add_point(Vector3(0, 0, 6))
	path.curve.add_point(Vector3(0, 0, -15))
	_world.add_child(path)
	var car := Agent.new()
	_world.add_child(car)
	car.setup(path, Agent.Profile.AUTOMOBILE)
	car.add_to_group(&"traffic_road_agents")
	# Reproducible approaching vehicle independent of the traffic controller's
	# own braking. Use its real footprint, speed and path frame.
	car.set_physics_process(false)
	car.speed = 3.0
	var walker := _person("Crossing", 912, Vector3.LEFT * 3.6, Vector3.RIGHT * 5)
	var noticed := false
	var gap := INF
	for frame in 650:
		car.global_position.z = 6.0 - 3.0 * frame / 60.0
		await physics_frame
		if walker._spacing.traffic_hazard and walker.velocity.length() < 0.18 and car.position.z > 0.0:
			noticed = true
		if absf(car.position.z) < 1.8:
			gap = minf(gap, -walker.position.x - 0.90)
		if walker._last_stop == 1:
			break
	print("TRAFFIC margin %.3f m noticed %s end %s" % [gap, noticed, walker.position])
	_expect(noticed and gap > 0.37 and walker._last_stop == 1, "Wait for approaching traffic then proceed")


func _attention() -> void:
	var speaker := _person("Speaker", 18, Vector3.ZERO)
	var listener := _person("Listener", 41, Vector3.RIGHT * 1.7)
	for frame in 10:
		await physics_frame
	# A transient partner is not necessarily a timed line of dialogue.
	# Check consecutive physics ticks *before* a gesture has a duration.
	speaker._partner = listener
	listener._partner = speaker
	speaker._attention_time = 3.0
	listener._attention_time = 3.0
	var observed := false
	for frame in 13:
		await physics_frame
		observed = observed or (speaker.state == Citizen.State.TALK and speaker._conversation_duration == 0.0)
		for actor in [speaker, listener]:
			var rig := actor.visual.get_node("HumanoidSkeleton") as Skeleton3D
			_expect(actor.visual.upper_body.transform.is_finite() and actor.visual.head.transform.is_finite(),
					"Untimed attention preserves finite driver transforms")
			for joint in rig.get_bone_count():
				var pose := rig.get_bone_pose(joint)
				_expect(pose.is_finite() and absf(pose.basis.determinant()) > 0.001,
						"Untimed attention preserves a usable pose")
	_expect(observed, "Exercised untimed mutual attention")
	speaker._begin_conversation(listener, 4.0, true)
	listener._begin_conversation(speaker, 4.0, false)
	var voice := 0.0
	var reply := 0.0
	var nod := 0.0
	var mouth := 0.0
	var eye_travel := 0.0
	for frame in 235:
		await physics_frame
		if frame == 5:
			_expect(absf(speaker.rotation.y) < 0.01 and speaker.visual.head.rotation.y < -0.09,
					"Gaze leads body on attention change")
		eye_travel = maxf(eye_travel, speaker.visual._eyes.position.length())
		if frame < 120:
			mouth = maxf(mouth, speaker.visual._portrait.get_blend_shape_value(1))
			voice = maxf(voice, maxf(speaker.visual.elbows[0].rotation.x, speaker.visual.elbows[1].rotation.x))
			nod = maxf(nod, absf(listener.visual.head.rotation.x))
		else:
			reply = maxf(reply, maxf(listener.visual.elbows[0].rotation.x, listener.visual.elbows[1].rotation.x))
	_expect(mouth > 0.5 and eye_travel > 0.0005 and eye_travel < 0.0021, "Speaker uses eyes and articulation")
	_expect(voice > 0.60 and reply > 0.60 and nod > 0.025, "Speaker gesture and listener nod alternate")
	_expect(-speaker.global_basis.z.dot(Vector3.RIGHT) > 0.98, "Body follows gaze")


func _story() -> void:
	var camera := Camera3D.new()
	_world.add_child(camera)
	camera.position = Vector3(1.4, 1.6, -3.0)
	camera.make_current()
	camera.add_to_group(&"district_explorer")
	var contact := preload("res://scenes/npc/baranov.tscn").instantiate() as CharacterBody3D
	_world.add_child(contact)
	var visual = contact.get_node("CharacterVisual")
	var start: float = visual.breath
	for i in 60:
		await physics_frame
	_expect(contact.position == Vector3.ZERO and not is_equal_approx(visual.breath, start)
			and visual.head.rotation.y < -0.2, "Fixed contact breathes and observes without moving quest anchor")
	contact.hide()
	for i in 15:
		await physics_frame
	var paused_breath: float = visual.breath
	for i in 30:
		await physics_frame
	_expect(visual.breath == paused_breath, "Hidden story contacts do not animate")


func _automatic_lod() -> void:
	var observer := Node3D.new()
	observer.add_to_group(&"district_explorer")
	_world.add_child(observer)
	var actor := _person("Tier", 416, Vector3.ZERO)
	actor.set_full_simulation_distance(15.0)
	var profile := actor.gait_profile
	for pair in [[6, 0], [13, 1], [26, 2], [52, 3], [70, 3], [55, 3], [19.4, 2], [8.7, 1], [6, 0]]:
		observer.position.z = pair[0]
		for frame in 16:
			await physics_frame
		_expect(actor.visual.character_lod == pair[1] and actor.visual._portrait_tier == pair[1]
				and actor.gait_profile == profile
				and actor.visible and actor._lod_sleeping == (pair[0] == 70),
				"Automatic LOD with hysteresis, no swaps at %s m" % pair[0])


func _crowd() -> void:
	var people: Array[Citizen] = []
	var phases := {}
	for i in 36:
		var start := Vector3(-24.5 + i * 1.40, 0, 4)
		var actor := _person("Walker%d" % i, 100 + i, start, start + Vector3.FORWARD * 18)
		actor.set_gait_kind(i % Gait.Kind.size())
		actor.benchmark_profile = true
		var profile := actor.gait_profile
		var copy := Gait.new(profile.kind, 100 + i)
		_expect(copy.phase_offset == profile.phase_offset and copy.width == profile.width and copy.stride == profile.stride,
				"Physical profile survives re-creation")
		phases[actor.visual.phase] = true
		people.append(actor)
	_expect(phases.size() == 36, "Distinct seeded phase offsets before walking")
	for frame in 30:
		await physics_frame
	Citizen.benchmark_usec = Vector4i.ZERO
	var failures := 0
	for level in [0, 1, 2, 3, 2, 1, 0]:
		for walker in people:
			walker.set_preview_lod(level)
		for frame in 40:
			await physics_frame
			for i in people.size():
				var npc := people[i]
				if npc.visual.character_lod != level or npc.gait_profile.kind != i % Gait.Kind.size() \
						or not npc.is_on_floor() or npc.velocity.length() < 0.65 or npc.get_position_delta().length() > 0.045:
					failures += 1
	_expect(failures == 0, "All 36 moving bodies retained through six tier changes: %d deviations" % failures)
	var cost := Citizen.benchmark_usec
	print("CROWD 36 actors 280 ticks: decision %.3f move %.3f pose %.3f ms/tick, %d move calls" %
			[cost.x / 280000.0, cost.y / 280000.0, cost.z / 280000.0, cost.w])
	_expect(cost.w == 36 * 280, "No population or simulation thinning")


func _settled_wake() -> void:
	var observer := Node3D.new()
	observer.add_to_group(&"district_explorer")
	observer.position.z = 90.0
	_world.add_child(observer)
	var actor := _person("Resting", 97, Vector3.ZERO)
	for frame in 36:
		await physics_frame
	_expect(actor._lod_sleeping and actor.is_on_floor() and actor.visual.is_motion_settled(),
			"Distant bystander settles before the wake test")
	var tick := 1.0 / Engine.physics_ticks_per_second
	observer.position = actor.position + Vector3.BACK * 60.01
	actor._talk_cooldown = 2.0 * tick
	actor._recovery_cooldown = tick * 0.5
	actor._lod_check = 4.0 * tick
	await physics_frame
	_expect(actor._lod_sleeping and is_equal_approx(actor._talk_cooldown, tick)
			and actor._recovery_cooldown == 0.0 and is_equal_approx(actor._lod_check, 3.0 * tick),
			"Sleeping actors still advance both cooldowns and their camera LOD clock")
	actor._apply_lod(0)
	actor._lod_check = tick
	await physics_frame
	_expect(actor.visual.character_lod == 3 and actor._lod_check > tick,
			"The exact deadline still runs camera LOD for a sleeping citizen")
	actor.set_preview_lod(1)
	await physics_frame
	_expect(actor.visual.character_lod == 1 and actor._lod_check == 0.0,
			"Preview LOD keeps its override and does not advance the automatic clock")
	actor.set_preview_lod(-1)
	var before := actor.position.x
	actor.velocity = Vector3.RIGHT * 0.5
	await physics_frame
	_expect(actor._lod_sleeping and actor.position.x > before and actor.velocity.x < 0.5,
			"External motion uses normal physics even beyond the wake radius")
	for frame in 18:
		await physics_frame
	for distance: float in [60.0, 68.0, 68.01]:
		observer.position = actor.position + Vector3.BACK * distance
		await physics_frame
		_expect(actor._lod_sleeping == (distance > 68.0), "Exact wake/sleep boundary at %s m" % distance)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr(message)
