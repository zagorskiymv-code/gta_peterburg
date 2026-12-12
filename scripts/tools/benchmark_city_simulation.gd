extends SceneTree

const Frames = preload("res://scripts/ui/frame_metrics.gd")
const Preferences = preload("res://scripts/ui/game_preferences.gd")
const Victoria = preload("res://scripts/vehicles/benz_victoria.gd")
const TrafficAgent = preload("res://scripts/systems/traffic_agent.gd")
const Citizen = preload("res://scripts/npc/citizen_npc.gd")
const DISTRICT := "res://scenes/world/petersburg_district.tscn"
const SCENARIOS := [
	["nevsky", Vector3(6, 2.4, -57), Vector3(0, 3.0, -117), 13, 0],
	["palace", Vector3(22, 3.0, -224), Vector3(16, 5, -263), 13, 0],
	["isaac", Vector3(-47, 3, -107), Vector3(-48, 17, -146), 13, 0],
	["neva", Vector3(-87.5, 2.1, -22), Vector3(-86, 2.2, 45), 13, 0],
	["park", Vector3(-52, 2.3, -240), Vector3(-70, 2.3, -240), 13, 0],
	["night", Vector3(-4, 2.1, -28), Vector3(0, 2.5, -70), 23, 0],
	["heavy_rain", Vector3(-86.2, 2.5, -25), Vector3(-95, 1.4, 8), 20, 2],
	["fast_road_camera", Vector3(0, 1.9, -35), Vector3(0, 2.0, -141), 13, 0],
	["crowd", Vector3(25, 2.2, -212), Vector3(23, 2.1, -245), 16, 0],
	["traffic", Vector3(-3.9, 2.6, -53), Vector3(2.2, 1.7, -99), 16, 0],
	["drive", Vector3(-2.2, 0.14, -35), Vector3(0, 0.0, -135), 13, 0],
	["interior_round_trip", Vector3(0, 2.2, -32), Vector3(0, 2.1, -75), 13, 0],
	["district_sweep", Vector3(2, 7.3, -45), Vector3(-82, 8.0, -181), 17, 0],
]

# Opt-in reviewer views; leave every previous benchmark command unchanged.
# The standard camera is parented to a spring arm; at observer eye height
# the frozen hero's hair and eyes can mask most of the view.
const HUMAN_VIEWS := {
	"nevsky": [Vector3(7.0, 1.87, -53.5), Vector3(9.0, 1.58, -70.0)],
	"crowd": [Vector3(-23.9, 1.78, -219.0), Vector3(-19.2, 1.34, -225.0)],
}
var _human_review := false
var _trace_frames := false
var _detached_camera := false
var _player: CharacterBody3D
var _camera: Camera3D
var _clock: Node
var _interior: Node
var _room: Node3D
var _entry: Vector3
var _using_room := false
var _vehicle: Victoria


func _initialize() -> void:
	_run.call_deferred()


func _option(key: String, fallback: String) -> String:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with(key + "="):
			return argument.trim_prefix(key + "=")
	return fallback


func _run() -> void:
	var warmup := maxi(2, int(_option("--warmup", "90")))
	var frames := maxi(2, int(_option("--frames", "240")))
	var mode := _option("--mode", "render")
	var preset := clampi(int(_option("--preset", "1")), 0, 4)
	_trace_frames = _option("--trace-frames", "0") == "1"
	_human_review = _option("--human-review", "0") == "1"
	_detached_camera = _option("--detached-camera", "0") == "1"
	var selected := _option("--scenario", "nevsky,crowd" if _human_review else "all").split(",")
	if _human_review:
		for label in selected:
			if not HUMAN_VIEWS.has(label):
				push_error("Human review supports nevsky,crowd only")
				quit(2)
				return
	var ablation := _option("--ablation", "none")
	if ablation not in ["none", "shadows", "occlusion", "half_scale", "physics", "pedestrians", "traffic", "pedestrian_animation"]:
		push_error("Unknown benchmark ablation: " + ablation)
		quit(2)
		return
	var repeat_count := maxi(1, int(_option("--repeats", "1")))
	var random_seed := int(_option("--seed", "1660"))
	var tile_size := clampf(float(_option("--tile-size", "48")), 24.0, 96.0)
	seed(random_seed)
	var headless := DisplayServer.get_name() == "headless"
	var preferences := Preferences.new()
	if mode == "comparison":
		preferences.use_preset(3)
		preferences.antialiasing = 0
		if preferences.get(&"npc_simulation_distance") != null:
			preferences.set(&"npc_simulation_distance", 24.0)
	else:
		preferences.use_preset(preset)
		if mode == "cpu" and not headless:
			preferences.scaling_method = 1
			preferences.render_scale = 0.5
	preferences.dynamic_resolution = false
	preferences.vsync = false
	var npc_range := _option("--npc-range", "")
	if not npc_range.is_empty():
		preferences.npc_simulation_distance = clampf(float(npc_range), 12.0, 40.0)
	preferences.shadow_distance = clampf(float(_option("--shadow-distance", str(preferences.shadow_distance))), 0.5, 1.0)
	preferences.shadow_quality = clampi(int(_option("--shadow-quality", str(preferences.shadow_quality))), 0, 3)
	var render_scale := _option("--render-scale", "")
	if not render_scale.is_empty() and mode != "comparison":
		preferences.render_scale = clampf(float(render_scale), 0.5, 1.0)
		if preferences.render_scale == 1.0:
			preferences.scaling_method = 0
	var load_start := Time.get_ticks_usec()
	var packed := load(DISTRICT) as PackedScene
	if packed == null:
		quit(1)
		return
	var scene := packed.instantiate()
	scene.set_meta(&"performance_benchmark", true)
	scene.set_meta(&"performance_preferences", preferences)
	scene.set_meta(&"performance_tile_size", tile_size)
	root.add_child(scene)
	current_scene = scene
	var load_ms := float(Time.get_ticks_usec() - load_start) / 1000.0
	_player = current_scene.get_node("PlayerSpawn/Player")
	_player.set_physics_process(false)
	_clock = current_scene.get_node("Lighting")
	_interior_setup()
	if _human_review or _detached_camera:
		# Lock the civil clock while measuring; leave stock timescales alone.
		_clock.set("day_duration", 1.0e12)
		var observer := Camera3D.new()
		observer.fov = _camera.fov
		scene.add_child(observer)
		observer.make_current()
		_camera = observer
		if _detached_camera:
			# World events have their own RNG. Keep gameplay systems enabled.
			var city := current_scene.get_node_or_null("CitySimulation")
			if city and city.get("events") != null:
				city.events.rng.seed = random_seed
	if _option("--npc-profile", "0") == "1":
		for citizen in get_nodes_in_group(&"street_citizens"):
			citizen.benchmark_profile = true
	preferences.apply_graphics(root)
	if mode == "comparison":
		current_scene.get_node("CityRenderChunks").set_profile(3)
		current_scene.get_node("CityRenderChunks").set_distance_scales(1.0, 1.0)
		_clock.set_render_profile(3)
		_clock.set_graphics_overrides(1.0, 1.0, 1.0, true)
		if _clock.has_method("set_shadow_quality"):
			_clock.set_shadow_quality(3)
			_clock.set_weather_quality(3)
		RenderingServer.directional_shadow_atlas_set_size(4096, true)
		root.scaling_3d_scale = 1.0
		root.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		root.use_taa = false
		root.msaa_3d = Viewport.MSAA_DISABLED
		Engine.max_fps = 0
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	match ablation:
		"shadows":
			_clock.get_node("DirectionalLight3D").shadow_enabled = false
			_clock.get_node("Moon").shadow_enabled = false
		"occlusion":
			root.use_occlusion_culling = false
		"half_scale":
			root.scaling_3d_scale = 0.5
		"physics":
			for node in scene.find_children("*", "", true, false):
				node.set_physics_process(false)
		"pedestrians":
			for citizen in get_nodes_in_group(&"street_citizens"):
				citizen.set_physics_process(false)
		"pedestrian_animation":
			for citizen in get_nodes_in_group(&"street_citizens"):
				citizen.benchmark_skip_animation = true
		"traffic":
			for node in scene.get_node("DistrictTraffic").find_children("*", "", true, false):
				if node is TrafficAgent or node.get_parent() is TrafficAgent:
					node.set_physics_process(false)
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), not headless)
	if headless:
		await process_frame
	else:
		await RenderingServer.frame_post_draw
	var first_frame_ms := float(Time.get_ticks_usec() - load_start) / 1000.0
	var summary := {
		"engine": Engine.get_version_info().string, "renderer": RenderingServer.get_current_rendering_method(),
		"driver": RenderingServer.get_current_rendering_driver_name(), "gpu": RenderingServer.get_video_adapter_name(),
		"cpu": OS.get_processor_name(), "logical_processors": OS.get_processor_count(),
		"headless": headless, "screen_size": str(root.size), "scale_3d": root.scaling_3d_scale,
		"load_ms": load_ms, "first_frame_ms": first_frame_ms,
		"frames": frames, "warmup": warmup, "mode": mode, "preset": preset,
		"repeats": repeat_count, "seed": random_seed, "ablation": ablation, "requested_tile_size_m": tile_size,
		"startup": _option("--startup", "unspecified"), "pipelines_at_load": Frames.pipeline_counts(), "scenarios": [],
		"npc_simulation_distance": preferences.npc_simulation_distance,
		"shadow_distance_scale": preferences.shadow_distance, "shadow_quality": preferences.shadow_quality,
		"inventory": _inventory(),
	}
	if _trace_frames:
		summary["trace_frames"] = true
		summary["physics_ticks_per_second"] = Engine.physics_ticks_per_second
		summary["npc_profile"] = _option("--npc-profile", "0") == "1"
	if _human_review:
		summary["human_review"] = true
	if _detached_camera:
		summary["detached_camera"] = true
	for repetition in repeat_count:
		for site: Array in SCENARIOS:
			if not "all" in selected and not site[0] in selected:
				continue
			var result := await _run_scenario(site, frames, warmup, headless)
			result["repeat"] = repetition + 1
			if _human_review or _detached_camera:
				result["observer"] = str(_player.global_position)
				result["camera"] = str(_camera.global_position)
				if _human_review:
					result["look"] = str(HUMAN_VIEWS[site[0]][1])
				if _detached_camera:
					result["basis"] = str(_camera.global_basis)
					result["fov"] = _camera.fov
					result["minute"] = _clock.minute_of_day()
					result["weather"] = _clock.weather
				result["street_citizens"] = get_nodes_in_group(&"street_citizens").size()
				result["in_frustum"] = _citizens_in_view()
				if not headless:
					var image := root.get_texture().get_image()
					var folder := _option("--output", "user://city_benchmark.json").get_base_dir()
					var path := folder.path_join("%s-%d.png" % [site[0], repetition + 1])
					if not image or image.is_empty() or image.save_png(path) != OK:
						push_error("Could not save review image: " + path)
						quit(3)
						return
					result["image"] = path.get_file()
			summary.scenarios.append(result)
			if _human_review:
				print("HUMAN_VIEW ", result.name, " ", result.in_frustum)
			else:
				print(JSON.stringify(result))
	if summary.scenarios.is_empty():
		push_error("Unknown benchmark scenario: " + ",".join(selected))
		quit(2)
		return
	var output := _option("--output", "user://city_benchmark.json")
	var file := FileAccess.open(output, FileAccess.WRITE)
	if file == null:
		push_error("Unable to write benchmark: " + output)
		quit(3)
		return
	file.store_string(JSON.stringify(summary, "\t") + "\n")
	file.close()
	print("BENCHMARK JSON · " + output)
	quit()


func _interior_setup() -> void:
	_camera = root.get_camera_3d()
	_interior = current_scene.get_node("DistrictInteriors")
	for portal in _interior._portals:
		if portal.inside:
			_room = portal.marker.get_parent()
			_entry = portal.marker.global_position + portal.marker.global_basis.z * 0.6
			break


func _inventory() -> Dictionary:
	var counts := {"mesh_nodes": 0, "instanced_nodes": 0, "static_bodies": 0,
		"collision_shapes": 0, "raycast_nodes": 0, "lights": 0, "process_callbacks": 0, "physics_callbacks": 0}
	var materials := {}
	var meshes := {}
	for node in current_scene.find_children("*", "", true, false):
		counts.process_callbacks += int(node.is_processing())
		counts.physics_callbacks += int(node.is_physics_processing())
		counts.static_bodies += int(node is StaticBody3D)
		counts.collision_shapes += int(node is CollisionShape3D)
		counts.raycast_nodes += int(node is RayCast3D or node is ShapeCast3D)
		counts.lights += int(node is Light3D)
		var mesh: Mesh
		if node is MeshInstance3D:
			counts.mesh_nodes += 1
			mesh = node.mesh
		elif node is MultiMeshInstance3D and node.multimesh != null:
			counts.instanced_nodes += 1
			mesh = node.multimesh.mesh
		if mesh != null:
			meshes[mesh] = true
			if node.material_override != null:
				materials[node.material_override] = true
			else:
				for index in mesh.get_surface_count():
					var material := mesh.surface_get_material(index)
					if material != null:
						materials[material] = true
	counts.unique_mesh_resources = meshes.size()
	counts.unique_material_resources = materials.size()
	return counts


func _run_scenario(site: Array, count: int, warmup: int, headless: bool) -> Dictionary:
	_clock.restore_city_time(int(site[3]) * 60)
	_clock.weather = site[4]
	_clock._weather_elapsed = 0.0
	_clock._rain_strength = float(site[4] == 2)
	_clock._surface_wetness = _clock._rain_strength
	_clock._cloud_cover = float(site[4] == 2)
	_camera.rotation = Vector3.ZERO
	var parked := Transform3D.IDENTITY
	var player_layer := _player.collision_layer
	if site[0] == "drive":
		_vehicle = current_scene.get_node("VehicleTrial/Racer1899") as Victoria
		parked = _vehicle.global_transform
		_vehicle.reset_drive(Transform3D(Basis.IDENTITY, site[1]))
		_vehicle.set_driver_occupied(true)
		_vehicle.set_drive_input(0.0, 0.0, true)
		_player.collision_layer = 0
	_place_camera(site, 0.0)
	for frame in warmup:
		await process_frame
	if _vehicle:
		_vehicle.set_drive_input(1.0, 0.0, false)
	var samples := PackedFloat32Array()
	var cpu := 0.0
	var gpu := 0.0
	var draws := 0.0
	var primitives := 0.0
	var peak_vram := 0.0
	var peak_memory := 0.0
	var process_ms := PackedFloat32Array()
	var physics_ms := PackedFloat32Array()
	var stream_peak_ms := 0.0
	var pipeline_before := Frames.pipeline_counts()
	var chunks := current_scene.get_node("CityRenderChunks")
	var has_stream_stats := chunks.has_method("streaming_stats")
	var rid := root.get_viewport_rid()
	var initial_tick := Engine.get_physics_frames()
	var last := Time.get_ticks_usec()
	Citizen.benchmark_usec = Vector4i.ZERO
	for frame in count:
		_place_camera(site, float(frame) / maxi(1, count - 1))
		await process_frame
		var now := Time.get_ticks_usec()
		samples.append(float(now - last) / 1000.0)
		last = now
		process_ms.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
		physics_ms.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
		if has_stream_stats:
			stream_peak_ms = maxf(stream_peak_ms, chunks.streaming_stats().last_ms)
		if not headless:
			cpu += RenderingServer.viewport_get_measured_render_time_cpu(rid)
			gpu += RenderingServer.viewport_get_measured_render_time_gpu(rid)
			draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
			primitives += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
			peak_vram = maxf(peak_vram, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED))
		peak_memory = maxf(peak_memory, Performance.get_monitor(Performance.MEMORY_STATIC))
	# Read before releasing the driver/room. Serialize arrays and count tail
	# samples only after the timing loop (Performance monitors may repeat).
	var stream_end: Dictionary = chunks.streaming_stats() if _trace_frames and has_stream_stats else {}
	_use_room(false)
	var drive_distance: Variant
	if _vehicle:
		drive_distance = _vehicle.global_position.distance_to(site[1])
		_vehicle.set_driver_occupied(false)
		_vehicle.reset_drive(parked)
		_player.collision_layer = player_layer
		_vehicle = null
	var result := Frames.summarize(samples)
	if _trace_frames or (_human_review and not headless):
		result["ticks_ms"] = Array(samples)
	if _trace_frames:
		result["physics_ms_samples"] = Array(physics_ms)
		result["process_ms_samples"] = Array(process_ms)
		result["stream_end"] = stream_end
		result["physics_ticks"] = Engine.get_physics_frames() - initial_tick
		result["street_citizens"] = get_nodes_in_group(&"street_citizens").size()
		result["resources"] = int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT))
		result["orphans"] = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
		var over_16 := 0
		var over_50 := 0
		for ms in samples:
			over_16 += int(ms > 16.67)
			over_50 += int(ms > 50.0)
		result["frames_over_16_67_ms"] = over_16
		result["frames_over_50_ms"] = over_50
	result.merge({
		"name": site[0], "render_cpu_ms": cpu / count if cpu > 0 else null,
		"render_gpu_ms": gpu / count if gpu > 0 else null,
		"mean_draw_calls": draws / count if not headless else null,
		"mean_primitives": primitives / count if not headless else null,
		"peak_vram_bytes": peak_vram if not headless else null, "peak_godot_memory_bytes": peak_memory,
		"engine_process_p95_ms": Frames.summarize(process_ms).p95_ms,
		"physics_p95_ms": Frames.summarize(physics_ms).p95_ms,
		"stream_peak_ms": stream_peak_ms if has_stream_stats else null,
		"drive_distance_m": drive_distance,
		"npc_decision_ms_per_frame": Citizen.benchmark_usec.x / (1000.0 * count),
		"npc_move_ms_per_frame": Citizen.benchmark_usec.y / (1000.0 * count),
		"npc_pose_ms_per_frame": Citizen.benchmark_usec.z / (1000.0 * count),
		"npc_move_calls_per_frame": float(Citizen.benchmark_usec.w) / count,
		"pipeline_compilations": Frames.counter_delta(pipeline_before, Frames.pipeline_counts()),
		"objects": Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		"active_physics_bodies": Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS),
	})
	return result


func _citizens_in_view() -> Array[String]:
	# Frustum membership of visible nodes at interval end, not a GPU visibility query.
	var names: Array[String] = []
	for person in get_nodes_in_group(&"street_citizens"):
		if person is Citizen and person.is_visible_in_tree() \
				and _camera.is_position_in_frustum(person.global_position + Vector3.UP):
			names.append(str(person.name))
	names.sort()
	return names


func _place_camera(site: Array, phase: float) -> void:
	if _human_review:
		var eye: Vector3 = HUMAN_VIEWS[site[0]][0]
		var target: Vector3 = HUMAN_VIEWS[site[0]][1]
		# Park the unmodified player behind the lens. No rendering or AI ablations.
		var back := (eye - target).slide(Vector3.UP).normalized()
		_player.global_position = Vector3(eye.x, 0.15, eye.z) + back * 1.2
		_camera.global_position = eye
		_camera.look_at(target)
		return
	var from: Vector3 = site[1]
	var toward: Vector3 = site[2]
	var spot := from
	if site[0] in ["fast_road_camera", "district_sweep"]:
		spot = from.lerp(toward, phase * 0.94)
	if _vehicle:
		var car_site := _vehicle.global_position
		_player.global_position = car_site
		_camera.global_position = car_site + _vehicle.global_basis.z * 4.5 + Vector3.UP * 2.3
		_camera.look_at(car_site - _vehicle.global_basis.z * 12.0 + Vector3.UP * 1.25)
		return
	if site[0] == "interior_round_trip" and _room != null:
		_use_room(phase > 0.22 and phase < 0.78)
		if _using_room:
			spot = _entry + Vector3.UP * 1.7
			toward = spot + Vector3.FORWARD * 4.0
	_player.global_position = spot - Vector3.UP * 1.7
	if _detached_camera:
		# A camera under the original spring arm often measures the inside of
		# the frozen player's skull. Keep the actor in the scene behind the lens.
		_player.global_position += (spot - toward).slide(Vector3.UP).normalized() * 1.2
	_camera.global_position = spot
	_camera.look_at(toward)


func _use_room(enabled: bool) -> void:
	if _using_room == enabled:
		return
	_using_room = enabled
	_interior._set_inside(_room if enabled else null)
