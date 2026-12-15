extends Node3D

signal minute_changed(minute_of_day: int)

enum Weather { CLEAR, OVERCAST, RAIN, FOG }

const WEATHER_INTERVALS := [125.0, 95.0, 80.0, 92.0]
const WEATHER_CLOUD_COVER := [0.0, 0.72, 1.0, 0.83]
const MORNING_HOUR := 7.0
const SUN_SHADOW_DISTANCES := [30.0, 55.0, 100.0, 170.0]
const RainField = preload("res://scripts/world/rain_contact_field.gd")
const GroundPools = preload("res://scripts/world/gas_light_pools.gd")
const LAMP_MANTLES := preload("res://materials/distant_gas_mantle.gdshader")
const LAMP_BUDGETS := [4, 6, 10, 12]
const LAMP_COUNT := 12
const LAMP_DISTANCE := 42.0
const LAMP_STEP_SQ := GroundPools.SAMPLE_STEP * GroundPools.SAMPLE_STEP

@export_range(0.0, 24.0, 0.1) var start_hour := 16.0
@export_range(60.0, 3600.0, 1.0) var day_duration := 1440.0

var hour: float
var day_index := 0
var _last_time_usec: int
var weather := Weather.CLEAR
var _weather_elapsed := 0.0
var _cloud_cover := 0.0
var _fog_strength := 0.0
var _rain_strength := 0.0
var _surface_wetness := 0.0
var _lighting_elapsed := 0.0
var _lamp_elapsed := 0.0
var _render_profile := -1
var _shadow_quality := 1
var _weather_quality := -1
var _shadow_scale := 1.0
var _water_scale := 1.0
var _fog_scale := 1.0
var _reflections := true
var _lamps: Array[OmniLight3D] = []
var _street_lamp_cells: Dictionary = {}
var _ground_pools: GroundPools
var _distant_mantles: MultiMeshInstance3D
var _lamp_sites: Array[Vector3] = []
var _lamp_sample_position := Vector3.INF
var _lamp_fade_eye := Vector3.INF
var _lamp_distances := PackedFloat32Array()
var _applied_lamp_count := -1
var _applied_lamp_energy := -1.0
var _palette_day := -1.0
var _palette_twilight := -1.0
var _palette_cover := -1.0
var _environment: Environment
var _sky: ShaderMaterial
var _audio := preload("res://scripts/audio/district_audio.gd").new()
var _wind := Vector2.ZERO

@onready var _sun: DirectionalLight3D = $DirectionalLight3D
@onready var _moon: DirectionalLight3D = $Moon
@onready var _rain: RainField = $Rain


func _ready() -> void:
	add_to_group(&"district_atmosphere")
	add_child(_audio)
	hour = fposmod(start_hour, 24.0)
	_update_window_clock()
	_last_time_usec = Time.get_ticks_usec()
	_environment = $WorldEnvironment.environment
	_sky = _environment.sky.sky_material
	set_render_profile(1)
	for index in LAMP_COUNT:
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.69, 0.40)
		light.omni_range = 7.6
		light.omni_attenuation = 1.65
		light.hide()
		add_child(light)
		_lamps.append(light)
	_update_lighting()


func _process(delta: float) -> void:
	_wind += Vector2(0.018, 0.007) * delta
	var now := Time.get_ticks_usec()
	var elapsed := (now - _last_time_usec) / 1000000.0
	_last_time_usec = now
	_set_hour(hour + elapsed * 24.0 / day_duration)
	_weather_elapsed += delta
	if _weather_elapsed >= WEATHER_INTERVALS[weather]:
		_next_weather()

	_fog_strength = move_toward(_fog_strength, float(weather == Weather.FOG), delta / 16.0)
	_cloud_cover = move_toward(_cloud_cover, WEATHER_CLOUD_COVER[weather], delta / 16.0)
	_rain_strength = move_toward(_rain_strength, float(weather == Weather.RAIN), delta / 10.0)
	var drying_time := 25.0 if _rain_strength > _surface_wetness else 95.0
	_surface_wetness = move_toward(_surface_wetness, _rain_strength, delta / drying_time)
	_lighting_elapsed += delta
	if _lighting_elapsed >= 0.125:
		_lighting_elapsed = 0.0
		_update_lighting()

	var camera := get_viewport().get_camera_3d()
	_audio.update_mix(camera, hour, _rain_strength, _surface_wetness, delta)
	_rain.update_field(camera, _rain_strength, delta)

	_lamp_elapsed += delta
	# Track a moving eye for continuous crossfades, but only refresh the
	# actual spatial selection after a metre. Retain the idle/daytime poll.
	if _lamp_elapsed >= 0.3 or (_ground_pools and _ground_pools.visible and camera
			and _lamp_fade_eye != camera.global_position):
		_lamp_elapsed = 0.0
		_update_lamps(camera)



func rain_intensity() -> float:
	return _rain_strength


func surface_wetness() -> float:
	return _surface_wetness


func minute_of_day() -> int:
	return floori(hour * 60.0)


func restore_city_time(absolute_minute: int) -> void:
	day_index = absolute_minute / 1440
	hour = (posmod(absolute_minute, 1440) + 0.001) / 60.0
	_update_window_clock()
	_last_time_usec = Time.get_ticks_usec()
	_audio.reset_clock(minute_of_day())
	_update_lighting()


func advance_city_time(minutes: int) -> void:
	_set_hour(hour + float(minutes) / 60.0)


func sleep_until_morning() -> void:
	_set_hour(24.0 + MORNING_HOUR)
	_audio.reset_clock(minute_of_day())
	_last_time_usec = Time.get_ticks_usec()
	_update_lighting()
	_update_lamps(get_viewport().get_camera_3d())


func set_render_profile(value: int) -> void:
	var profile := clampi(value, 0, SUN_SHADOW_DISTANCES.size() - 1)
	if profile == _render_profile:
		return
	_render_profile = profile
	var forward_plus := RenderingServer.get_current_rendering_method() == "forward_plus"
	_environment.ssr_enabled = forward_plus and profile >= 2 and _reflections
	_environment.ssao_enabled = forward_plus and profile >= 2
	RenderingServer.global_shader_parameter_set(&"district_water_detail", _water_scale)
	_apply_weather_quality()
	_sun.directional_shadow_max_distance = SUN_SHADOW_DISTANCES[profile] * _shadow_scale
	_moon.directional_shadow_max_distance = minf(70.0, _sun.directional_shadow_max_distance)


func set_shadow_quality(quality: int) -> void:
	_shadow_quality = clampi(quality, 0, 3)
	_sun.directional_shadow_mode = [DirectionalLight3D.SHADOW_ORTHOGONAL,
			DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS, DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS,
			DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS][_shadow_quality]


func set_weather_quality(quality: int) -> void:
	_weather_quality = clampi(quality, 0, 3)
	_apply_weather_quality()


func _apply_weather_quality() -> void:
	var quality := _render_profile if _weather_quality < 0 else _weather_quality
	_sky.set_shader_parameter(&"cloud_octaves", [2, 3, 4, 4][quality])
	_rain.set_quality(quality)


func set_graphics_overrides(shadow: float, water: float, fog: float, reflections: bool) -> void:
	if _shadow_scale == shadow and _water_scale == water and _fog_scale == fog and _reflections == reflections:
		return
	_shadow_scale = shadow
	_water_scale = water
	_fog_scale = fog
	_reflections = reflections
	var profile := _render_profile
	_render_profile = -1
	set_render_profile(profile)
	_update_lighting()


# The silhouettes behind the glass move every frame, between lighting ticks.
func _update_window_clock() -> void:
	RenderingServer.global_shader_parameter_set(&"district_minutes", day_index * 1440.0 + hour * 60.0)


func _set_hour(value: float) -> void:
	var previous := minute_of_day()
	var previous_day := day_index
	day_index += floori(value / 24.0)
	hour = fposmod(value, 24.0)
	_update_window_clock()
	var current := minute_of_day()
	if current != previous or day_index != previous_day:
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
			_next_weather(true)
		_:
			return
	get_viewport().set_input_as_handled()


func _next_weather(manual := false) -> void:
	if weather == Weather.RAIN and not manual and randf() >= 0.32:
		weather = Weather.CLEAR
	else:
		weather = ((weather + 1) % Weather.size()) as Weather
	_weather_elapsed = 0.0


func _sun_height() -> float:
	return sin((hour - 6.0) * TAU / 24.0)


func _update_lighting() -> void:
	var height := _sun_height()
	var day := smoothstep(-0.15, 0.23, height)
	var twilight := (1.0 - smoothstep(0.02, 0.42, absf(height))) * (1.0 - 0.82 * _cloud_cover)
	var azimuth := 43.0 + (hour - 16.0) * 15.0
	_sun.rotation_degrees = Vector3(-height * 48.0, azimuth, 0.0)
	_sun.light_energy = 1.07 * smoothstep(0.0, 0.48, height) * (1.0 - 0.84 * _cloud_cover)
	var sun_color_blend := smoothstep(0.05, 0.72, height)
	_sun.light_color = Color(1.0, 0.68, 0.43).lerp(Color(1.0, 0.96, 0.86), sun_color_blend)
	var camera := get_viewport().get_camera_3d()
	var outdoors := camera == null or not camera.is_in_group(&"interior_camera")
	var east := camera.global_position.x if camera and outdoors else 0.0
	var corridor := absf(camera.global_position.z+27) if camera else INF
	var woods := (1.0-smoothstep(45,76,corridor)) * smoothstep(335,395,east) * (1.0-smoothstep(512,533,east))
	var tunnel := (1.0-smoothstep(6,12,corridor)) * smoothstep(517,535,east) * (1.0-smoothstep(567,585,east))
	_sun.light_energy *= 1.0 - .42*woods
	_sun.visible = outdoors and _sun.light_energy > 0.005
	_moon.rotation_degrees = Vector3(height * 42.0, azimuth + 180.0, 0.0)
	_moon.light_energy = 0.25 * smoothstep(0.04, 0.65, -height) * (1.0 - 0.78 * _cloud_cover)
	_moon.visible = outdoors and _moon.light_energy > 0.005

	# Dawn, dusk and changing weather still update on every lighting tick.
	# During the flat parts of the curves only the palette is stationary.
	if day != _palette_day or twilight != _palette_twilight or _cloud_cover != _palette_cover:
		_update_palette(day, twilight)
	_sky.set_shader_parameter(&"wind", _wind)
	_sky.set_shader_parameter(&"sun_direction", _sun.global_basis.z)
	_sky.set_shader_parameter(&"moon_direction", _moon.global_basis.z)
	_sky.set_shader_parameter(&"sun_strength", _sun.light_energy)
	_sky.set_shader_parameter(&"moon_strength", _moon.light_energy)

	_environment.fog_density = (0.0018 + 0.00165 * _cloud_cover + 0.0025 * _rain_strength + 0.016 * _fog_strength) * _fog_scale
	_environment.fog_density += .009 * woods * _fog_scale
	_environment.ambient_light_energy = lerpf(0.12,0.44,day) * (1.0-.11*_cloud_cover) * (1.0-.27*woods-.70*tunnel)
	_environment.fog_sky_affect = lerpf(0.20, 0.80, _fog_strength)
	RenderingServer.global_shader_parameter_set(&"district_rain", _rain_strength)
	RenderingServer.global_shader_parameter_set(&"district_wetness", _surface_wetness)
	var lamp_level := _lamp_level()
	RenderingServer.global_shader_parameter_set(&"district_lamplight", lamp_level)
	if _distant_mantles:
		_distant_mantles.visible = outdoors and lamp_level > 0.001
	if _ground_pools:
		_ground_pools.visible = _distant_mantles.visible


func _update_palette(day: float, twilight: float) -> void:
	_palette_day = day
	_palette_twilight = twilight
	_palette_cover = _cloud_cover
	var top := Color(0.041, 0.054, 0.089).lerp(Color(0.34, 0.50, 0.67), day)
	var horizon := Color(0.12, 0.17, 0.26).lerp(Color(0.71, 0.76, 0.80), day)
	var overcast := Color(0.10, 0.12, 0.16).lerp(Color(0.47, 0.52, 0.59), day)
	top = top.lerp(overcast, _cloud_cover)
	horizon = horizon.lerp(Color(0.86, 0.57, 0.43), twilight * 0.68)
	horizon = horizon.lerp(overcast.lightened(0.09), _cloud_cover)
	var lit_cloud := Color("#3d4960").lerp(Color("#fff4e5"), day)
	lit_cloud = lit_cloud.lerp(Color("#eea98b"), twilight * 0.65)
	_sky.set_shader_parameter(&"zenith", top)
	_sky.set_shader_parameter(&"horizon", horizon)
	_sky.set_shader_parameter(&"cloud_light", lit_cloud.lerp(overcast.lightened(0.15), _cloud_cover))
	_sky.set_shader_parameter(&"cloud_shadow", overcast.darkened(0.22))
	_sky.set_shader_parameter(&"coverage", _cloud_cover)
	_environment.ambient_light_color = Color(0.54, 0.59, 0.71).lerp(Color(0.78, 0.84, 0.92), day)
	_environment.fog_light_color = horizon.lerp(top, 0.4)


func _lamp_level() -> float:
	var effective_sun_height := _sun_height() - 0.18 * _cloud_cover
	return 1.0 - smoothstep(-0.08, 0.24, effective_sun_height)


func active_lamp_count() -> int:
	var count := 0
	for light in _lamps:
		count += int(light.visible)
	return count


func index_street_lamps(district: Node3D) -> void:
	_street_lamp_cells.clear()
	_lamp_sample_position = Vector3.INF
	var centers := PackedVector3Array()
	var sites := PackedVector3Array()
	for lamp: Node3D in get_tree().get_nodes_in_group(&"district_lamp"):
		if district.is_ancestor_of(lamp):
			var site := lamp.global_position
			centers.append(to_local(site))
			sites.append(site)
			var cell := _lamp_cell(site)
			if not _street_lamp_cells.has(cell):
				_street_lamp_cells[cell] = PackedVector3Array()
			var positions: PackedVector3Array = _street_lamp_cells[cell]
			positions.append(site)
			_street_lamp_cells[cell] = positions

	_build_distant_mantles(centers)
	if not _ground_pools:
		_ground_pools = GroundPools.new()
		add_child(_ground_pools)
	_ground_pools.configure(sites)
	_ground_pools.visible = _distant_mantles.visible


## Street-detail HLOD can retire the real panes at 55 m. Keep the real
## flame positions as one static draw, separate from the pools on the ground;
## nothing here moves or reselects instances when the player/camera moves.
func _build_distant_mantles(centers: PackedVector3Array) -> void:
	if not _distant_mantles:
		_distant_mantles = MultiMeshInstance3D.new()
		_distant_mantles.name = "DistantGasMantles"
		_distant_mantles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_distant_mantles.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		var material := ShaderMaterial.new()
		material.shader = LAMP_MANTLES
		_distant_mantles.material_override = material
		add_child(_distant_mantles)
	if centers.is_empty():
		_distant_mantles.multimesh = null
		return
	var quads := MultiMesh.new()
	quads.transform_format = MultiMesh.TRANSFORM_3D
	quads.mesh = QuadMesh.new()
	quads.instance_count = centers.size()
	var bounds := AABB(centers[0], Vector3.ZERO)
	for i in centers.size():
		quads.set_instance_transform(i, Transform3D(Basis.IDENTITY, centers[i]))
		bounds = bounds.expand(centers[i])
	# The shader expands screen-facing quads to at most 2.4 m across.
	quads.custom_aabb = bounds.grow(1.7)
	_distant_mantles.multimesh = quads
	var camera := get_viewport().get_camera_3d()
	_distant_mantles.visible = (camera == null or not camera.is_in_group(&"interior_camera")) and _lamp_level() > 0.001


func _lamp_cell(site: Vector3) -> Vector2i:
	return Vector2i(floori(site.x / LAMP_DISTANCE), floori(site.z / LAMP_DISTANCE))


func _update_lamps(camera: Camera3D) -> void:
	var energy := 2.45 * _lamp_level()
	var outdoors := camera != null and not camera.is_in_group(&"interior_camera")
	var count := 0
	if outdoors and energy > 0.02:
		var position := camera.global_position
		if not _lamp_sample_position.is_finite() or _lamp_sample_position.distance_squared_to(position) >= LAMP_STEP_SQ:
			_sample_lamp_sites(position)
		count = mini(_lamp_sites.size(), LAMP_BUDGETS[_render_profile])
	# This pool is private. An unchanged selection, budget and exact energy
	# means all positions and per-mantle multipliers are still identical.
	var selection_changed := count != _applied_lamp_count
	if _ground_pools and (selection_changed or (camera and _lamp_fade_eye != camera.global_position)):
		_lamp_fade_eye = camera.global_position if camera else Vector3.INF
		_update_lamp_fade(count, selection_changed)
	if not selection_changed and (count == 0 or energy == _applied_lamp_energy):
		return
	_applied_lamp_count = count
	_applied_lamp_energy = energy
	for index in _lamps.size():
		var light := _lamps[index]
		light.visible = index < count
		if light.visible:
			var site := _lamp_sites[index]
			if light.global_position != site:
				light.global_position = site
			# A stable variation between mantles keeps the light pools distinct across camera updates.
			var mantle := 0.93 + 0.12 * fposmod(site.x * 0.37 + site.z * 0.13, 1.0)
			light.light_energy = energy * mantle


## The first omitted distance is continuous even where two sites trade
## rank. Re-evaluate just that distance on the small cached neighbourhood:
## using the stale order for the fade would make other lamps pulse at swaps.
func _update_lamp_fade(count: int, selection_changed: bool) -> void:
	# Up to one metre of movement since the last 42 m neighbourhood scan.
	var cutoff := LAMP_DISTANCE - GroundPools.SAMPLE_STEP if count > 0 else 0.0
	if count > 0 and count < _lamp_sites.size():
		_lamp_distances.resize(_lamp_sites.size())
		for i in _lamp_sites.size():
			_lamp_distances[i] = _lamp_fade_eye.distance_squared_to(_lamp_sites[i])
		_lamp_distances.sort()
		cutoff = minf(cutoff, sqrt(_lamp_distances[count]))
	if _ground_pools.set_handoff(cutoff) or selection_changed:
		for i in count:
			_ground_pools.fade_light(_lamps[i], _lamp_sites[i])


func _sample_lamp_sites(position: Vector3) -> void:
	_applied_lamp_count = -1
	_lamp_sample_position = position
	_lamp_sites.clear()
	var center := _lamp_cell(position)
	for x in range(-1, 2):
		for z in range(-1, 2):
			for site: Vector3 in _street_lamp_cells.get(center + Vector2i(x, z), []):
				if site.distance_squared_to(position) < LAMP_DISTANCE * LAMP_DISTANCE:
					_lamp_sites.append(site)
	_lamp_sites.sort_custom(func(a: Vector3, b: Vector3) -> bool:
		return a.distance_squared_to(position) < b.distance_squared_to(position))
