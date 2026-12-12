extends RefCounted

const GameAudio = preload("res://scripts/audio/audio_manager.gd")
const DynamicResolution = preload("res://scripts/ui/dynamic_resolution.gd")
const FPS_LIMITS := [0, 30, 45, 60, 90, 120]
const SHADOW_ATLASES := [1024, 2048, 4096, 4096]

const MIX_BUSES := [&"Music", &"Ambience", &"Weather", &"Vehicles", &"Voices", &"Combat", &"Footsteps", &"UI"]
const PATH := "user://game_preferences.cfg"

var volume := 1.0
var audio_levels: Dictionary[StringName, float] = {}
var dynamic_range := 1
var custom_compression := 0.35
var spatial_quality := 1
var render_scale := 1.0
var vsync := true
var show_fps := false
var contact_effects := 2
var city_detail := 1
var lighting_quality := 1
var weather_quality := 1
var shadow_quality := 1
var antialiasing := 0
var texture_quality := 3
var scaling_method := 1
var fsr_sharpness := 0.2
var fps_limit := 0
var dynamic_resolution := false
var resolution_target := 2
var resolution_min := 0.6
var shadow_distance := 1.0
var view_distance := 1.0
var vegetation_distance := 1.0
var npc_simulation_distance := 24.0
var water_detail := 1.0
var fog_density := 1.0
var reflections := true
var driving_mode := 1
var camera_shake := 0.55
var walk_camera := 0.65


func load_values(path: String = PATH) -> void:
	var config := ConfigFile.new()
	if config.load(path) == OK:
		for bus in MIX_BUSES:
			audio_levels[bus] = clampf(float(config.get_value("audio", String(bus).to_lower(), 1.0)), 0.0, 1.0)
		dynamic_range = clampi(int(config.get_value("audio", "dynamic_range", 1)), 0, 3)
		custom_compression = clampf(float(config.get_value("audio", "custom_compression", 0.35)), 0.0, 1.0)
		spatial_quality = clampi(int(config.get_value("audio", "spatial_quality", 1)), 0, 2)
		volume = clampf(float(config.get_value("audio", "master", 1.0)), 0.0, 1.0)
		render_scale = clampf(float(config.get_value("graphics", "render_scale", 1.0)), 0.6, 1.0)
		vsync = bool(config.get_value("graphics", "vsync", true))
		show_fps = bool(config.get_value("graphics", "show_fps", false))
		contact_effects = clampi(int(config.get_value("graphics", "contact_effects", 2)), 0, 2)
		city_detail = clampi(int(config.get_value("graphics", "city_detail", 1)), 0, 3)
		lighting_quality = clampi(int(config.get_value("graphics", "lighting_quality", city_detail)), 0, 3)
		weather_quality = clampi(int(config.get_value("graphics", "weather_quality", lighting_quality)), 0, 3)
		shadow_quality = clampi(int(config.get_value("graphics", "shadow_quality", city_detail)), 0, 3)
		antialiasing = clampi(int(config.get_value("graphics", "antialiasing", 0)), 0, 3)
		texture_quality = clampi(int(config.get_value("graphics", "texture_quality", 3)), 0, 3)
		scaling_method = clampi(int(config.get_value("graphics", "scaling_method", 1)), 0, 3)
		fsr_sharpness = clampf(float(config.get_value("graphics", "fsr_sharpness", 0.2)), 0.0, 1.0)
		fps_limit = clampi(int(config.get_value("graphics", "fps_limit", 0)), 0, FPS_LIMITS.size() - 1)
		dynamic_resolution = bool(config.get_value("graphics", "dynamic_resolution", false))
		resolution_target = clampi(int(config.get_value("graphics", "resolution_target", 2)), 0, DynamicResolution.TARGETS.size() - 1)
		resolution_min = clampf(float(config.get_value("graphics", "resolution_min", 0.6)), 0.5, 1.0)
		shadow_distance = clampf(float(config.get_value("graphics", "shadow_distance", 1.0)), 0.5, 1.0)
		view_distance = clampf(float(config.get_value("graphics", "view_distance", 1.0)), 0.65, 1.0)
		vegetation_distance = clampf(float(config.get_value("graphics", "vegetation_distance", 1.0)), 0.5, 1.0)
		npc_simulation_distance = clampf(float(config.get_value("graphics", "npc_simulation_distance", 24.0)), 12.0, 40.0)
		water_detail = clampf(float(config.get_value("graphics", "water_detail", 1.0)), 0.0, 1.0)
		fog_density = clampf(float(config.get_value("graphics", "fog_density", 1.0)), 0.5, 1.0)
		reflections = bool(config.get_value("graphics", "reflections", true))

		driving_mode = clampi(int(config.get_value("driving", "mode", 1)), 0, 2)
		walk_camera = clampf(float(config.get_value("camera", "walk_motion", 0.65)), 0.0, 1.0)
		camera_shake = clampf(float(config.get_value("driving", "camera_shake", 0.55)), 0.0, 1.0)


func use_preset(index: int) -> void:
	var tier := 1 if index == 4 else clampi(index, 0, 3)
	city_detail = tier
	lighting_quality = tier
	weather_quality = tier
	shadow_quality = tier
	texture_quality = tier
	antialiasing = 0 if tier < 2 else 3
	render_scale = [0.67, 0.8, 1.0, 1.0][tier]
	scaling_method = 2 if tier < 2 else 0
	shadow_distance = 1.0
	view_distance = [0.75, 0.9, 1.0, 1.0][tier]
	vegetation_distance = [0.7, 0.9, 1.0, 1.0][tier]
	npc_simulation_distance = 15.0 if index == 4 else [12.0, 24.0, 28.0, 32.0][tier]
	water_detail = [0.25, 0.5, 0.75, 1.0][tier]
	reflections = tier == 3
	dynamic_resolution = index == 4
	resolution_target = 2
	resolution_min = 0.6


func apply(window: Window) -> void:
	apply_audio()
	if GameAudio.instance:
		GameAudio.instance.set_quality(spatial_quality)
	apply_graphics(window)
	window.get_tree().call_group(&"pedestrian_camera", &"set_walk_camera", walk_camera)
	window.get_tree().call_group(&"district_driving", &"set_driving_preferences", driving_mode, camera_shake)


func prepare_render_features(window: Window) -> void:
	var forward_plus := RenderingServer.get_current_rendering_method() == "forward_plus"
	var mode := Viewport.SCALING_3D_MODE_BILINEAR
	if forward_plus and scaling_method >= 2:
		mode = Viewport.SCALING_3D_MODE_FSR if scaling_method == 2 else Viewport.SCALING_3D_MODE_FSR2
	window.scaling_3d_mode = mode
	window.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X,
			Viewport.MSAA_DISABLED][antialiasing] if mode != Viewport.SCALING_3D_MODE_FSR2 else Viewport.MSAA_DISABLED
	window.use_taa = forward_plus and antialiasing == 3 and mode != Viewport.SCALING_3D_MODE_FSR2
	window.texture_mipmap_bias = [0.8, 0.35, 0.0, 0.0][texture_quality]
	window.fsr_sharpness = fsr_sharpness
	if DisplayServer.get_name() != "headless" and window.get_meta(&"shadow_atlas_quality", -1) != shadow_quality:
		RenderingServer.directional_shadow_atlas_set_size(SHADOW_ATLASES[shadow_quality], true)
		window.set_meta(&"shadow_atlas_quality", shadow_quality)
	window.scaling_3d_scale = 1.0 if scaling_method == 0 else render_scale
	window.get_tree().call_group(&"district_atmosphere", &"set_shadow_quality", shadow_quality)
	window.get_tree().call_group(&"district_atmosphere", &"set_render_profile", lighting_quality)
	window.get_tree().call_group(&"district_atmosphere", &"set_graphics_overrides",
			shadow_distance, water_detail, fog_density, reflections)


func apply_graphics(window: Window) -> void:
	prepare_render_features(window)
	Engine.max_fps = FPS_LIMITS[fps_limit]
	# The viewport is still entering its scene tree on a normal game launch.
	# Share the pending node across repeated settings applications until it is attached.
	var adaptive := window.get_node_or_null("DynamicResolution") as DynamicResolution
	if adaptive == null:
		adaptive = window.get_meta(&"pending_dynamic_resolution", null) as DynamicResolution if window.has_meta(&"pending_dynamic_resolution") else null
		if adaptive == null:
			adaptive = DynamicResolution.new()
			adaptive.name = "DynamicResolution"
			window.set_meta(&"pending_dynamic_resolution", adaptive)
			adaptive.tree_entered.connect(func() -> void: window.remove_meta(&"pending_dynamic_resolution"), CONNECT_ONE_SHOT)
			window.add_child.call_deferred(adaptive)
	var use_adaptive := dynamic_resolution and scaling_method != 0
	window.set_meta(&"adaptive_render_timing", use_adaptive)
	RenderingServer.viewport_set_measure_render_time(window.get_viewport_rid(),
			use_adaptive or bool(window.get_meta(&"overlay_render_timing", false)))
	adaptive.configure(window, use_adaptive, 1.0 if scaling_method == 0 else render_scale, resolution_min, resolution_target)
	window.get_tree().call_group(&"fps_diagnostics", &"set_show_fps", show_fps)
	window.get_tree().call_group(&"contact_effects", &"set_quality", contact_effects)
	window.get_tree().call_group(&"city_render_chunks", &"set_profile", city_detail)
	window.get_tree().call_group(&"district_atmosphere", &"set_weather_quality", weather_quality)
	window.get_tree().call_group(&"city_render_chunks", &"set_distance_scales", view_distance, vegetation_distance)
	window.get_tree().call_group(&"street_citizens", &"set_full_simulation_distance", npc_simulation_distance)
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)


func apply_audio() -> void:
	_set_volume(&"Master", volume)
	for bus in MIX_BUSES:
		_set_volume(bus, audio_levels.get(bus, 1.0))
	for bus in [&"Animals", &"World"]:
		_set_volume(bus, audio_levels.get(&"Ambience", 1.0))
	var master := AudioServer.get_bus_index(&"Master")
	if AudioServer.get_bus_effect_count(master) > 0:
		var compressor := AudioServer.get_bus_effect(master, 0) as AudioEffectCompressor
		if compressor:
			compressor.threshold = [-5.0, -10.0, -21.0, lerpf(-5.0, -21.0, custom_compression)][dynamic_range]
			compressor.ratio = [1.35, 2.0, 3.2, lerpf(1.35, 3.2, custom_compression)][dynamic_range]


func _set_volume(bus: StringName, value: float) -> void:
	var index := AudioServer.get_bus_index(bus)
	if index >= 0:
		AudioServer.set_bus_mute(index, value <= 0.001)
		AudioServer.set_bus_volume_db(index, linear_to_db(maxf(value, 0.001)))


func save_values(path: String = PATH) -> Error:
	var config := ConfigFile.new()
	config.set_value("audio", "master", volume)
	for bus in MIX_BUSES:
		config.set_value("audio", String(bus).to_lower(), audio_levels.get(bus, 1.0))
	config.set_value("audio", "dynamic_range", dynamic_range)
	config.set_value("audio", "spatial_quality", spatial_quality)
	config.set_value("audio", "custom_compression", custom_compression)
	config.set_value("graphics", "render_scale", render_scale)
	config.set_value("graphics", "vsync", vsync)
	config.set_value("graphics", "show_fps", show_fps)
	config.set_value("graphics", "contact_effects", contact_effects)
	config.set_value("graphics", "city_detail", city_detail)
	config.set_value("graphics", "lighting_quality", lighting_quality)
	config.set_value("graphics", "weather_quality", weather_quality)
	config.set_value("graphics", "shadow_quality", shadow_quality)
	config.set_value("graphics", "antialiasing", antialiasing)
	config.set_value("graphics", "texture_quality", texture_quality)
	config.set_value("graphics", "scaling_method", scaling_method)
	config.set_value("graphics", "fsr_sharpness", fsr_sharpness)
	config.set_value("graphics", "fps_limit", fps_limit)
	config.set_value("graphics", "dynamic_resolution", dynamic_resolution)
	config.set_value("graphics", "resolution_target", resolution_target)
	config.set_value("graphics", "resolution_min", resolution_min)
	config.set_value("graphics", "shadow_distance", shadow_distance)
	config.set_value("graphics", "view_distance", view_distance)
	config.set_value("graphics", "vegetation_distance", vegetation_distance)
	config.set_value("graphics", "npc_simulation_distance", npc_simulation_distance)
	config.set_value("graphics", "water_detail", water_detail)
	config.set_value("graphics", "fog_density", fog_density)
	config.set_value("graphics", "reflections", reflections)
	config.set_value("driving", "mode", driving_mode)
	config.set_value("driving", "camera_shake", camera_shake)
	config.set_value("camera", "walk_motion", walk_camera)
	return config.save(path)
