extends SceneTree
## godot --headless --path . --script res://scripts/tools/test_immersive_audio.gd

const GameAudio = preload("res://scripts/audio/audio_manager.gd")
const Library = preload("res://scripts/audio/audio_library.gd")
const DistrictAudio = preload("res://scripts/audio/district_audio.gd")
const Preferences = preload("res://scripts/ui/game_preferences.gd")
const TownVoices = preload("res://scripts/audio/town_voices.gd")
const FootPlacement = preload("res://scripts/player/human_foot_placement.gd")
const LAB = preload("res://scenes/tools/audio_test_lab.tscn")

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error("Audio: " + message)


func _frames(count: int) -> void:
	for i in count:
		await physics_frame
		await process_frame


func _check_feet(visual: Node3D) -> void:
	var placement := FootPlacement.new()
	var lanes: Array[Vector3] = [Vector3(-0.2, 0, 0), Vector3(0.2, 0, 0)]
	placement.sample(visual, 1.0 / 60.0, Vector3.UP, lanes, Vector2.ZERO, Vector2.ONE, true)
	_check(placement.contacts[0].is_empty() and placement.contacts[1].is_empty(), "swing feet remain silent")
	placement.sample(visual, 1.0 / 60.0, Vector3.UP, lanes, Vector2.ZERO, Vector2(0, 1), true)
	_check(not placement.contacts[0].is_empty() and placement.contacts[1].is_empty(), "left foot plants separately")
	placement.sample(visual, 1.0 / 60.0, Vector3.UP, lanes, Vector2.ZERO, Vector2.ZERO, true)
	_check(placement.contacts[0].is_empty() and not placement.contacts[1].is_empty(), "right contact fires once")
	placement.sample(visual, 1.0 / 60.0, Vector3.UP, lanes, Vector2.ZERO, Vector2.ZERO, false)
	_check(placement.contacts[0].is_empty() and placement.contacts[1].is_empty(), "stationary placement does not emit")


func _check_boxing(audio: GameAudio) -> void:
	var takes := {}
	for key in [&"boxing/face", &"boxing/chest", &"boxing/abdomen", &"boxing/block"]:
		var event := audio.library.get_event(key)
		_check(event != null and event.category == &"Combat" and event.variants.size() == 4,
				"four combat takes for " + key)
		if event == null:
			continue
		for stream: AudioStreamWAV in event.variants:
			_check(stream != null and not stream.stereo and stream.mix_rate == 44100
					and stream.format == AudioStreamWAV.FORMAT_16_BITS
					and stream.loop_mode == AudioStreamWAV.LOOP_DISABLED, "mono impact " + key)
			if not stream:
				continue
			var pcm := stream.data
			var peak := 0
			var onset := -1
			for i in range(0, pcm.size(), 2):
				peak = maxi(peak, absi(pcm.decode_s16(i)))
				if onset < 0 and peak > 2000:
					onset = i / 2
			_check(onset >= 0 and onset < 441 and peak < 32000, "prompt, unclipped impact " + key)
			takes[hash(pcm)] = true
	_check(takes.size() == 16, "distinct impact takes")


func _check_foley(audio: GameAudio) -> void:
	for key in Library.ENGINE_PULSES:
		var engine := audio.library.get_event(key)
		var stream := engine.variants[0] as AudioStreamWAV
		_check(stream != null and stream.mix_rate == 24000, "engine sample rate " + String(key))
		if stream == null or not engine.looping:
			continue
		var pcm := stream.data
		_check(stream.loop_begin == 0 and stream.loop_end * 2 == pcm.size(), "full loop " + String(key))
		_check(absf(pcm.decode_s16(0) - pcm.decode_s16(pcm.size() - 2)) < 3000, "engine seam " + String(key))
	for surface in Library.MATERIALS:
		var takes := {}
		for stream: AudioStreamWAV in audio.library.get_event(StringName("step/" + surface)).variants:
			var pcm := stream.data
			var energy := 0.0
			for i in range(0, pcm.size(), 2):
				energy += pow(pcm.decode_s16(i) / 32768.0, 2)
			var rms := sqrt(2 * energy / pcm.size())
			_check(rms > 0.04 and rms < 0.105, "step level " + String(surface))
			takes[hash(pcm)] = true
		_check(takes.size() == 8, "eight different takes " + String(surface))


func _run() -> void:
	var audio := GameAudio.instance
	_check_foley(audio)
	_check_boxing(audio)
	var lab := LAB.instantiate()
	root.add_child(lab)
	current_scene = lab
	await _frames(3)
	var feet := Node3D.new()
	lab.add_child(feet)
	_check_feet(feet)
	for bus in [&"Master", &"Ambience", &"Animals", &"World", &"Reverb"] + Array(Preferences.MIX_BUSES):
		_check(AudioServer.get_bus_index(bus) >= 0, "missing bus " + String(bus))
	for key in Library.MATERIALS:
		var step := audio.library.get_event(StringName("step/" + key))
		_check(step.variants.size() == 8 and step.variants[0].get_length() > 0.1, "step variants for " + String(key))
	for stream in audio.music.TRACKS.values():
		_check(stream is AudioStreamOggVorbis and stream.get_length() > 5.0, "invalid music cue")

	for key in Library.FAUNA:
		var variant := audio.library.get_event(key)
		_check(variant.variants.size() == Library.FAUNA[key][0] and variant.variants[0].get_length() > 0.4,
				"valid recorded fauna " + String(key))
	for key in Library.BEDS + Library.LICENSED_BEDS:
		var bed := audio.library.get_event(key).variants[0] as AudioStreamOggVorbis
		_check(bed.loop and bed.get_length() > 8.0, "valid ambience loop " + String(key))

	for voice: GameAudio.VoiceProfile in [TownVoices.CLERK, TownVoices.VENDOR, TownVoices.TOWNSWOMAN, TownVoices.TRAFFIC]:
		_check(not voice.lines.is_empty() and not voice.performer.is_empty(), "voice profile casting")
		for clip in voice.lines.values():
			_check(clip != null and clip.get_length() > 0.5, "recorded line for " + voice.role)

	for key in Library.LOOPS:
		if key in Library.BEDS:
			continue
		var engine_loop := audio.library.get_event(key)
		var clip := engine_loop.variants[0] as AudioStreamWAV
		_check(engine_loop.looping and clip != null and clip.loop_end > 0.0, "valid mechanical loop " + String(key))

	var floor_body := StaticBody3D.new()
	floor_body.name = "Cobble"
	_check(Library.material_at(floor_body, 0.7) == &"wet_cobble", "wet cobble selection")
	floor_body.name = "Parquet"
	_check(Library.material_at(floor_body, 0.0) == &"parquet", "parquet selection")
	floor_body.free()

	var ambience: Node = lab.ambience
	var nevsky: Vector3 = ambience.blend_at(Vector3(0, 0, -89))
	_check(ambience.district == &"Nevsky", "Nevsky region")
	var neva: Vector3 = ambience.blend_at(Vector3(-85, 0, -161))
	_check(ambience.district == &"Neva" and neva.z > nevsky.z, "Neva water mix")
	_check((neva - ambience.blend_at(Vector3(-84.95, 0, -161))).length() < 0.01, "continuous blend")
	var avenue := Vector3(9, 0, -55)
	var canal := Vector3(45, 0, -55)
	var avenue_mix: Vector3 = ambience.blend_at(avenue)
	var dry := DistrictAudio.layer_levels(avenue, avenue_mix, 16.0, 0.0)
	var night := DistrictAudio.layer_levels(avenue, avenue_mix, 1.0, 0.0)
	var wet := DistrictAudio.layer_levels(avenue, avenue_mix, 16.0, 1.0)
	var quayside := DistrictAudio.layer_levels(canal, ambience.blend_at(canal), 16.0, 0.0)
	_check(dry[1] < dry[0] * 0.2 and is_zero_approx(dry[2]), "wind and water stay behind street activity")
	_check(quayside[2] > 0.01 and wet[4] > 0.2 and night[0] < dry[0] * 0.2, "water, heavy rain and night remain distinct")
	_check(audio.library.get_event(&"city").variants[0].get_length() > 30.0, "long street recording is loaded")
	ambience.reset_clock(420)

	var path := OS.get_temp_dir().path_join("petersburg-audio-test-%d.cfg" % OS.get_process_id())
	var old := ConfigFile.new()
	old.set_value("audio", "master", 0.48)
	_check(old.save(path) == OK, "legacy file creation")
	var prefs := Preferences.new()
	prefs.load_values(path)
	_check(is_equal_approx(prefs.volume, 0.48) and is_equal_approx(prefs.audio_levels[&"Voices"], 1.0), "legacy preferences")
	prefs.audio_levels[&"Voices"] = 0.32
	prefs.dynamic_range = 2
	prefs.spatial_quality = 0
	_check(prefs.save_values(path) == OK, "save preferences")
	var restored := Preferences.new()
	restored.load_values(path)
	restored.apply_audio()
	_check(restored.dynamic_range == 2 and restored.spatial_quality == 0 and
			is_equal_approx(db_to_linear(AudioServer.get_bus_volume_db(AudioServer.get_bus_index(&"Voices"))), 0.32), "round trip and live mix")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	Preferences.new().apply_audio()

	var emitter := Node3D.new()
	lab.add_child(emitter)
	audio.set_loop(&"wheel", emitter, 0.25)
	await _frames(3)
	_check(audio.active_counts().x == 1, "loop starts")
	paused = true
	await _frames(20)
	_check(audio.active_counts().x == 1, "loop held on pause")
	paused = false
	audio.set_loop(&"wheel", emitter, 0.0)
	await _frames(44)
	_check(audio.active_counts().x == 0, "loop fades and releases")
	audio.set_loop(&"wheel", emitter, 0.25)
	emitter.queue_free()
	await _frames(3)
	_check(audio.active_counts().x == 0, "orphan loop releases")

	var origin := lab.emitter as Node3D
	audio.speak(TownVoices.CLERK, &"greeting", origin)
	audio.speak(TownVoices.VENDOR, &"greeting", lab)
	_check(audio.active_counts().y == 1, "nearby greetings do not stack")
	audio.speak(TownVoices.TRAFFIC, &"danger", lab, true)
	audio.speak(TownVoices.TRAFFIC, &"danger", origin, true)
	_check(audio.active_counts().y == 2, "a warning can cut through without doubling")
	audio.set_quality(0)
	for key in Library.MATERIALS:
		for i in 8:
			audio.play_event(StringName("step/" + key), lab, lab.emitter.global_position)
	var total := audio.active_counts()
	_check(total.x + total.y == audio.BUDGETS[0], "budget saturates without exceeding cap")
	var alternative_camera := Camera3D.new()
	lab.add_child(alternative_camera)
	alternative_camera.position = Vector3(3, 3, 12)
	alternative_camera.make_current()
	await _frames(2)
	_check(root.get_camera_3d() == alternative_camera, "listener camera switches")

	current_scene = null
	lab.queue_free()
	await _frames(3)
	_check(audio.active_counts() == Vector2i.ZERO, "scene change clears voices")
	await create_timer(0.45, true).timeout
	print("IMMERSIVE AUDIO: ", "PASS" if failures == 0 else "FAIL (%d)" % failures)
	quit(failures)
