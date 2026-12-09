extends Node3D
## Short synthesized, loop-safe recordings shared by every occupied vehicle.

const RATE := 22050
static var _shared_sample_ids: Dictionary[StringName, int] = {}
var _samples: Dictionary[StringName, AudioStreamWAV] = {}
var _motor: AudioStreamPlayer3D
var _road: AudioStreamPlayer3D
var _slide: AudioStreamPlayer3D
var _signal: AudioStreamPlayer3D
var _running := false
var _gear := 1
var _phase := 0.0


func _ready() -> void:
	_motor = _player(&"motor", true)
	_road = _player(&"road", true)
	_slide = _player(&"slide", true)
	_signal = _player(&"horn", false)


func _exit_tree() -> void:
	for channel in [_motor, _road, _slide, _signal]:
		if is_instance_valid(channel):
			channel.stop()
			channel.stream = null
	_samples.clear()


func _player(kind: StringName, loop: bool) -> AudioStreamPlayer3D:
	var channel := AudioStreamPlayer3D.new()
	channel.stream = _sample(kind, loop)
	channel.max_distance = 36.0
	channel.unit_size = 3.0
	channel.volume_db = -45.0
	add_child(channel)
	return channel


func update_audio(running: bool, rpm: float, throttle: float, gear: int, speed: float,
		roughness: float, slip: float, braking: bool, health: float, road_tone: float, delta: float) -> void:
	if running and not _running:
		_play(&"start", -14.0)
	elif gear != _gear and running:
		_play(&"shift", -18.0)
	_running = running
	_gear = gear
	_phase = fposmod(_phase + delta * (5.0 + rpm * 0.009), TAU)
	var misfire := 1.0 - (1.0 - smoothstep(0.16, 0.64, health)) * pow(maxf(0.0, sin(_phase)), 5.0) * 0.76
	_mix(_motor, (0.22 + throttle * 0.28) * misfire if running else 0.0,
			clampf(rpm / 470.0, 0.5, 2.4) * lerpf(0.77, 1.0, health))
	_mix(_road, clampf(speed * roughness * 0.033, 0.0, 0.35), 0.64 + speed * 0.05 + road_tone)
	_mix(_slide, clampf(speed * (slip * 0.055 + 0.012 * float(braking)), 0.0, 0.43),
			lerpf(0.68, 1.12, clampf(slip, 0.0, 1.0)))


func horn() -> void:
	_play(&"horn", -8.0)


func _mix(channel: AudioStreamPlayer3D, gain: float, pitch: float) -> void:
	if gain < 0.012:
		if channel.playing:
			channel.stop()
		return
	channel.pitch_scale = pitch
	channel.volume_db = linear_to_db(gain)
	if not channel.playing:
		channel.play()


func _play(kind: StringName, volume: float) -> void:
	_signal.stream = _sample(kind, false)
	_signal.volume_db = volume
	_signal.play()


func _sample(kind: StringName, loop: bool) -> AudioStreamWAV:
	if _samples.has(kind):
		return _samples[kind]
	var shared_id := _shared_sample_ids.get(kind, 0) as int
	if is_instance_id_valid(shared_id):
		var shared := instance_from_id(shared_id) as AudioStreamWAV
		_samples[kind] = shared
		return shared
	var count := RATE if loop else roundi(RATE * 0.32)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1899
	var noise := 0.0
	for index in count:
		var t := float(index) / RATE
		noise = lerpf(noise, rng.randf_range(-1.0, 1.0), 0.22)
		var pulse := exp(-18.0 * fposmod(t * 4.0, 1.0))
		var envelope := sin(PI * index / count)
		var sample := 0.0
		match kind:
			&"motor":
				sample = pulse * (sin(TAU * 72.0 * t) * 0.5 + noise * 0.55) + 0.09 * sin(TAU * 44.0 * t)
			&"road":
				sample = noise * 0.62 * (0.65 + 0.35 * sin(TAU * 21.0 * t))
			&"slide":
				sample = noise * 0.61 + sin(TAU * 610.0 * t) * sin(TAU * 9.0 * t) * 0.13
			&"horn":
				sample = envelope * (sin(TAU * 238.0 * t) * 0.48 + sin(TAU * 477.0 * t) * 0.24)
			&"start":
				sample = envelope * pulse * (noise * 0.52 + sin(TAU * (72.0 * t + 95.0 * t * t)) * 0.5)
			&"shift":
				sample = noise * envelope * exp(-8.0 * t)
		data.encode_s16(index * 2, roundi(clampf(sample, -1.0, 1.0) * 30000.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = data
	if loop:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_end = count
	_samples[kind] = stream
	_shared_sample_ids[kind] = stream.get_instance_id()
	return stream
