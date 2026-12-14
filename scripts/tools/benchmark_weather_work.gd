extends SceneTree

## CPU work and exact input/output checks, not rendered frame times.
## Copy this file alone into the reference tree. Run both with --headless
## --fixed-fps 60 --script res://scripts/tools/benchmark_weather_work.gd.
const Preferences = preload("res://scripts/ui/game_preferences.gd")
const Lighting = preload("res://scripts/world/district_atmosphere.gd")
const Field = preload("res://scripts/world/rain_contact_field.gd")
const VIEWS := [Vector3(6, 2.4, -57), Vector3(26.5, 1.7, 93), Vector3(125, 3, 60),
		Vector3(-86.2, 2.5, -25), Vector3(146, 53, 65.5), Vector3(22, 3, -224)]
const SKY := [&"zenith", &"horizon", &"cloud_light", &"cloud_shadow", &"coverage",
		&"wind", &"sun_direction", &"moon_direction", &"sun_strength", &"moon_strength", &"cloud_octaves"]
const CYCLES := 1000
const REPEATS := 7
var _lighting: Lighting
var _rain: Field
var _camera: Camera3D
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(1899)
	var prefs := Preferences.new()
	prefs.use_preset(3)
	var scene := (load(ProjectSettings.get_setting("application/run/world_scene")) as PackedScene).instantiate()
	scene.set_meta(&"performance_benchmark", true)
	scene.set_meta(&"performance_preferences", prefs)
	root.add_child(scene)
	current_scene = scene
	_lighting = scene.get_node("Lighting")
	_lighting.set_process(false)
	_camera = Camera3D.new()
	scene.add_child(_camera)
	_camera.make_current()
	_rain = _lighting._rain
	_rain.set_quality(3)
	await physics_frame
	await physics_frame
	var report := {"godot":Engine.get_version_info().string, "test":"CPU only / single physics snapshot",
		"adapter":null, "calls_per_series":CYCLES, "lamps":_lighting._distant_mantles.multimesh.instance_count,
		"facades":_facades(scene), "lighting_sha256":_lighting_digest(), "rain":_rain_mesh()}
	var passes: Array[Dictionary] = []
	# No yielding during the A/B routes: the exact same set of static and
	# dynamic colliders is present for every probe on this scene snapshot.
	for rep in REPEATS + 1:
		var stats := _rain_route(rep == 0)
		if rep == 0:
			report.rain.merge(stats)
			continue
		var row := {"rain_us":stats.elapsed_us, "rain_queries":stats.queries}
		for h in [13, 18, 23]:
			_lighting._cloud_cover = 0.0
			_lighting._rain_strength = 0.0
			_lighting._surface_wetness = 0.0
			_lighting._fog_strength = 0.0
			var start := Time.get_ticks_usec()
			for tick in CYCLES:
				_lighting.hour = h + tick * 0.125 / 60.0
				_lighting._wind = Vector2(0.018, 0.007) * tick * 0.125
				_lighting._update_lighting()
			row["sky_%d_us" % h] = Time.get_ticks_usec() - start
		_camera.position = Vector3(-4, 2.1, -28)
		_lighting._update_lamps(_camera)
		row["near_lamps"] = _lighting.active_lamp_count()
		var start := Time.get_ticks_usec()
		for tick in CYCLES:
			_lighting._update_lamps(_camera)
		row["lamp_pool_us"] = Time.get_ticks_usec() - start
		start = Time.get_ticks_usec()
		for tick in CYCLES:
			_rain.update_field(_camera, 1.0, 1.0 / 60.0)
		row["rain_uniforms_us"] = Time.get_ticks_usec() - start
		passes.append(row)
	report["series"] = passes
	report["failures"] = _failures
	print("WEATHER_WORK ", JSON.stringify(report))
	quit(int(_failures > 0))


func _lighting_digest() -> String:
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	for q in 4:
		_lighting.set_render_profile(q)
		_lighting.set_weather_quality(q)
		for i in 96:
			_lighting.hour = i * 0.25
			_lighting._cloud_cover = float(i % 7) / 6.0
			_lighting._fog_strength = float(i % 5) / 4.0
			_lighting._rain_strength = float(i % 6) / 5.0
			_lighting._surface_wetness = float(i % 8) / 7.0
			_lighting._wind = Vector2(0.018, 0.007) * i
			_camera.position = VIEWS[i % VIEWS.size()]
			if i % 11 == 6:
				_camera.add_to_group(&"interior_camera")
			elif i % 11 == 7:
				_camera.remove_from_group(&"interior_camera")
			_lighting._update_lighting()
			_lighting._update_lamps(_camera)
			var env := _lighting._environment
			var state := [env.ambient_light_energy, env.ambient_light_color, env.fog_density,
				env.fog_sky_affect, env.fog_light_color, _lighting._distant_mantles.visible,
				_lighting._lamp_level(), _lighting._rain.amount]
			for key in SKY:
				state.append(_lighting._sky.get_shader_parameter(key))
			for light: Light3D in [_lighting._sun, _lighting._moon] + _lighting._lamps:
				state.append([light.visible, light.light_energy, light.light_color, light.global_transform, light.shadow_enabled])
			digest.update(var_to_bytes(state))
	return digest.finish().hex_encode()


func _rain_mesh() -> Dictionary:
	var mesh := _rain.multimesh.mesh
	var surface := mesh.surface_get_arrays(0)
	var indices: PackedInt32Array
	if surface[Mesh.ARRAY_INDEX] != null:
		indices = surface[Mesh.ARRAY_INDEX]
	else:
		indices = PackedInt32Array(range(surface[Mesh.ARRAY_VERTEX].size()))
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	for i in indices:
		digest.update(var_to_bytes([surface[Mesh.ARRAY_VERTEX][i], surface[Mesh.ARRAY_NORMAL][i],
				surface[Mesh.ARRAY_TEX_UV][i], surface[Mesh.ARRAY_TEX_UV2][i]]))
	return {"vertices":surface[Mesh.ARRAY_VERTEX].size(), "corners":indices.size(),
			"expanded_sha256":digest.finish().hex_encode(), "slots":_rain.amount}


func _rain_route(check: bool) -> Dictionary:
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	var queries := 0
	var max_tick := 0
	var elapsed := 0
	var hits := [0, 0, 0]
	for eye: Vector3 in VIEWS:
		_camera.position = eye
		_rain.update_field(_camera, 1.0, 1.0 / 60.0)
		_rain.set_physics_process(false)
		var start := Time.get_ticks_usec()
		for tick in 240:
			_rain._physics_process(1.0 / 60.0)
			queries += _rain._last_probes
			max_tick = maxi(max_tick, _rain._last_probes)
			if _rain._pending.is_empty():
				break
		elapsed += Time.get_ticks_usec() - start
		_rain._physics_process(1.0 / 60.0)
		if max_tick > 16 or _rain._last_probes != 0 or not _rain._pending.is_empty():
			_failures += 1
		if check:
			for k in _rain._kinds:
				hits[k] += 1
			digest.update(var_to_bytes([_rain._positions, _rain._normals, _rain._kinds, _rain._counts, _rain._cells]))
	return {"queries":queries, "peak_per_tick":max_tick, "elapsed_us":elapsed, "hits":hits,
			"contacts_sha256":digest.finish().hex_encode(), "water_boxes":_rain._water_boxes.size()}


func _facades(scene: Node) -> Dictionary:
	var ids := {}
	var materials := {}
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	for part: Node in scene.find_children("*", "MeshInstance3D", true, false):
		if part.name not in [&"PitchedRoof", &"HippedRoof", &"Masonry", &"PolygonMasonry"]:
			continue
		for i in part.mesh.get_surface_count():
			var mat := part.get_active_material(i) as ShaderMaterial
			if not mat:
				continue
			ids[mat] = true
			var values := [mat.shader.resource_path, mat.render_priority]
			for key in [&"tint", &"brick_color", &"finish", &"plaster_weathering"]:
				values.append(mat.get_shader_parameter(key))
			materials[values] = true
			digest.update(var_to_bytes(values))
	return {"distinct_resources":ids.size(), "parameter_sets":materials.size(), "values_sha256":digest.finish().hex_encode()}
