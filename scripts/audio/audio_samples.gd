extends RefCounted
## Deterministic, original procedural Foley. Frequencies are resonances in Hz.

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
