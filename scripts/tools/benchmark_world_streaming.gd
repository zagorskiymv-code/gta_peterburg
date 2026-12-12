extends SceneTree
## Identical harness on both revisions. Measures GDScript + Godot CPU calls, not frame/GPU time.
## --fixed-fps 60 --script res://scripts/tools/benchmark_world_streaming.gd --
## --cycles=3 --proxy-cache=<empty directory> --output=<result.json>
const District := preload("res://scenes/world/petersburg_district.tscn")
const Chunks := preload("res://scripts/world/city_render_chunks.gd")
const Preferences := preload("res://scripts/ui/game_preferences.gd")

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _option(key: String, fallback: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(key + "="):
			return arg.trim_prefix(key + "=")
	return fallback


func _expect(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		if failures <= 8:
			push_error(label)


func _run() -> void:
	var cycles := []
	var count := clampi(int(_option("--cycles", "3")), 1, 20)
	for cycle in count:
		seed(1660)
		var mark := Time.get_ticks_usec()
		var district := District.instantiate()
		district.set_meta(&"performance_preferences", Preferences.new())
		district.set_meta(&"performance_benchmark", true)
		root.add_child(district)
		current_scene = district
		var data := {"cycle": cycle, "instantiate_ready_us": Time.get_ticks_usec() - mark,
				"ready_bytes": OS.get_static_memory_usage()}
		var chunks := district.get_node("CityRenderChunks") as Chunks
		chunks.set_process(false)
		if chunks._stream_records.size() != chunks.chunk_count() or chunks.chunk_count() == 0:
			push_error("Use a writable --proxy-cache with enough free slots.")
			quit(2)
			return
		var camera := root.get_camera_3d()
		await _settle(chunks, camera, true)
		_survey(district, data)
		_dependencies(chunks, data)
		_routes(chunks, data)
		_doors(district, chunks, camera, data)
		await _teleport(chunks, camera, data)
		current_scene = null
		mark = Time.get_ticks_usec()
		district.free()
		data.close_us = Time.get_ticks_usec() - mark
		await process_frame
		data.closed_bytes = OS.get_static_memory_usage()
		cycles.append(data)
		print("WORLD CYCLE ", cycle + 1, ": ", data)
	# Drain outstanding one-shot door audio before closing the engine.
	await create_timer(0.1).timeout
	var result := {"engine": Engine.get_version_info().string, "display": DisplayServer.get_name(),
			"cycles": cycles, "failures": failures}
	var save := FileAccess.open(_option("--output", "user://world-streaming.json"), FileAccess.WRITE)
	if not save:
		quit(2)
		return
	save.store_string(JSON.stringify(result, "\t") + "\n")
	save.close()
	print("WORLD STREAMING: ", failures, " failures")
	quit(int(failures > 0))


# Re-run the two independent, read-only construction passes on the finished
# district. Post-build props are present on BOTH revisions, so these durations
# measure kernel cost, not an extra contribution to instantiate_ready_us.
func _survey(district: Node, data: Dictionary) -> void:
	var survey: Dictionary = district.get_meta(&"ap4_street_survey")
	var life := preload("res://scripts/world/authentic_street_life.gd").new()
	var collector := Chunks.new()
	district.add_child(collector)
	var tiles := {}
	var mark := Time.get_ticks_usec()
	for name_root in Chunks.STATIC_ROOTS:
		var region := district.get_node_or_null(name_root)
		if region:
			collector._collect(region, tiles, name_root == "BackgroundCity")
	data.classify_us = Time.get_ticks_usec() - mark
	var names := PackedStringArray()
	for group in [collector._street_details, collector._vegetation, collector._skyline]:
		names.append(str(group.size()))
		for instance in group:
			names.append(str(district.get_path_to(instance)))
	data.classification_sha256 = "\n".join(names).sha256_text()
	collector.free()
	mark = Time.get_ticks_usec()
	var obstacles := life._obstacles(district, survey.court_uses)
	data.court_obstacles_us = Time.get_ticks_usec() - mark
	data.placement_sha256 = var_to_str([obstacles, survey.fittings]).sha256_text()


func _dependencies(chunks: Chunks, data: Dictionary) -> void:
	var paths := {}
	var buffers := HashingContext.new()
	buffers.start(HashingContext.HASH_SHA256)
	var total := 0
	var hidden := 0
	var transforms := 0
	var states := PackedStringArray()
	for record in chunks._stream_records:
		var proxy := record.proxy as MeshInstance3D
		for source: GeometryInstance3D in record.sources:
			var path := source.get_path_to(proxy)
			_expect(source.visibility_parent == path, "Original HLOD dependency")
			paths[path] = true
			total += 1
			hidden += int(not source.visible)
			states.append(str([chunks.get_path_to(source), path, source.visible, source.layers,
					source.cast_shadow, source.transform, source.visibility_range_end]))
			if source is MultiMeshInstance3D and source.get_parent() == chunks:
				transforms += source.multimesh.instance_count
				if DisplayServer.get_name() != "headless":
					buffers.update(source.multimesh.buffer.to_byte_array())
	data.batch_sha256 = buffers.finish().hex_encode() if DisplayServer.get_name() != "headless" else null
	data.merge({"chunks": chunks.chunk_count(), "sources": total, "paths": paths.size(),
			"hidden": hidden, "batch_transforms": transforms, "source_sha256": "\n".join(states).sha256_text()})
	var times := []
	for trial in 6:
		var mark := Time.get_ticks_usec()
		for record in chunks._stream_records:
			chunks._set_dependencies(record, false)
			chunks._set_dependencies(record, true)
		times.append(Time.get_ticks_usec() - mark)
	data.relink_all_us = times


func _routes(chunks: Chunks, data: Dictionary) -> void:
	var route := PackedVector3Array()
	for i in 96:
		route.append(Vector3(4.0, 1.9, 80.0 - 3.4 * i))
	for i in 72:
		route.append(Vector3(-80.0 + 3.5 * i, 2.0, -219.0))
	route.append_array(PackedVector3Array([Vector3(1000,2,0), Vector3(-980,2,420), Vector3(0,2000,0)]))
	var expected := PackedStringArray()
	for profile in 4:
		chunks.set_profile(profile)
		var checks := route.duplicate()
		for proxy in chunks._proxies:
			for delta in [-0.01, 0.0, 0.01]:
				checks.append(proxy.global_position + Vector3.RIGHT * (proxy.visibility_range_end + 180.0 + delta))
		for pos in checks:
			chunks._last_camera = pos
			chunks._prefetch_camera = pos + Vector3.FORWARD * 30.0
			chunks._queue_streaming(pos)
			var release := []
			for record in chunks._stream_records:
				var proxy := record.proxy as MeshInstance3D
				if proxy.global_position.distance_to(pos) > proxy.visibility_range_end + 180.0:
					release.append(proxy.name)
			_expect(chunks._release_queue.map(func(r: Dictionary): return r.proxy.name) == release,
					"Release set and order at %s" % pos)
			expected.append(str(release))
	data.release_sha256 = "\n".join(expected).sha256_text()
	data.route_queries = expected.size()
	chunks.set_profile(1)
	var times := []
	for trial in 6:
		var mark := Time.get_ticks_usec()
		for step in 8:
			for pos in route:
				chunks._queue_streaming(pos)
		times.append(Time.get_ticks_usec() - mark)
	data.scan_us = times
	data.scans_per_trial = route.size() * 8
	chunks._last_stream_scan = Vector3.INF
	chunks._camera_sampled = false


func _doors(district: Node, chunks: Chunks, camera: Camera3D, data: Dictionary) -> void:
	var interior = district.get_node("DistrictInteriors")
	var player := district.get_node("PlayerSpawn/Player") as Node3D
	var origin := player.global_position
	var times := []
	for trial in 4:
		var mark := Time.get_ticks_usec()
		for step in 1000:
			interior._physics_process(1.0 / 60)
		times.append(Time.get_ticks_usec() - mark)
	data.portal_1000_ticks_us = times
	var samples := 0
	for portal in interior._portals:
		interior._set_inside(portal.marker.get_parent() if portal.inside else null)
		for angle in 8:
			var direction := Vector3.RIGHT.rotated(Vector3.UP, angle * PI / 4)
			for edge in [-0.001, 0.0, 0.001]:
				player.global_position = portal.marker.global_position + direction * (interior.INTERACTION_RADIUS + edge)
				var nearest = null
				var dist: float = interior.INTERACTION_RADIUS * interior.INTERACTION_RADIUS
				for candidate in interior._portals:
					if candidate.inside != portal.inside:
						continue
					var d := player.global_position.distance_squared_to(candidate.marker.global_position)
					if d < dist:
						dist = d
						nearest = candidate
				interior._physics_process(1.0 / 60)
				_expect(interior._nearby == nearest, "Door interaction radius")
				samples += 1
	interior._set_inside(null)
	data.door_boundaries = samples
	var opened := 0
	for door in interior._portals:
		if door.inside:
			continue
		player.global_position = door.marker.global_position
		interior._physics_process(1.0 / 60)
		_expect(interior._nearby == door, "Street marker selection")
		interior._use_portal(door)
		_expect(camera.is_in_group(&"interior_camera"), "Interior camera installed")
		camera.global_position += Vector3.UP * 2000
		chunks._process(1.0 / 60)
		camera.global_position -= Vector3.UP * 2000
		_expect(chunks.resident_chunk_count() == chunks.chunk_count(), "Interior retains street")
		interior._physics_process(1.0 / 60)
		var exit = interior._portals[door.destination]
		_expect(interior._nearby == exit, "Exit marker selection")
		interior._use_portal(exit)
		opened += 1
	player.global_position = origin
	data.room_round_trips = opened


func _settle(chunks: Chunks, camera: Camera3D, resident: bool) -> void:
	var target := chunks.chunk_count() if resident else 0
	var deadline := Time.get_ticks_msec() + 15000
	while Time.get_ticks_msec() < deadline:
		var before := chunks.resident_chunk_count()
		chunks._process(1.0 / 60)
		_expect(chunks._pending_loads.size() <= chunks.STREAM_BUDGET, "Outstanding requests exceeded budget")
		_expect(absi(before - chunks.resident_chunk_count()) <= chunks.STREAM_BUDGET, "Handoff budget")
		if chunks.resident_chunk_count() == target and chunks._pending_loads.is_empty():
			return
		if DisplayServer.get_name() == "headless":
			# Isolate polling from live gameplay in the engine's dummy renderer.
			OS.delay_usec(200)
		else:
			await process_frame
	_expect(false, "Camera %s failed to settle at %s" % [camera.global_position, target])


func _teleport(chunks: Chunks, camera: Camera3D, data: Dictionary) -> void:
	var eye := Camera3D.new()
	current_scene.add_child(eye)
	eye.make_current()
	eye.global_position = Vector3(3000, 4, 3000)
	await _settle(chunks, eye, false)
	for record in chunks._stream_records:
		for source: GeometryInstance3D in record.sources:
			_expect(source.visibility_parent.is_empty(), "Far-away source fallback")
	var load_order := PackedStringArray()
	for pos in [Vector3(4,2,-60), Vector3(22,3,-224), Vector3(-47,3,-107), Vector3(400,3,0), Vector3(-500,3,-200)]:
		chunks._last_camera = pos
		for forward in [Vector3.FORWARD, Vector3.BACK, Vector3.LEFT, Vector3.RIGHT]:
			chunks._prefetch_camera = pos + forward * 30.0
			chunks._queue_streaming(pos)
			var ordered := []
			for record in chunks._stream_records:
				var proxy := record.proxy as MeshInstance3D
				var d := minf(proxy.global_position.distance_to(pos), proxy.global_position.distance_to(chunks._prefetch_camera))
				if d < proxy.visibility_range_end + 120.0:
					ordered.append([d, proxy.name])
			ordered.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
			_expect(ordered.map(func(r: Array): return r[1]) == chunks._load_queue.map(func(r: Dictionary): return r.proxy.name), "Forecast order")
			load_order.append(str(ordered))
	data.load_sha256 = "\n".join(load_order).sha256_text()
	eye.global_position = Vector3(4, 2, -60)
	chunks._process(1.0 / 60)
	_expect(not chunks._pending_loads.is_empty(), "Return starts loading")
	eye.global_position = Vector3(-3000, 2, 1800)
	await _settle(chunks, eye, false)
	_expect(chunks.resident_chunk_count() == 0, "Stale work not published")
	eye.global_position = Vector3(4, 2, -60)
	await _settle(chunks, eye, true)
	for turn in 120:
		eye.rotate_y(PI * 0.9)
		chunks._process(1.0 / 60)
		_expect(chunks.resident_chunk_count() == chunks.chunk_count(), "Rapid turns keep HLOD")
	for record in chunks._stream_records:
		for source: GeometryInstance3D in record.sources:
			_expect(source.visibility_parent == source.get_path_to(record.proxy), "Re-entry link")
	data.publications = chunks.streaming_stats().publications
	camera.make_current()
	eye.free()
