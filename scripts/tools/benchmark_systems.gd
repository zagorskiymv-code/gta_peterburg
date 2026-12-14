extends SceneTree

## Component timings only; not a renderer / FPS measurement. Use a fresh process.
## godot --headless --fixed-fps 60 --path . --script res://scripts/tools/benchmark_systems.gd -- --output=user://systems.json
const Library = preload("res://scripts/audio/audio_library.gd")
const Plan = preload("res://scripts/ui/district_map_plan.gd")
const Period = preload("res://scripts/ui/period_theme.gd")
const Actor := preload("res://scenes/npc/citizen_npc.tscn")
const Wardrobe = preload("res://scripts/npc/citizen_wardrobe.gd")
const Rig = preload("res://scripts/player/hero_rig.gd")
const Dial = preload("res://scripts/ui/vehicle_instrument.gd")
const POSES := 360
const DIAL_FRAMES := 10000
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(valid: bool, note: String) -> void:
	if not valid:
		_failures += 1
		push_error(note)


func _hash_context() -> HashingContext:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	return ctx


func _hash_mesh(ctx: HashingContext, mesh: ArrayMesh) -> int:
	var total := 0
	for surface in mesh.get_surface_count():
		ctx.update(var_to_bytes(mesh.surface_get_arrays(surface)))
		total += mesh.surface_get_array_len(surface)
	return total


func _audio() -> Dictionary:
	# First lookup, all procedural keys. Measure lookup only, not PCM readback.
	var library := Library.new()
	var keys := Library.ENGINE_PULSES.keys() + Library.FOLEY.keys() + [&"street_fiddle"]
	for key in Library.LOOPS:
		if key not in Library.BEDS:
			keys.append(key)
	for kind in ["step/", "hoof/"]:
		for material in Library.MATERIALS:
			keys.append(StringName(kind + material))
	var calls := {}
	var ctx := _hash_context()
	var total := 0
	var bytes := 0
	var variants := 0
	for key in keys:
		var start := Time.get_ticks_usec()
		var event := library.get_event(key)
		var cost := Time.get_ticks_usec() - start
		calls[key] = cost
		total += cost
		_check(event != null and event == library.get_event(key), "Uncached event: " + String(key))
		for stream: AudioStreamWAV in event.variants:
			var pcm := stream.data
			ctx.update(var_to_bytes([key, stream.stereo, stream.format, stream.mix_rate,
					stream.loop_mode, stream.loop_begin, stream.loop_end, pcm]))
			bytes += pcm.size()
			variants += 1
	return {"first_lookup_us": calls, "total_us": total, "variants": variants,
		"bytes": bytes, "all_streams_sha256": ctx.finish().hex_encode()}


func _map(world: Node3D) -> Dictionary:
	var samples := []
	var reference := ""
	var counts := []
	for i in 6:
		var plan := Plan.new()
		root.add_child(plan)
		var start := Time.get_ticks_usec()
		plan.build(world, Period.typeface())
		var cost := Time.get_ticks_usec() - start
		var ctx := _hash_context()
		for layer in plan._layers:
			var size := _hash_mesh(ctx, layer)
			if i == 0:
				counts.append(size)
		ctx.update(var_to_bytes(plan._sites))
		var digest := ctx.finish().hex_encode()
		if i == 0:
			reference = digest
		else:
			_check(reference == digest, "Nondeterministic plan")
			samples.append(cost)
		plan.free()
	_check(counts.size() == 6 and counts.min() > 0, "Missing map layers")
	return {"build_us": samples, "vertices": counts, "layers_sha256": reference}


func _costumes() -> Dictionary:
	var actors := get_nodes_in_group(&"street_citizens")
	var actors_hash := _hash_context()
	var shells := {}
	var skins := {}
	var size := 0
	for actor in actors:
		var garment := actor.visual.get_node("HumanoidSkeleton/TailoredCostume") as MeshInstance3D
		if not shells.has(garment.mesh):
			size += _hash_mesh(actors_hash, garment.mesh)
			shells[garment.mesh] = true
		skins[garment.skin] = true
	_check(actors.size() == 96 and skins.size() == actors.size() and shells.size() < actors.size(),
			"Independent skins, shared outfits and full roster required")
	return {"residents": actors.size(), "skins": skins.size(), "shells": shells.size(),
		"unique_vertices": size, "surfaces_sha256": actors_hash.finish().hex_encode()}


func _pose(actor: Node3D, ctx: HashingContext = null) -> void:
	var visual: Node3D = actor.visual
	var rig := visual.get_node("HumanoidSkeleton") as Rig
	for i in POSES:
		var speed := 1.28 if i < 120 else (4.05 if i < 240 else 0.0)
		visual.animate(1.0 / 60, Vector3.FORWARD * speed / 60.0, Vector3.ZERO,
				i < 180 or i > 209, Vector3.UP, 0., speed > 2., actor.stride_scale)
		if ctx:
			for bone in rig.get_bone_count():
				ctx.update(var_to_bytes(rig.get_bone_pose(bone)))


func _tailor() -> Dictionary:
	var times := []
	var cycles := []
	var sync := []
	var ctx := _hash_context()
	for trial in 5:
		# Force cold assembly, keeping the same immutable templates after warmup.
		Rig._tailored_shells.clear()
		var actors: Array[Node3D] = []
		var start := Time.get_ticks_usec()
		for outfit in Wardrobe.PRESETS:
			var actor := Actor.instantiate()
			actor.name = "Fitting%d" % outfit
			actor.outfit = outfit
			actor.variation_seed = 31 + outfit
			root.add_child(actor)
			actor.set_physics_process(false)
			actors.append(actor)
		times.append(Time.get_ticks_usec() - start)
		var rig := actors[0].visual.get_node("HumanoidSkeleton") as Rig
		start = Time.get_ticks_usec()
		for iteration in 4000:
			rig.sync_pose()
		sync.append(Time.get_ticks_usec() - start)
		start = Time.get_ticks_usec()
		for actor in actors:
			_pose(actor, ctx if trial == 0 else null)
		if trial:
			cycles.append(Time.get_ticks_usec() - start)
		for actor in actors:
			actor.free()
	return {"outfits": Wardrobe.PRESETS.size(), "cold_shells_us": times, "sync_4000_us": sync,
		"animate_us": cycles, "frames_per_outfit": POSES, "poses_sha256": ctx.finish().hex_encode()}


func _dial() -> Dictionary:
	var dial := Dial.new()
	var times := []
	for trial in 6:
		var start := Time.get_ticks_usec()
		for i in DIAL_FRAMES:
			dial.show_condition(2, 1.0 - float(i) / DIAL_FRAMES, 0.85, true, false)
		if trial:
			times.append(Time.get_ticks_usec() - start)
	_check(dial._status == "2  ·  85%" and dial._warning == "МАЛО ТОПЛИВА", "Dial threshold")
	dial.free()
	return {"updates": DIAL_FRAMES, "condition_us": times}


func _run() -> void:
	var output := "user://systems.json"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			output = arg.trim_prefix("--output=")
	var result := {"version": Engine.get_version_info().string, "cpu": OS.get_processor_name()}
	var start := Time.get_ticks_usec()
	change_scene_to_file(ProjectSettings.get_setting("application/run/world_scene"))
	await scene_changed
	result.scene_us = Time.get_ticks_usec() - start
	for i in 4:
		await physics_frame
	result.costumes = _costumes()
	result.map = _map(current_scene)
	current_scene.queue_free()
	await process_frame
	await process_frame
	result.audio = _audio()
	result.tailor = _tailor()
	result.dial = _dial()
	result.failures = _failures
	var file := FileAccess.open(output, FileAccess.WRITE)
	if file == null:
		push_error("Cannot write " + output)
		quit(1)
		return
	file.store_string(JSON.stringify(result, "  ") + "\n")
	file.close()
	print("SYSTEMS: ", JSON.stringify(result))
	quit(int(_failures != 0))
