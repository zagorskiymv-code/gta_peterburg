extends SceneTree

## Compare the traffic fast path to the normal full pose (all bones and rein grips).
## Optional: append -- --pose-benchmark for CPU-only isolated pose timings.
const Citizen = preload("res://scripts/npc/citizen_npc.gd")
const DRIVER := preload("res://scenes/npc/citizen_npc.tscn")
const TICK := 1.0 / 60.0

var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _driver(fixture: Node3D, label: String) -> Citizen:
	var vehicle := AnimatableBody3D.new()
	vehicle.name = label
	fixture.add_child(vehicle)
	var actor := DRIVER.instantiate() as Citizen
	actor.name = "NPCDriver"
	vehicle.add_child(actor)
	actor.seat_in(vehicle, Vector3.ZERO)
	return actor


func _run() -> void:
	var fixture := Node3D.new()
	root.add_child(fixture)
	var driver := _driver(fixture, "Optimized")
	var reference := _driver(fixture, "Reference")
	reference.visual.cache_driver_pose = false
	_expect(driver.visual.cache_driver_pose and not driver.is_physics_processing(), "Traffic occupant opts in, seated physics unchanged")
	for angle: float in [0.0, 0.0, 0.000002, 0.1, -0.5, 0.42, 0.42, 0.0]:
		_sample(driver, reference, angle)
	# Damage animation and other explicit poses must invalidate the complete base,
	# even when normal steering before/after them has exactly the same angle.
	driver.visual.react_to_damage(Vector3(0.35, 0, 0.65), true)
	reference.visual.react_to_damage(Vector3(0.35, 0, 0.65), true)
	for frame in 30:
		_sample(driver, reference, 0.0)
	driver.visual.pose_carriage_passenger(0.13, TICK)
	reference.visual.pose_carriage_passenger(0.13, TICK)
	_sample(driver, reference, 0.0)
	if "--pose-benchmark" in OS.get_cmdline_user_args():
		for turning in [false, true]:
			for repeat in 5:
				# Alternate the order to avoid consistently warming one path first.
				var a: int
				var b: int
				if repeat % 2 == 0:
					a = _timing(reference, turning)
					b = _timing(driver, turning)
				else:
					b = _timing(driver, turning)
					a = _timing(reference, turning)
				print("POSE us / 4000 updates turning=%s sample=%d full=%d optimized=%d" % [turning, repeat, a, b])
	driver.exit_vehicle(fixture, Vector3.ZERO, Vector3.BACK)
	_expect(not driver.visual.cache_driver_pose, "Exiting restores normal animation")
	fixture.queue_free()
	await process_frame
	print("TRAFFIC DRIVER POSE: %d failures" % failures)
	quit(int(failures > 0))


func _sample(driver: Citizen, reference: Citizen, angle: float) -> void:
	driver.visual.pose_seated(angle, TICK)
	reference.visual.pose_seated(angle, TICK)
	var rig := driver.visual.get_node("HumanoidSkeleton") as Skeleton3D
	var other := reference.visual.get_node("HumanoidSkeleton") as Skeleton3D
	for i in rig.get_bone_count():
		_expect(rig.get_bone_global_pose(i).is_equal_approx(other.get_bone_global_pose(i)),
				"Full pose mismatch: %s @ %f" % [rig.get_bone_name(i), angle])
	for i in 2:
		_expect(driver.visual.rein_grip(i).global_transform.is_equal_approx(
				reference.visual.rein_grip(i).global_transform), "Rein grip differs on side %d" % i)


func _timing(driver: Citizen, turning: bool) -> int:
	var begin := Time.get_ticks_usec()
	for i in 4000:
		driver.visual.pose_seated(sin(i * .05) * .55 if turning else 0.0, TICK)
	return Time.get_ticks_usec() - begin


func _expect(value: bool, label: String) -> void:
	if not value:
		failures += 1
		push_error(label)
