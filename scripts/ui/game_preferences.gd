extends RefCounted

const GameAudio = preload("res://scripts/audio/audio_manager.gd")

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
var shadow_distance := 1.0
var view_distance := 1.0
var vegetation_distance := 1.0
var water_detail := 1.0
var fog_density := 1.0
var reflections := true
var driving_mode := 1
var camera_shake := 0.55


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
		shadow_distance = clampf(float(config.get_value("graphics", "shadow_distance", 1.0)), 0.5, 1.0)
		view_distance = clampf(float(config.get_value("graphics", "view_distance", 1.0)), 0.65, 1.0)
		vegetation_distance = clampf(float(config.get_value("graphics", "vegetation_distance", 1.0)), 0.5, 1.0)
		water_detail = clampf(float(config.get_value("graphics", "water_detail", 1.0)), 0.0, 1.0)
		fog_density = clampf(float(config.get_value("graphics", "fog_density", 1.0)), 0.5, 1.0)
		reflections = bool(config.get_value("graphics", "reflections", true))

		driving_mode = clampi(int(config.get_value("driving", "mode", 1)), 0, 2)
		camera_shake = clampf(float(config.get_value("driving", "camera_shake", 0.55)), 0.0, 1.0)


func apply(window: Window) -> void:
	apply_audio()
	GameAudio.instance.set_quality(spatial_quality)
	window.scaling_3d_scale = render_scale
	window.get_tree().call_group(&"fps_diagnostics", &"set_show_fps", show_fps)
	window.get_tree().call_group(&"contact_effects", &"set_quality", contact_effects)
	window.get_tree().call_group(&"city_render_chunks", &"set_profile", city_detail)
	window.get_tree().call_group(&"district_atmosphere", &"set_render_profile", city_detail)
	window.get_tree().call_group(&"city_render_chunks", &"set_distance_scales", view_distance, vegetation_distance)
	window.get_tree().call_group(&"district_atmosphere", &"set_graphics_overrides",
			shadow_distance, water_detail, fog_density, reflections)
	window.get_tree().call_group(&"district_driving", &"set_driving_preferences", driving_mode, camera_shake)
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
	config.set_value("graphics", "shadow_distance", shadow_distance)
	config.set_value("graphics", "view_distance", view_distance)
	config.set_value("graphics", "vegetation_distance", vegetation_distance)
	config.set_value("graphics", "water_detail", water_detail)
	config.set_value("graphics", "fog_density", fog_density)
	config.set_value("graphics", "reflections", reflections)
	config.set_value("driving", "mode", driving_mode)
	config.set_value("driving", "camera_shake", camera_shake)
	return config.save(path)
