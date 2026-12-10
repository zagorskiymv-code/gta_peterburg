extends SceneTree

const Frames = preload("res://scripts/ui/frame_metrics.gd")
const Preferences = preload("res://scripts/ui/game_preferences.gd")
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
	["interior_round_trip", Vector3(0, 2.2, -32), Vector3(0, 2.1, -75), 13, 0],
	["district_sweep", Vector3(2, 7.3, -45), Vector3(-82, 8.0, -181), 17, 0],
]

var _player: CharacterBody3D
var _camera: Camera3D
var _clock: Node
var _interior: Node
var _room: Node3D
var _entry: Vector3
var _using_room := false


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
	var selected := _option("--scenario", "all").split(",")
	var headless := DisplayServer.get_name() == "headless"
	var load_start := Time.get_ticks_usec()
	var packed := load(DISTRICT) as PackedScene
	if packed == null:
		quit(1)
		return
	var scene := packed.instantiate()
	scene.set_meta(&"performance_benchmark", true)
	root.add_child(scene)
	current_scene = scene
	var load_ms := float(Time.get_ticks_usec() - load_start) / 1000.0
	_player = current_scene.get_node("PlayerSpawn/Player")
	_player.set_physics_process(false)
	_clock = current_scene.get_node("Lighting")
	_interior_setup()
	var preferences: RefCounted = Preferences.new()
	if mode == "comparison":
		# This path also runs against older revisions which predate graphics presets.
		if preferences.has_method("use_preset"):
			preferences.call(&"use_preset", 3)
			preferences.set(&"antialiasing", 0)
			preferences.set(&"vsync", false)
			preferences.call(&"apply_graphics", root)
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
	else:
		preferences.call(&"use_preset", preset)
		preferences.set(&"dynamic_resolution", false)
		preferences.set(&"vsync", false)
		if mode == "cpu" and not headless:
			preferences.set(&"scaling_method", 1)
			preferences.set(&"render_scale", 0.5)
		preferences.call(&"apply_graphics", root)
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), not headless)
	var summary := {
		"engine": Engine.get_version_info().string, "renderer": RenderingServer.get_current_rendering_method(),
		"driver": RenderingServer.get_current_rendering_driver_name(), "gpu": RenderingServer.get_video_adapter_name(),
		"cpu": OS.get_processor_name(), "logical_processors": OS.get_processor_count(),
		"headless": headless, "screen_size": str(root.size), "scale_3d": root.scaling_3d_scale,
		"load_ms": load_ms, "frames": frames, "warmup": warmup, "mode": mode, "preset": preset, "scenarios": [],
		"inventory": _inventory(),
	}
	for site: Array in SCENARIOS:
		if not "all" in selected and not site[0] in selected:
			continue
		var result := await _run_scenario(site, frames, warmup, headless)
		summary.scenarios.append(result)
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
	_place_camera(site, 0.0)
	for frame in warmup:
		await process_frame
	var samples := PackedFloat32Array()
	var cpu := 0.0
	var gpu := 0.0
	var draws := 0.0
	var primitives := 0.0
	var peak_vram := 0.0
	var peak_memory := 0.0
	var rid := root.get_viewport_rid()
	var last := Time.get_ticks_usec()
	for frame in count:
		_place_camera(site, float(frame) / maxi(1, count - 1))
		await process_frame
		var now := Time.get_ticks_usec()
		samples.append(float(now - last) / 1000.0)
		last = now
		if not headless:
			cpu += RenderingServer.viewport_get_measured_render_time_cpu(rid)
			gpu += RenderingServer.viewport_get_measured_render_time_gpu(rid)
			draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
			primitives += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
			peak_vram = maxf(peak_vram, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED))
		peak_memory = maxf(peak_memory, Performance.get_monitor(Performance.MEMORY_STATIC))
	_use_room(false)
	var result := Frames.summarize(samples)
	result.merge({
		"name": site[0], "render_cpu_ms": cpu / count if cpu > 0 else null,
		"render_gpu_ms": gpu / count if gpu > 0 else null,
		"mean_draw_calls": draws / count if not headless else null,
		"mean_primitives": primitives / count if not headless else null,
		"peak_vram_bytes": peak_vram if not headless else null, "peak_godot_memory_bytes": peak_memory,
		"objects": Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		"active_physics_bodies": Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS),
	})
	return result


func _place_camera(site: Array, phase: float) -> void:
	var from: Vector3 = site[1]
	var toward: Vector3 = site[2]
	var spot := from
	if site[0] in ["fast_road_camera", "district_sweep"]:
		spot = from.lerp(toward, phase * 0.94)
	if site[0] == "interior_round_trip" and _room != null:
		_use_room(phase > 0.22 and phase < 0.78)
		if _using_room:
			spot = _entry + Vector3.UP * 1.7
			toward = spot + Vector3.FORWARD * 4.0
	_player.global_position = spot - Vector3.UP * 1.7
	_camera.global_position = spot
	_camera.look_at(toward)


func _use_room(enabled: bool) -> void:
	if _using_room == enabled:
		return
	_using_room = enabled
	_interior._set_inside(_room if enabled else null)
