extends RefCounted
## Deterministic Foley and mechanical layers. Frequencies are resonances in Hz.

const RATE := 24000

static func render(seed_value: int, duration: float, frequency: float, decay: float,
		texture: float, color: float, looping := false, pulse_rate := 0.0) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var count := roundi(RATE * duration)
	var data := PackedByteArray()
	data.resize(count * 2)
	var low := 0.0
	var body := 0.0
	for index in count:
		var t := float(index) / RATE
		var white := rng.randf_range(-1.0, 1.0)
		low = lerpf(low, white, color)
		body = lerpf(body, white, 0.025)
		var grain := pow(0.5 + 0.5 * sin(TAU * (27.0 * t + sin(t * 13.0))), 3.0)
		var tone := sin(TAU * frequency * t) + 0.29 * sin(TAU * frequency * 1.67 * t)
		var tail := exp(-decay * t)
		var contact := minf(1.0, t * 850.0) * tail
		var toe := maxf(0.0, t - 0.046)
		contact += 0.31 * minf(1.0, toe * 450.0) * exp(-decay * toe * 1.35)
		var sample := contact * (tone * (1.0 - texture) * 0.38 + (low + grain * white * 0.25) * texture)
		if looping:
			var shape := 0.72 + 0.19 * cos(TAU * t / duration) + 0.09 * cos(TAU * 3.0 * t / duration)
			var pulse := exp(-7.0 * fposmod(t * pulse_rate, 1.0)) if pulse_rate > 0.0 else 0.5
			sample = shape * (texture * (low * 0.65 + body) + (1.0 - texture) * pulse * tone * 0.42)
		var edge := 0.012 if looping else 0.025
		sample *= smoothstep(0.0, edge, minf(t, duration - t))
		data.encode_s16(index * 2, roundi(clampf(sample, -1.0, 1.0) * 30000.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = data
	if looping:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_end = count
	return stream


static func stereo_bed(seed_value: int, frequency: float, texture: float, color: float) -> AudioStreamWAV:
	var left := render(seed_value, 9.0, frequency, 0.0, texture, color, true)
	var right := render(seed_value + 991, 9.0, frequency, 0.0, texture, color, true)
	var a := left.data
	var b := right.data
	var interleaved := PackedByteArray()
	interleaved.resize(a.size() * 2)
	for i in left.loop_end:
		var mid_left := a.decode_s16(i * 2)
		var mid_right := b.decode_s16(i * 2)
		interleaved.encode_s16(i * 4, roundi(mid_left * 0.72 + mid_right * 0.28))
		interleaved.encode_s16(i * 4 + 2, roundi(mid_right * 0.72 + mid_left * 0.28))
	left.stereo = true
	left.data = interleaved
	return left


# Each take in the source strips occupies 300 ms. Read only during a bank
# rebuild (or when the corresponding bank is missing from an export).
const TAKE := 7200
const FOLEY := "res://resources/audio/foley/"

static func _read(data: PackedByteArray, frame: float) -> float:
	var offset := int(frame)
	if offset < 0 or (offset + 1) * 2 > data.size():
		return 0.0
	return lerpf(data.decode_s16(2 * offset), data.decode_s16((2 * offset + 2) % data.size()), frame - offset) / 32768.0


static func _master(samples: PackedFloat32Array, target: float, loop := false) -> AudioStreamWAV:
	var energy := 0.0
	var mean := 0.0
	for value in samples:
		mean += value
	mean /= samples.size()
	for i in samples.size():
		var fade := 1.0 if loop else smoothstep(0, 24, i) * smoothstep(0, 480, samples.size() - i)
		samples[i] = (samples[i] - mean) * fade
		energy += samples[i] * samples[i]
	var gain := target / maxf(0.00001, sqrt(energy / samples.size()))
	var pcm := PackedByteArray()
	pcm.resize(samples.size() * 2)
	for i in samples.size():
		pcm.encode_s16(2 * i, roundi(30400.0 * tanh(samples[i] * gain)))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = pcm
	if loop:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_end = samples.size()
	return stream


static func footstep(surface: StringName, spec: Vector4, take: int) -> AudioStreamWAV:
	var heels := (load(FOLEY + "heel.wav") as AudioStreamWAV).data
	var grit := (load(FOLEY + "grit.wav") as AudioStreamWAV).data
	var snow := (load(FOLEY + "snow.wav") as AudioStreamWAV).data
	var soft := surface in [&"grass", &"mud", &"sand", &"snow", &"dirt"]
	var board := surface in [&"stairs", &"wood", &"parquet"]
	var wet := surface in [&"wet_cobble", &"mud", &"puddle"]
	var loose := surface in [&"gravel", &"sand", &"dirt", &"grass"]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(surface) + take
	var speed := rng.randf_range(0.91, 1.06)
	var roll := rng.randf_range(0.045, 0.093)
	var resonance := spec.x * rng.randf_range(0.92, 1.06)
	var samples := PackedFloat32Array()
	samples.resize(TAKE)
	var sole := 0.0
	var spray := 0.0
	for i in TAKE:
		var t := float(i) / RATE
		var frame := minf(TAKE - 2, i * speed)
		var heel := _read(heels, take * TAKE + frame)
		var toe := maxf(0, t - roll)
		if toe > 0:
			heel += 0.39 * _read(heels, ((take + 3) % 8) * TAKE + toe * RATE * 0.91)
		sole = lerpf(sole, heel, spec.w * (0.55 if soft else 1.24))
		var impact := 0.19 * sin(TAU * (77 * t - 0.41 * exp(-t * 180))) * exp(-47 * t)
		var ring := sin(TAU * resonance * t) + 0.33 * sin(TAU * resonance * 2.64 * t)
		var weight := 0.13 if board else (0.072 if surface == &"metal" else 0.035)
		var mix := sole * (0.23 if soft else 0.83) + impact + weight * ring * exp(-spec.y * t)
		if loose or wet or surface in [&"ice", &"snow"]:
			var crunch := _read(snow, ((take + 1) % 8) * TAKE + frame)
			mix += crunch * (0.81 if surface == &"snow" else 0.28)
		if loose:
			mix += _read(grit, frame * (0.8 if surface == &"grass" else 1.0)) * (0.83 if surface == &"gravel" else 0.28)
		if wet:
			spray = lerpf(spray, rng.randf_range(-1, 1), 0.53)
			var splash := sin(TAU * (590.0 + 5800.0 * t) * t)
			mix += (spray + 0.18 * splash) * (0.16 if surface == &"puddle" else 0.057) * exp(-t * 24)
		samples[i] = mix
	return _master(samples, 0.067 if soft else 0.084)


# The mechanical recordings are divided into 4096-frame cycles. The seam
# crossfades to a cycle from the start, without a dip to silence each lap.
static func combustion(race: bool, pulse_count: int, transition: StringName = &"") -> AudioStreamWAV:
	var looping := transition == &""
	var duration := 2.0 if looping else (0.95 if transition == &"crank" else 0.62)
	var samples := PackedFloat32Array()
	samples.resize(roundi(RATE * duration))
	var fast := pulse_count >= 15
	var texture := (load(FOLEY + ("fast.wav" if fast else "slow.wav")) as AudioStreamWAV).data
	var cycles := texture.size() / 8192.0
	var phase := 0.0
	var low := _read(texture, 0.0)
	for i in samples.size():
		var t := float(i) / samples.size()
		var rate := float(pulse_count)
		var gain := 1.0
		if transition == &"crank":
			rate *= lerpf(0.36, 1.05, smoothstep(0.21, 0.81, t))
			gain = 0.3 + 0.7 * smoothstep(0.3, 0.79, t)
		elif not looping:
			rate *= lerpf(1.0, 0.19, t)
			gain = pow(1.0 - t, 1.8 if transition == &"stall" else 0.85)
		phase += rate / RATE
		var p := phase + 0.021 * sin(TAU * 3 * t) + 0.012 * sin(TAU * 7 * t)
		var u := fposmod(p, 1.0)
		var age := u / pulse_count
		var hit := smoothstep(0.0, 0.055, u) * (1.0 - smoothstep(0.73, 1.0, u))
		var note := (104.0 if race else 77.0) + pulse_count * 0.86
		var exhaust := sin(TAU * (note * age - 0.22 * exp(-120 * age)))
		exhaust += 0.47 * sin(TAU * note * 1.89 * age)
		exhaust *= hit * exp(-age * (35.0 if race else 26.0))
		var noise := _read(texture, fposmod(p, cycles) * 4096)
		if looping and t > 0.83:
			var start := _read(texture, fposmod(p - pulse_count * duration, cycles) * 4096)
			noise = lerpf(noise, start, smoothstep(0.83, 1.0, t))
		low = lerpf(low, noise, 0.48 if race else 0.31)
		var body := 0.09 * sin(TAU * p * 4) + 0.042 * sin(TAU * p * 7)
		samples[i] = (low * 1.25 + exhaust * 0.42 + body) * gain
	return _master(samples, 0.151 if race else 0.137, looping)


# The tyre bed is filtered rolling contact. Gears retain a narrow, quieter
# harmonic component. Overlap the end with preroll instead of fading to zero.
static func mechanical(key: StringName, spec: Array) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key)
	var track := PackedFloat32Array()
	var length := RATE * 2
	var overlap := 2400
	track.resize(length + overlap)
	var deep := 0.0
	var low := 0.0
	var high := 0.0
	var wobble := 0.0
	var road := String(key).begins_with("wheel") or key == &"slide"
	var electric := key == &"romanov_motor"
	var frequency := float(spec[0])
	var pulse := float(spec[3])
	for i in track.size():
		var t := float(i) / RATE
		var raw := rng.randf_range(-1, 1)
		high = lerpf(high, raw, float(spec[2]) * 0.74)
		low = lerpf(low, high, 0.074)
		deep = lerpf(deep, low, 0.014)
		wobble = lerpf(wobble, raw, 0.002)
		var phase := TAU * frequency * t + 0.16 * sin(TAU * 3 * t)
		var tread := fposmod(t * pulse + 0.066 * sin(TAU * 4.5 * t), 1.0)
		var bump := smoothstep(0.0, 0.038, tread) * exp(-7 * tread)
		var bed := low - deep
		if road:
			var tread_gain := 0.6 + 0.26 * sin(TAU * 2.5 * t) + 0.2 * sin(TAU * 6 * t)
			bed = bed * (0.86 + wobble * 5) + 0.19 * (high - low)
			bed += bump * tread_gain * (0.11 * sin(phase) + 0.4 * high)
		elif electric:
			bed = sin(phase) * 0.084 + sin(phase * 3) * 0.035 + sin(phase * 6) * 0.012 + bed * 0.27
		else:
			bed = (bed * 0.55 + high * 0.17 + 0.07 * sin(phase)) * (0.22 + bump)
		track[i] = bed
	for i in overlap:
		var blend := smoothstep(0, overlap, i)
		track[i] = lerpf(track[i + length], track[i], blend)
	track.resize(length)
	return _master(track, 0.076 if road else 0.103, true)


## Original four-bar street phrase, synthesized from a bowed-string harmonic series.
static func bowed_tune() -> AudioStreamWAV:
	const NOTES := [67, 69, 71, 74, 72, 71, 69, 67, 66, 69, 67, 67]
	const BEAT := 0.26
	var samples := roundi(RATE * BEAT)
	var bytes := PackedByteArray()
	bytes.resize(NOTES.size() * samples * 2)
	var phase := 0.0
	for index in NOTES.size() * samples:
		var note := index / samples
		var time := float(index) / RATE
		var beat_time := float(index % samples) / RATE
		var frequency := 440.0 * pow(2.0, (NOTES[note] - 69) / 12.0)
		phase = fposmod(phase + TAU * frequency * (1.0 + 0.003 * sin(TAU * 5.2 * time)) / RATE, TAU)
		var bow := smoothstep(0.0, 0.025, beat_time) * smoothstep(0.0, 0.075, BEAT - beat_time)
		var tone := sin(phase) + 0.29 * sin(phase * 2.0) + 0.24 * sin(phase * 3.0) + 0.12 * sin(phase * 5.0)
		bytes.encode_s16(index * 2, roundi(tone * bow * 7700.0))
	var wave := AudioStreamWAV.new()
	wave.format = AudioStreamWAV.FORMAT_16_BITS
	wave.mix_rate = RATE
	wave.data = bytes
	return wave
