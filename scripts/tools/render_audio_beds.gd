extends SceneTree
## godot --headless --path . --script res://scripts/tools/render_audio_beds.gd -- /tmp/gta-audio-beds
## Encode the resulting WAV files as Ogg Vorbis, keeping the native 24 kHz rate.
## The city loop is generated separately by render_city_bed.py.

const Library = preload("res://scripts/audio/audio_library.gd")
const Samples = preload("res://scripts/audio/audio_samples.gd")


func _initialize() -> void:
	var arguments := OS.get_cmdline_user_args()
	if arguments.size() != 1:
		quit(2)
		return
	var directory: String = arguments[0]
	if DirAccess.make_dir_recursive_absolute(directory) != OK:
		quit(2)
		return
	for key in Library.BEDS:
		if not Library.LOOPS.has(key):
			continue
		var spec: Array = Library.LOOPS[key]
		var track := Samples.stereo_bed(hash(key), spec[0], spec[1], spec[2])
		var result := track.save_to_wav(directory.path_join(String(key) + ".wav"))
		if result != OK:
			quit(result)
			return
	quit()
