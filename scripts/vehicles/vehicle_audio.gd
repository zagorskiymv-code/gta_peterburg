extends Node3D

const GameAudio = preload("res://scripts/audio/audio_manager.gd")
## Projects powertrain and tire state into shared, distance-budgeted audio layers.

const Samples = preload("res://scripts/audio/audio_samples.gd")
const Surface = preload("res://scripts/vehicles/vehicle_surface.gd")
const ROAD := [&"wheel", &"wheel_soft", &"wheel_wet", &"wheel_wood"]
static var _horn_stream: AudioStreamWAV

var engine_family := "victoria"
var _running := false
var _gear := 1
var _braking := false
var _phase := 0.0


func update_audio(running: bool, rpm_ratio: float, throttle: float, gear: int, speed: float,
		roughness: float, slip: float, braking: bool, health: float, kind: int, wetness: float, delta: float) -> void:
	var previous_gear := _gear
	var near := GameAudio.instance.audible(global_position, 55.0)
	if near:
		if engine_family != "romanov" and running != _running:
			var transition := &"crank" if running else (&"stall" if health < 0.45 or throttle > 0.22 else &"engine_stop")
			GameAudio.instance.play_event(transition, self, global_position, 1.0, &"Vehicles")
		elif engine_family != "romanov" and running and gear != _gear:
			GameAudio.instance.play_event(&"action", self, global_position, 0.0, &"Vehicles")
		if braking and not _braking and speed > 1.5:
			GameAudio.instance.play_event(&"scuff", self, global_position, -3.0, &"Vehicles")
	_running = running
	_gear = gear
	_braking = braking
	if not near:
		return
	if engine_family == "romanov":
		_mix_electric(speed, throttle, gear != previous_gear)
	else:
		_mix_combustion(running, rpm_ratio, throttle, health, delta)
		GameAudio.instance.set_loop(&"transmission", self,
				minf(speed * 0.012, 0.095) * float(gear != 0), 0.70 + speed * 0.054)
		GameAudio.instance.set_loop(&"overrun", self,
				smoothstep(0.25, 0.82, rpm_ratio) * (1.0 - smoothstep(0.02, 0.24, throttle)) * float(running) * 0.12,
				0.80 + 0.42 * rpm_ratio)
	var tire_kind := &"wheel"
	if kind == Surface.Kind.WOOD:
		tire_kind = &"wheel_wood"
	elif wetness > 0.32:
		tire_kind = &"wheel_wet"
	elif kind in [Surface.Kind.DIRT, Surface.Kind.MUD, Surface.Kind.GRASS, Surface.Kind.SAND]:
		tire_kind = &"wheel_soft"
	for key in ROAD:
		GameAudio.instance.set_loop(key, self, clampf(speed * roughness * 0.043, 0.0, 0.34) if key == tire_kind else 0.0,
				0.72 + speed * 0.062)
	GameAudio.instance.set_loop(&"slide", self, clampf(speed * (slip * 0.079 + float(braking) * 0.013), 0.0, 0.33),
			lerpf(0.64, 1.05, clampf(slip, 0.0, 1.0)))


func _mix_combustion(running: bool, rpm_ratio: float, throttle: float, health: float, delta: float) -> void:
	_phase = fposmod(_phase + delta * (5.0 + rpm_ratio * 10.0), TAU)
	var misfire := 1.0 - (1.0 - smoothstep(0.16, 0.64, health)) * pow(maxf(0.0, sin(_phase)), 5.0) * 0.76
	var load_gain := (0.18 + throttle * 0.22) * misfire * float(running)
	var low := smoothstep(0.02, 0.29, rpm_ratio)
	var mid := smoothstep(0.24, 0.61, rpm_ratio)
	var high := smoothstep(0.56, 0.96, rpm_ratio)
	var pitch := lerpf(0.79, 1.23, rpm_ratio) * lerpf(0.87, 1.0, health)
	GameAudio.instance.set_loop(StringName(engine_family + "_idle"), self, load_gain * (1.0 - low), pitch)
	GameAudio.instance.set_loop(StringName(engine_family + "_low"), self, load_gain * low * (1.0 - mid), pitch)
	GameAudio.instance.set_loop(StringName(engine_family + "_mid"), self, load_gain * mid * (1.0 - high), pitch)
	GameAudio.instance.set_loop(StringName(engine_family + "_high"), self, load_gain * high, pitch)
	GameAudio.instance.set_loop(&"valves", self, load_gain * (0.20 + rpm_ratio * 0.24), pitch)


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
