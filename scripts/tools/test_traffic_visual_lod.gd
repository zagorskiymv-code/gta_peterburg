extends SceneTree

const Agent = preload("res://scripts/systems/traffic_agent.gd")
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var scene := Node3D.new()
	root.add_child(scene)
	var camera := Camera3D.new()
	scene.add_child(camera)
	camera.current = true
	var agent := Agent.new()
	scene.add_child(agent)
	agent.set_physics_process(false)
	await _place_agent(agent, 215.0) # Well behind a camera looking along -Z.
	var carriage_ticks := 0
	for tick in 16:
		await physics_frame
		_expect(not agent.visual_update_due(true), "A distant Victoria behind the view plane skips its rig")
		carriage_ticks += int(agent.visual_update_due())
	_expect(carriage_ticks == 4, "Non-opted-in carriage keeps its normal far cadence")
	camera.rotation.y = PI
	_expect(agent.visual_update_due(true), "Turning the camera republishes the accumulated wheel pose immediately")
	var visible_ticks := 0
	for tick in 16:
		await physics_frame
		visible_ticks += int(agent.visual_update_due(true))
	_expect(visible_ticks == 4, "Visible far rig keeps the original distance tier")
	camera.rotation.y = 0.0
	await _place_agent(agent, 160.0) # Behind, but still inside the largest city shadow radius.
	var shadow_ticks := 0
	for tick in 16:
		await physics_frame
		shadow_ticks += int(agent.visual_update_due(true))
	_expect(shadow_ticks == 4, "A nearby off-camera caster keeps its normal cadence")
	await _place_agent(agent, 8.0)
	# Cover every phase of the far tier so a single fortunate instance ID cannot pass.
	for frame in 4:
		await physics_frame
		_expect(agent.visual_update_due(true), "Close transport retains per-tick animation from either side")
	print("TRAFFIC VISUAL LOD: %d failures" % failures)
	quit(int(failures > 0))


func _place_agent(agent: Agent, z: float) -> void:
	# AnimatableBody3D.sync_to_physics applies a requested transform on the next
	# server step. An immediate read still sees the previous location.
	agent.position.z = z
	await physics_frame
	await physics_frame
	_expect(is_equal_approx(agent.global_position.z, z), "Test vehicle reached its intended distance")


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)
