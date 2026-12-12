extends SceneTree

## Reproduce the banks from the game's original synthesis, without resampling.
## godot --headless --path . -s res://scripts/tools/bake_procedural_audio.gd -- --write
## Omit --write to check all PCM bytes and loop points against the live recipe.
const Library = preload("res://scripts/audio/audio_library.gd")
const Event = Library.Event


func _same(a: AudioStreamWAV, b: AudioStreamWAV) -> bool:
	return a and b and a.format == b.format and a.stereo == b.stereo and a.mix_rate == b.mix_rate \
			and a.loop_mode == b.loop_mode and a.loop_begin == b.loop_begin \
			and a.loop_end == b.loop_end and a.data == b.data


func _matches(compressed: Event, expected: Event) -> bool:
	if not compressed or compressed.variants.size() != expected.variants.size():
		return false
	for i in expected.variants.size():
		if not _same(compressed.variants[i], expected.variants[i]):
			return false
	return true


func _write(key: StringName, event: Event) -> Error:
	var paths := Library.bank_paths(key)
	@warning_ignore("integer_division")
	var size := event.variants.size() / paths.size()
	for i in paths.size():
		var page := Event.new()
		# The original gravel recording stays an external reference.
		page.variants.assign(event.variants.slice(i * size, (i + 1) * size))
		if ResourceLoader.exists(paths[i]) and _matches(load(paths[i]), page):
			continue
		var error := ResourceSaver.save(page, paths[i], ResourceSaver.FLAG_COMPRESS)
		if error != OK:
			return error
	return OK


func _initialize() -> void:
	var write := "--write" in OS.get_cmdline_user_args()
	if write and DirAccess.make_dir_recursive_absolute(Library.BAKED) != OK:
		quit(2)
		return
	var library := Library.new(false)
	var keys := Library.ENGINE_PULSES.keys() + Library.FOLEY.keys() + [&"street_fiddle"]
	for key in Library.LOOPS:
		if key not in Library.BEDS:
			keys.append(key)
	for kind in ["step/", "hoof/"]:
		for material in Library.MATERIALS:
			keys.append(StringName(kind + material))
	var actual := Library.new()
	var variants := 0
	var failures := 0
	for key in keys:
		var expected := library.get_event(key)
		if write and _write(key, expected) != OK:
			push_error("Cannot save " + String(key))
			quit(2)
			return
		var loaded := Event.new()
		if not actual._restore(loaded, key, expected.variants.size()) or not _matches(loaded, expected) \
				or not _matches(actual.get_event(key), expected):
			push_error("PCM / loop mismatch in " + String(key))
			failures += 1
		variants += expected.variants.size()
	# A new/unknown surface must still synthesize, and registration wins.
	var custom := &"step/other"
	if not _matches(actual.get_event(custom), library.get_event(custom)):
		failures += 1
	actual.register_event(&"wheel", library.get_event(&"scuff"))
	if actual.get_event(&"wheel") != library.get_event(&"scuff"):
		failures += 1
	print("PROCEDURAL AUDIO: %d keys / %d variants / %d failures" % [keys.size(), variants, failures])
	quit(int(failures > 0))
