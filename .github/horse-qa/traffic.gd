extends SceneTree
## Deterministic production-actor workload. Run with --fixed-fps 60 so physics advances
## one tick per frame, even on a software renderer. Never report dummy values as draw calls.
## Use benchmark_city_simulation.gd -- --scenario=traffic to complement this isolated fixture.
const Agent = preload("res://scripts/systems/traffic_agent.gd")
const Car = preload("res://scripts/vehicles/traffic_victoria.gd")
const Carriage = preload("res://scripts/vehicles/horse_carriage.gd")
const Frames = preload("res://scripts/ui/frame_metrics.gd")
const Preferences = preload("res://scripts/ui/game_preferences.gd")
var world: Node3D
var fleet: Node3D
var camera: Camera3D
var agents: Array[Node3D] = []
var rendered := false

func _initialize() -> void:
	_run.call_deferred()

func _opt(key: String, fallback: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(key + "="):
			return arg.trim_prefix(key + "=")
	return fallback

func _run() -> void:
	rendered = DisplayServer.get_name() != "headless" and RenderingServer.get_current_rendering_driver_name() != "dummy"
	if _opt("--require-render", "0") == "1" and not rendered:
		printerr("A real rendering driver is required; refusing dummy draw counts.")
		quit(2)
		return
	var repeats := maxi(1, int(_opt("--repeats", "3")))
	var warm := maxi(2, int(_opt("--warmup", "30")))
	var frames := maxi(4, int(_opt("--frames", "90")))
	var settings := Preferences.new()
	settings.use_preset(4)
	settings.dynamic_resolution = false
	settings.vsync = false
	settings.apply_graphics(root)
	Engine.max_fps = 0
	if rendered:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var summary := {"engine": Engine.get_version_info().string, "renderer": RenderingServer.get_current_rendering_method(),
		"driver": RenderingServer.get_current_rendering_driver_name(), "gpu": RenderingServer.get_video_adapter_name(),
		"display": DisplayServer.get_name(), "rendered": rendered, "cpu": OS.get_processor_name(),
		"size": str(root.size), "render_scale": root.scaling_3d_scale, "seed": 1660, "preset": 4,
		"warmup": warm, "frames": frames, "repeats": repeats, "scenarios": []}
	for repeat in repeats:
		for mode in ["visible", "away", "reentry"]:
			seed(1660)
			var start := Time.get_ticks_usec()
			_setup()
			var construction_ms := float(Time.get_ticks_usec() - start) / 1000.0
			for i in warm:
				_pose_camera(mode == "visible")
				await process_frame
			var inv := _inventory()
			var samples := PackedFloat32Array()
			var draws := PackedFloat32Array()
			var shadow := PackedFloat32Array()
			var prims := PackedFloat32Array()
			var actor_counts := PackedFloat32Array()
			var rid := root.get_viewport_rid()
			for i in frames:
				_pose_camera(mode != "away")
				var start_frame := Time.get_ticks_usec()
				await process_frame
				samples.append(float(Time.get_ticks_usec() - start_frame) / 1000.0)
				var in_view := 0
				for a in agents:
					in_view += int(camera.is_position_in_frustum(a.global_position + Vector3.UP))
				actor_counts.append(float(in_view))
				if rendered:
					draws.append(RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME))
					shadow.append(RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME))
					prims.append(RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME))
			var result := Frames.summarize(samples)
			result.merge({"mode": mode, "repeat": repeat + 1, "first_frame_ms": samples[0],
				"first_four_frames_ms": Array(samples.slice(0, 4)), "fleet_build_ms": construction_ms,
				"actor_centers_in_frustum_mean": _mean(actor_counts),
				"visible_draws_mean": _mean(draws), "shadow_draws_mean": _mean(shadow),
				"rendered_primitives_mean": _mean(prims), "geometry_inventory": inv})
			if rendered and mode == "visible" and (float(result.visible_draws_mean) <= 0.0 or float(result.rendered_primitives_mean) <= 0.0):
				printerr("Invalid visible pass: no draws/primitives; refusing this run.")
				quit(3)
				return
			var shot := _opt("--screenshot", "")
			if repeat == 0 and mode == "visible" and rendered and not shot.is_empty():
				if not await _save_views(shot):
					printerr("Could not save requested screenshot")
					quit(4)
					return
			summary.scenarios.append(result)
			print(JSON.stringify(result))
			world.queue_free()
			agents.clear()
			await process_frame
			await process_frame
	var file := FileAccess.open(_opt("--output", "user://transport-visibility.json"), FileAccess.WRITE)
	if file == null:
		quit(5)
		return
	file.store_string(JSON.stringify(summary,"\t") + "\n")
	file.close()
	# After the last sample, JSON, and screenshots, let the actual AudioServer drain.
	# The stock harness exits two frames after the last teardown under --fixed-fps.
	for i in 90:
		await process_frame
		OS.delay_msec(10)
	quit()

func _save_views(shot: String) -> bool:
	# Presentation-only: freeze at the same simulated tick for all three perspectives.
	paused = true
	var views := [[shot, null], [shot.get_basename() + "-car.png", agents[0]],
		[shot.get_basename() + "-coach.png", agents[9]]]
	var ok := true
	for view: Array in views:
		if view[1] != null:
			var center: Vector3 = view[1].global_position + Vector3.UP * 1.15
			camera.global_position = center + Vector3(3.2, 1.45, -4.8)
			camera.look_at(center)
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		if img == null or img.save_png(view[0]) != OK:
			ok = false
			break
	paused = false
	return ok

func _setup() -> void:
	world = Node3D.new()
	world.name = "TransportBench"
	root.add_child(world)
	current_scene = world
	camera = Camera3D.new()
	world.add_child(camera)
	camera.current = true
	camera.fov = 68.0
	var sky := WorldEnvironment.new()
	sky.environment = Environment.new()
	sky.environment.background_mode = Environment.BG_COLOR
	sky.environment.background_color = Color("64717b")
	sky.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	sky.environment.ambient_light_color = Color.WHITE
	sky.environment.ambient_light_energy = 0.45
	world.add_child(sky)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -32, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 65.0
	world.add_child(sun)
	var floor_body := StaticBody3D.new()
	floor_body.name = "NevskyRoad"
	var ground := BoxMesh.new()
	ground.size = Vector3(95, 0.2, 550)
	var floor_mesh := MeshInstance3D.new()
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("67645f")
	floor_mesh.material_override = material
	floor_mesh.mesh = ground
	floor_body.add_child(floor_mesh)
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = ground.size
	floor_body.add_child(shape)
	floor_body.position.y = -0.10
	world.add_child(floor_body)
	fleet = Node3D.new()
	fleet.name = "Fleet"
	world.add_child(fleet)
	for i in 10:
		var lane := Path3D.new()
		lane.name = "Lane%d" % i
		lane.curve = Curve3D.new()
		var x := float(i % 5 - 2) * 4.0
		lane.curve.add_point(Vector3(x, 0.02, 75.0))
		lane.curve.add_point(Vector3(x, 0.02, -190.0))
		world.add_child(lane)
		var a := Agent.new()
		a.name = "Transport%02d" % i
		fleet.add_child(a)
		var car := i < 6
		a.setup(lane, Agent.Profile.AUTOMOBILE if car else Agent.Profile.CARRIAGE, 75.0 if i < 5 else 62.0, false)
		# Normal road-agent logic, sensors, visual callbacks and drivers run unmodified.
		var choices: Array[Path3D] = [lane]
		a.enable_roaming(choices, 0.9 + float(i % 4) * 0.025)
		if car:
			var model := Car.new()
			model.paint_index = i % 5
			model.costume_index = i
			a.add_child(model)
		else:
			var coach := Carriage.new()
			coach.livery = i - 6
			a.add_child(coach)
		agents.append(a)
	_pose_camera(true)

func _pose_camera(visible_fleet: bool) -> void:
	var center := Vector3.ZERO
	for a in agents:
		center += a.global_position
	center = center / agents.size() + Vector3.UP
	var offset := Vector3(9, 8, 24)
	camera.global_position = center + offset
	camera.look_at(center if visible_fleet else center + offset * 2.0)

func _inventory() -> Dictionary:
	var counts := {"mesh_instances": 0, "mesh_surfaces": 0, "caster_surfaces": 0, "unique_meshes": 0, "unique_materials": 0}
	var meshes := {}
	var materials := {}
	for node in fleet.find_children("*", "GeometryInstance3D", true, false):
		if not node.is_visible_in_tree():
			continue
		var m: Mesh
		if node is MeshInstance3D:
			m = node.mesh
		elif node is MultiMeshInstance3D and node.multimesh != null:
			m = node.multimesh.mesh
		if m == null:
			continue
		counts.mesh_instances += 1
		meshes[m] = true
		for surface in m.get_surface_count():
			counts.mesh_surfaces += 1
			counts.caster_surfaces += int(node.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
			var mat: Material = node.get_active_material(surface) if node is MeshInstance3D else node.material_override
			if mat == null:
				mat = m.surface_get_material(surface)
			if mat != null:
				materials[mat] = true
	counts.unique_meshes = meshes.size()
	counts.unique_materials = materials.size()
	return counts

func _mean(values: PackedFloat32Array) -> Variant:
	if values.is_empty():
		return null
	var total := 0.0
	for v in values:
		total += v
	return total / values.size()
