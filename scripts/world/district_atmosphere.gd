extends Node3D

signal minute_changed(minute_of_day: int)

enum Weather { CLEAR, OVERCAST, RAIN }

const WEATHER_INTERVALS := [125.0, 95.0, 80.0]
const WEATHER_CLOUD_COVER := [0.0, 0.72, 1.0]
const LAMP_COUNT := 12
const LAMP_DISTANCE := 42.0

@export_range(0.0, 24.0, 0.1) var start_hour := 16.0
@export_range(60.0, 3600.0, 1.0) var day_duration := 1440.0

var hour: float
var _last_time_usec: int
var weather := Weather.CLEAR
var _weather_elapsed := 0.0
var _cloud_cover := 0.0
var _rain_strength := 0.0
var _lighting_elapsed := 0.0
var _lamp_elapsed := 0.0
var _lamps: Array[OmniLight3D] = []
var _environment: Environment
var _sky: ProceduralSkyMaterial

@onready var _sun: DirectionalLight3D = $DirectionalLight3D
@onready var _moon: DirectionalLight3D = $Moon
@onready var _rain: GPUParticles3D = $Rain


func _ready() -> void:
	hour = fposmod(start_hour, 24.0)
	_last_time_usec = Time.get_ticks_usec()
	_environment = $WorldEnvironment.environment
	_sky = _environment.sky.sky_material
	for index in LAMP_COUNT:
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.62, 0.30)
		light.omni_range = 6.5
		light.omni_attenuation = 1.35
		light.hide()
		add_child(light)
		_lamps.append(light)
	_update_lighting()


func _process(delta: float) -> void:
	var now := Time.get_ticks_usec()
	var elapsed := (now - _last_time_usec) / 1000000.0
	_last_time_usec = now
	_set_hour(hour + elapsed * 24.0 / day_duration)
	_weather_elapsed += delta
	if _weather_elapsed >= WEATHER_INTERVALS[weather]:
		_next_weather()

	_cloud_cover = move_toward(_cloud_cover, WEATHER_CLOUD_COVER[weather], delta / 16.0)
	_rain_strength = move_toward(_rain_strength, float(weather == Weather.RAIN), delta / 10.0)
	_lighting_elapsed += delta
	if _lighting_elapsed >= 0.125:
		_lighting_elapsed = 0.0
		_update_lighting()

	var camera := get_viewport().get_camera_3d()
	_rain.emitting = camera != null and _rain_strength > 0.0
	if _rain.emitting:
		_rain.global_position = camera.global_position + Vector3.UP * 8.0
		_rain.amount_ratio = _rain_strength

	_lamp_elapsed += delta
	if _lamp_elapsed >= 0.3:
		_lamp_elapsed = 0.0
		_update_lamps(camera)



func minute_of_day() -> int:
	return floori(hour * 60.0)


func _set_hour(value: float) -> void:
	var previous := minute_of_day()
	hour = fposmod(value, 24.0)
	var current := minute_of_day()
	if current != previous:
		minute_changed.emit(current)


func _unhandled_key_input(event: InputEvent) -> void:
	if get_tree().paused or not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.physical_keycode:
		KEY_F5:
			_set_hour(hour + 4.0)
			_update_lighting()
			_update_lamps(get_viewport().get_camera_3d())
		KEY_F6:
			_next_weather()
		_:
			return
	get_viewport().set_input_as_handled()


func _next_weather() -> void:
	weather = ((weather + 1) % Weather.size()) as Weather
	_weather_elapsed = 0.0


func _sun_height() -> float:
	return sin((hour - 6.0) * TAU / 24.0)


func set_overview_lighting(enabled: bool) -> void:
	if enabled:
		_apply_lighting(start_hour, 0.0, 0.0, 39.0)
	else:
		_last_time_usec = Time.get_ticks_usec()
		_update_lighting()


func _update_lighting() -> void:
	_apply_lighting(hour, _cloud_cover, _rain_strength)


func _apply_lighting(lighting_hour: float, cloud_cover: float, rain_strength: float, overview_elevation := 0.0) -> void:
	var height := sin((lighting_hour - 6.0) * TAU / 24.0)
	var day := smoothstep(-0.15, 0.23, height)
	var twilight := (1.0 - smoothstep(0.02, 0.42, absf(height))) * (1.0 - 0.82 * cloud_cover)
	var azimuth := 16.0 + (lighting_hour - 16.0) * 15.0
	var elevation := overview_elevation if overview_elevation > 0.0 else height * 48.0
	_sun.rotation_degrees = Vector3(-elevation, azimuth, 0.0)
	_sun.light_energy = 1.06 * smoothstep(0.0, 0.48, height) * (1.0 - 0.84 * cloud_cover)
	var sun_color_blend := smoothstep(0.05, 0.72, height)
	_sun.light_color = Color(1.0, 0.68, 0.43).lerp(Color(1.0, 0.96, 0.86), sun_color_blend)
	_sun.visible = _sun.light_energy > 0.005
	_moon.rotation_degrees = Vector3(height * 42.0, azimuth + 180.0, 0.0)
	_moon.light_energy = 0.25 * smoothstep(0.04, 0.65, -height) * (1.0 - 0.78 * cloud_cover)
	_moon.visible = _moon.light_energy > 0.005

	var top := Color(0.045, 0.075, 0.15).lerp(Color(0.31, 0.49, 0.72), day)
	var horizon := Color(0.12, 0.17, 0.26).lerp(Color(0.72, 0.77, 0.82), day)
	var overcast := Color(0.10, 0.12, 0.16).lerp(Color(0.47, 0.52, 0.59), day)
	_sky.sky_top_color = top.lerp(overcast, cloud_cover)
	horizon = horizon.lerp(Color(0.90, 0.47, 0.28), twilight * 0.75)
	_sky.sky_horizon_color = horizon.lerp(overcast.lightened(0.09), cloud_cover)
	_sky.ground_horizon_color = _sky.sky_horizon_color
	_sky.ground_bottom_color = _sky.sky_top_color.darkened(0.25)

	_environment.ambient_light_color = Color(0.47, 0.57, 0.80).lerp(Color(0.88, 0.89, 0.92), day)
	_environment.ambient_light_energy = lerpf(0.19, 0.70, day) * (1.0 - 0.18 * cloud_cover)
	_environment.fog_light_color = _sky.sky_horizon_color.lerp(_sky.sky_top_color, 0.4)
	_environment.fog_density = 0.00115 + 0.0018 * cloud_cover + 0.0026 * rain_strength


func _update_lamps(camera: Camera3D) -> void:
	var effective_sun_height := _sun_height() - 0.18 * _cloud_cover
	var energy := lerpf(1.85, 0.0, smoothstep(-0.10, 0.28, effective_sun_height))
	var nearby: Array[Node3D] = []
	if camera != null and energy > 0.02:
		var camera_position := camera.global_position
		for lamp: Node3D in get_tree().get_nodes_in_group(&"district_lamp"):
			if lamp.global_position.distance_squared_to(camera_position) < LAMP_DISTANCE * LAMP_DISTANCE:
				nearby.append(lamp)
		nearby.sort_custom(func(a: Node3D, b: Node3D) -> bool:
			var distance_a := a.global_position.distance_squared_to(camera_position)
			var distance_b := b.global_position.distance_squared_to(camera_position)
			return distance_a < distance_b
		)
	for index in _lamps.size():
		var light := _lamps[index]
		light.visible = index < nearby.size()
		if light.visible:
			light.global_position = nearby[index].global_position
			light.light_energy = energy
