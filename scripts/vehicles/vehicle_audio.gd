extends Node3D

const GameAudio = preload("res://scripts/audio/audio_manager.gd")
## Projects powertrain and tire state into shared, distance-budgeted audio layers.

const Samples = preload("res://scripts/audio/audio_samples.gd")
const Surface = preload("res://scripts/vehicles/vehicle_surface.gd")
const Powertrain = preload("res://scripts/vehicles/vehicle_powertrain.gd")
const ROAD := [&"wheel", &"wheel_soft", &"wheel_wet", &"wheel_wood"]
const VICTORIA := [&"victoria_idle", &"victoria_low", &"victoria_mid", &"victoria_high"]
const RACER := [&"racer_idle", &"racer_low", &"racer_mid", &"racer_high"]
static var _horn_stream: AudioStreamWAV

var engine_family := "victoria"
var racing: bool:
	get:
		return engine_family == "racer"
var _running := false
var _gear := 1
var _braking := false
var _phase := 0.0
var _cranking := 0.0
var _last_revs := 0.0
var _shift_direction := 0.0


func update_audio(engine: Powertrain, speed: float, roughness: float, slip: float,
		braking: bool, health: float, kind: int, wetness: float, delta: float) -> void:
	var rpm_ratio := clampf(inverse_lerp(engine.profile.idle_rpm, engine.profile.redline_rpm, engine.rpm), 0.0, 1.0)
	var near := GameAudio.instance.audible(global_position, 55.0)
	var electric := engine_family == "romanov"
	var gear_changed := engine.gear != _gear
	if not electric and engine.running != _running:
		_cranking = 0.71 if engine.running else 0.0
		if near:
			var suffix := "crank" if engine.running else ("stall" if engine.stalled else "stop")
			var key := StringName(("racer_" if racing else "victoria_") + suffix)
			var pitch := 1.0 if engine.running else lerpf(0.94, 1.35, _last_revs)
			GameAudio.instance.play_event(key, self, global_position, 0.0, &"Vehicles", -1, pitch)
	elif near and not electric and engine.running and gear_changed:
		_shift_direction = signf(engine.gear - _gear)
		GameAudio.instance.play_event(&"gear_engage", self, global_position, 5.0 if racing else 2.5, &"Vehicles", 12)
	if near and braking and not _braking and speed > 1.5:
		GameAudio.instance.play_event(&"scuff", self, global_position, -3.0, &"Vehicles")
	_running = engine.running
	_gear = engine.gear
	_braking = braking
	_last_revs = rpm_ratio
	_cranking = maxf(0.0, _cranking - delta)
	if not near:
		return
	if electric:
		_mix_electric(speed, engine.throttle, gear_changed)
	else:
		var clutch := smoothstep(0.0, 0.22, engine.shift_left)
		_mix_combustion(rpm_ratio, engine.throttle, health, clutch, delta)
		GameAudio.instance.set_loop(&"transmission", self,
				minf(speed * 0.011, 0.085) * float(engine.gear != 0) * (1.0 - clutch * 0.72), 0.70 + speed * 0.054)
		GameAudio.instance.set_loop(&"overrun", self,
				smoothstep(0.25, 0.82, rpm_ratio) * (1.0 - smoothstep(0.02, 0.24, engine.throttle))
				* float(engine.running) * (0.25 if racing else 0.13), 0.80 + 0.42 * rpm_ratio)
	var tire_kind := &"wheel"
	if kind == Surface.Kind.WOOD:
		tire_kind = &"wheel_wood"
	elif wetness > 0.32:
		tire_kind = &"wheel_wet"
	elif kind in [Surface.Kind.DIRT, Surface.Kind.MUD, Surface.Kind.GRASS, Surface.Kind.SAND]:
		tire_kind = &"wheel_soft"
	for key in ROAD:
		GameAudio.instance.set_loop(key, self, clampf(speed * roughness * 0.032, 0.0, 0.24) if key == tire_kind else 0.0,
				0.72 + speed * 0.062)
	GameAudio.instance.set_loop(&"slide", self, clampf(speed * (slip * 0.079 + float(braking) * 0.013), 0.0, 0.33),
			lerpf(0.64, 1.05, clampf(slip, 0.0, 1.0)))


func _mix_combustion(rpm_ratio: float, throttle: float, health: float, clutch: float, delta: float) -> void:
	_phase = fposmod(_phase + delta * (5.0 + rpm_ratio * 10.0), TAU)
	var misfire := 1.0 - (1.0 - smoothstep(0.16, 0.64, health)) * pow(maxf(0.0, sin(_phase)), 5.0) * 0.76
	var catch_up := 1.0 - smoothstep(0.05, 0.48, _cranking)
	var engine_gain := lerpf(0.32, 0.62, throttle) if racing else lerpf(0.21, 0.46, throttle)
	var load_gain := engine_gain * (1.0 - clutch * 0.68) * misfire * catch_up * float(_running)
	var stage := rpm_ratio * 3.0
	var tuning := (1.0 - clutch * _shift_direction * 0.13) * lerpf(0.86, 1.0, health)
	var layers := RACER if racing else VICTORIA
	var lower := mini(floori(stage), layers.size() - 2)
	var desired := lerpf(GameAudio.Library.ENGINE_PULSES[layers[lower]],
			GameAudio.Library.ENGINE_PULSES[layers[lower + 1]], stage - lower)
	for index in layers.size():
		# Keep equal power between bands and match their pulse rates.
		var blend := cos(minf(1.0, absf(stage - index)) * PI * 0.5)
		var rate := float(GameAudio.Library.ENGINE_PULSES[layers[index]])
		GameAudio.instance.set_loop(layers[index], self, load_gain * blend, desired / rate * tuning)
	GameAudio.instance.set_loop(&"valves", self, load_gain * (0.10 + rpm_ratio * 0.10),
			lerpf(0.76, 1.37, rpm_ratio) * tuning)


func _mix_electric(speed: float, throttle: float, controller_changed: bool) -> void:
	var effort := clampf(throttle, 0.0, 1.0)
	var motion := smoothstep(0.1, 6.0, speed)
	GameAudio.instance.set_loop(&"romanov_motor", self, motion * (0.055 + effort * 0.11) + effort * 0.032,
			0.82 + motion * 0.42)
	GameAudio.instance.set_loop(&"romanov_drive", self, motion * 0.12, 0.7 + motion * 0.58)
	if controller_changed:
		GameAudio.instance.play_event(&"action", self, global_position, -5.0, &"Vehicles")


func horn() -> void:
	if not GameAudio.instance.audible(global_position, 48.0):
		return
	if _horn_stream == null:
		_horn_stream = Samples.render(1899, 0.44, 238.0, 3.8, 0.08, 0.5)
	GameAudio.instance.play_stream(_horn_stream, global_position, -6.0, 15, &"Vehicles")


func impact(at: Vector3, closing: float, material: StringName) -> void:
	if GameAudio.instance.audible(at, 35.0):
		var key := &"creak" if material in [&"wood", &"parquet"] else &"body"
		GameAudio.instance.play_event(key, self, at, lerpf(-5.0, 9.0, smoothstep(1.0, 8.0, closing)), &"Vehicles", 16)
