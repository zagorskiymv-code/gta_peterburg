extends SceneTree

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	change_scene_to_file("res://scenes/world/petersburg_district.tscn")
	await scene_changed
	await physics_frame
	var chunks := current_scene.get_node("CityRenderChunks")
	var camera := root.get_camera_3d()
	var stationary := camera.global_position
	var resident: int = chunks.resident_chunk_count()
	if chunks._stream_records.is_empty():
		push_error("Streaming test needs a writable --proxy-cache directory")
		quit(2)
		return
	var model: GeometryInstance3D = chunks._stream_records[0].sources[0]
	var before := model.visibility_parent
	camera.add_to_group(&"interior_camera")
	camera.global_position = Vector3(3000, 4, 3000)
	chunks._process(0.016)
	_expect(chunks.resident_chunk_count() == resident, "Interior camera keeps the street resident")
	camera.remove_from_group(&"interior_camera")
	chunks._process(0.016)
	_expect(chunks.resident_chunk_count() < resident, "Teleport releases offscreen HLOD resources")
	_expect(chunks.resident_chunk_count() >= resident - chunks.STREAM_BUDGET, "Unload publication is bounded per frame")
	for frame in chunks.chunk_count():
		if model.visibility_parent.is_empty():
			break
		chunks._process(0.016)
	_expect(model.visibility_parent.is_empty() and model.is_inside_tree(),
			"Original facade remains available when the HLOD mesh is released")
	var space := camera.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(Vector3(0, 3, -10), Vector3(0, -0.5, -10), 1)
	_expect(not space.intersect_ray(query).is_empty(), "Road collider survives visual streaming")
	camera.global_position = stationary
	var deadline := Time.get_ticks_msec() + 8000
	while model.visibility_parent != before and Time.get_ticks_msec() < deadline:
		chunks._process(0.016)
		var pending := 0
		for record in chunks._stream_records:
			pending += int(record.pending)
		_expect(pending <= chunks.STREAM_BUDGET, "ResourceLoader obeys the concurrent request budget")
		await process_frame
	_expect(model.visibility_parent == before, "Returning after a teleport restores the HLOD dependency")
	print("PERFORMANCE STREAMING: %d failures" % _failures)
	quit(int(_failures > 0))


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)
