extends RefCounted

const Event = preload("res://scripts/audio/audio_event.gd")
const Samples = preload("res://scripts/audio/audio_samples.gd")
const Surface = preload("res://scripts/vehicles/vehicle_surface.gd")
const MATERIALS := {
	&"cobble": Vector4(182, 38, 0.54, 0.45), &"wet_cobble": Vector4(152, 28, 0.78, 0.52),
	&"stone": Vector4(244, 44, 0.43, 0.63), &"dirt": Vector4(85, 24, 0.84, 0.25),
	&"mud": Vector4(72, 18, 0.91, 0.39), &"grass": Vector4(116, 22, 0.92, 0.15),
	&"sand": Vector4(108, 19, 0.93, 0.43), &"gravel": Vector4(290, 28, 0.83, 0.75),
	&"wood": Vector4(132, 26, 0.33, 0.35), &"parquet": Vector4(207, 32, 0.38, 0.46),
	&"stairs": Vector4(155, 22, 0.45, 0.33), &"metal": Vector4(418, 15, 0.25, 0.7),
	&"puddle": Vector4(350, 16, 0.91, 0.69), &"snow": Vector4(100, 26, 0.90, 0.32),
	&"ice": Vector4(451, 36, 0.71, 0.66),
}
# Frequency, decay, noise mix, filter coefficient, duration.
const FOLEY := {
	&"cloth": [125, 19, 0.98, 0.15, 0.20], &"scuff": [185, 15, 0.94, 0.37, 0.30],
	&"harness": [655, 14, 0.45, 0.56, 0.26], &"creak": [119, 8, 0.57, 0.21, 0.36],
	&"pedal": [368, 35, 0.55, 0.65, 0.16], &"bell": [861, 2.2, 0.09, 0.6, 2.1],
	&"paper": [420, 20, 0.93, 0.58, 0.20], &"stamp": [119, 29, 0.42, 0.30, 0.23],
	&"swing": [160, 14, 0.98, 0.19, 0.22], &"body": [77, 29, 0.40, 0.34, 0.22],
	&"action": [521, 31, 0.44, 0.65, 0.16], &"soil_hit": [128, 27, 0.91, 0.39, 0.21], &"puddle_hit": [339, 17, 0.94, 0.65, 0.28],
	&"report_tail": [62, 6, 0.94, 0.27, 0.82],
	&"room_tail": [89, 11, 0.78, 0.38, 0.53],
	&"breath": [110, 6, 1.0, 0.07, 0.66], &"gear_engage": [338, 19, 0.71, 0.41, 0.24],
	&"paw": [135, 47, 0.86, 0.34, 0.13],
	&"bicycle_bell": [1290, 7, 0.07, 0.61, 0.63],
	&"drip": [780, 26, 0.35, 0.62, 0.19],
	&"city_whistle": [1750, 3.2, 0.07, 0.56, 0.57],
	&"street_broom": [151, 6.0, 0.96, 0.37, 0.48],
}
# Frequency, noise mix, filter coefficient, mechanical pulse rate.
const LICENSED_BEDS := [&"neva_wave"]
const BEDS := [&"city", &"wind", &"water", &"rain", &"rain_heavy"]
const LOOPS := {
	&"foundry": [83, 0.76, 0.094, 6],
	&"wind": [50, 1.0, 0.013, 0], &"water": [83, 0.97, 0.064, 0],
	&"rain": [121, 1.0, 0.39, 0],
	&"rain_heavy": [92, 1.0, 0.18, 0], &"wheel": [97, 0.88, 0.17, 7],
	&"rain_metal": [309, 0.83, 0.49, 12],
	&"wheel_soft": [61, 0.96, 0.08, 3], &"wheel_wet": [142, 0.95, 0.32, 5],
	&"wheel_wood": [105, 0.73, 0.15, 9], &"slide": [99, 0.96, 0.25, 0],
	&"valves": [280, 0.57, 0.48, 16], &"transmission": [198, 0.60, 0.41, 12],
	&"overrun": [118, 0.51, 0.27, 8],
	&"romanov_motor": [83, 0.28, 0.13, 0], &"romanov_drive": [134, 0.65, 0.29, 11],
}
const ENGINE_PULSES := {
	&"victoria_idle": 7, &"victoria_low": 11, &"victoria_mid": 16, &"victoria_high": 23,
	&"racer_idle": 11, &"racer_low": 17, &"racer_mid": 24, &"racer_high": 33,
	&"victoria_crank": 8, &"victoria_stop": 8, &"victoria_stall": 8,
	&"racer_crank": 12, &"racer_stop": 12, &"racer_stall": 12,
}

# The shorter, brighter forearm slaps sit below direct hits in the mix.
const BOXING := {
	&"boxing/face": -10.0, &"boxing/chest": -8.0,
	&"boxing/abdomen": -7.5, &"boxing/block": -15.0,
}

# Count, hearing distance, source gain in dB.
const FAUNA := {
	&"dog": [2, 42.0, -13.0], &"cat": [2, 22.0, -12.0],
	&"horse": [2, 42.0, -15.0], &"gull": [2, 78.0, -19.0],
	&"crow": [1, 62.0, -20.0], &"sparrow": [2, 49.0, -18.0],
	&"pigeon": [1, 29.0, -20.0], &"purr": [1, 6.5, -24.0],
}


# Only the samples are baked, never routing, priority, cooldown or mix data.
# Each small resource is pulled in on its own event's first use; _events owns
# the resulting streams for precisely as long as before. No runtime DSP job,
# wait on a worker, or eager loading of the entire collection.
const BAKED := "res://resources/audio/procedural/"
var _events: Dictionary[StringName, Event] = {}
var _use_bakes: bool


func _init(use_bakes := true) -> void:
	_use_bakes = use_bakes


static func bank_paths(key: StringName) -> PackedStringArray:
	# Bound each compressed page, including the four long bell takes.
	if key == &"bell":
		return PackedStringArray([BAKED + "bell_1.res", BAKED + "bell_2.res"])
	return PackedStringArray([BAKED + String(key).replace("/", "_") + ".res"])


func _restore(event: Event, key: StringName, expected: int) -> bool:
	if not _use_bakes:
		return false
	for path in bank_paths(key):
		if not ResourceLoader.exists(path):
			break
		var bank := ResourceLoader.load(path) as Event
		if not bank:
			break
		event.variants.append_array(bank.variants)
	if event.variants.size() == expected and not event.variants.has(null):
		return true
	# Missing or incomplete assets must not silence a cue, even in an export.
	event.variants.clear()
	return false


static func material_at(collider: Node, wetness: float) -> StringName:
	if not is_instance_valid(collider):
		return &"cobble"
	wetness = maxf(wetness, float(collider.get_meta(&"surface_wetness", 0.0)))
	var label := String(collider.name).to_lower()
	for key in [&"parquet", &"stairs", &"metal", &"puddle", &"gravel"]:
		if String(key) in label:
			return key
	var kind := Surface.identify(collider)
	if kind in [Surface.Kind.COBBLE, Surface.Kind.STONE] and wetness > 0.32:
		return &"wet_cobble"
	if kind == Surface.Kind.DIRT and wetness > 0.65:
		return &"mud"
	return [&"cobble", &"dirt", &"mud", &"grass", &"sand", &"wood", &"snow", &"ice", &"stone"][kind]


func register_event(key: StringName, event: Event) -> void:
	if event != null and not event.variants.is_empty():
		_events[key] = event


func get_event(key: StringName) -> Event:
	if _events.has(key):
		return _events[key]
	var event := Event.new()
	if key in LICENSED_BEDS:
		var track := load("res://resources/audio/ambience/%s.ogg" % key) as AudioStreamOggVorbis
		track.loop = true
		event.category = &"Ambience"
		event.looping = true
		event.variants.append(track)
	elif key == &"ship_steam":
		event.category = &"World"
		event.variants.append(load("res://resources/audio/world/ship_steam.ogg"))
		event.volume_db = -9.0
		event.max_distance = 185.0
		event.unit_size = 8.0
		event.cooldown = 30.0
	elif key in ENGINE_PULSES:
		var race := String(key).begins_with("racer")
		var suffix := String(key).get_slice("_", 1)
		var transition := StringName(suffix) if suffix in ["crank", "stop", "stall"] else &""
		event.category = &"Vehicles"
		event.looping = transition == &""
		event.max_distance = 55.0
		event.unit_size = 7.0 if race else 4.5
		event.volume_db = -7.0 if race else -10.0
		event.priority = 8 if event.looping else 15
		event.max_voices = 6 if event.looping else 2
		event.gain_variation_db = 0.0
		event.pitch_variation = 0.0
		if not _restore(event, key, 1):
			event.variants.append(Samples.combustion(race, ENGINE_PULSES[key], transition))
	elif key in BEDS or key in LOOPS:
		event.looping = true
		event.priority = 6
		event.max_distance = 55.0
		event.category = &"Vehicles"
		if key in BEDS:
			event.category = &"Weather" if key in [&"rain", &"rain_heavy"] else &"Ambience"
			var track := load("res://resources/audio/ambience/%s.ogg" % key) as AudioStreamOggVorbis
			track.loop = true
			event.variants.append(track)
		else:
			if not _restore(event, key, 1):
				var spec: Array = LOOPS[key]
				if key == &"rain_metal":
					event.variants.append(Samples.render(hash(key), 2.0, spec[0], 0.0, spec[1], spec[2], true, spec[3]))
				else:
					event.variants.append(Samples.mechanical(key, spec))
			if key == &"rain_metal":
				event.category = &"Weather"
				event.max_distance = 24.0
				event.unit_size = 3.8
	elif String(key).begins_with("step/") or String(key).begins_with("hoof/"):
		var hoof := String(key).begins_with("hoof/")
		var surface := StringName(String(key).get_slice("/", 1))
		var spec: Vector4 = MATERIALS.get(surface, MATERIALS[&"cobble"])
		var known_surface := MATERIALS.has(surface) and String(key).count("/") == 1
		event.category = &"Animals" if hoof else &"Footsteps"
		event.max_distance = 33.0 if hoof else 23.0
		event.volume_db = -12.0 if hoof else -11.0
		if not hoof:
			event.pitch_variation = 0.033
			event.gain_variation_db = 1.0
		event.max_voices = 8
		if not known_surface or not _restore(event, key, 8):
			for i in 8:
				if not hoof and known_surface:
					event.variants.append(Samples.footstep(surface, spec, i))
					continue
				event.variants.append(Samples.render(hash(key) + i, 0.18 + i * 0.006,
						spec.x * (0.89 + 0.033 * i) * (0.69 if hoof else 1.0),
						spec.y * (0.87 + i * 0.04), spec.z * (0.77 if hoof else 1.0), spec.w))
	elif key in BOXING:
		event.category = &"Combat"
		event.volume_db = BOXING[key]
		event.gain_variation_db = 0.6
		event.pitch_variation = 0.025
		event.max_distance = 23.0
		event.unit_size = 2.6
		event.priority = 16
		event.cooldown = 0.045
		for take in range(1, 5):
			event.variants.append(load("res://resources/audio/%s_%d.wav" % [key, take]))
	elif key in FAUNA:
		var spec: Array = FAUNA[key]
		event.category = &"Animals"
		event.max_distance = spec[1]
		event.volume_db = spec[2]
		event.priority = 7
		event.max_voices = 2
		event.cooldown = 10.0
		for i in spec[0]:
			var filename := "%s_%d" % [key, i + 1] if key not in [&"purr", &"pigeon"] else String(key)
			event.variants.append(load("res://resources/audio/animals/%s.ogg" % filename))
	elif key == &"street_fiddle":
		event.category = &"World"
		event.max_distance = 23.0
		event.max_voices = 1
		event.cooldown = 6.0
		if not _restore(event, key, 1):
			event.variants.append(Samples.bowed_tune())
	elif key in FOLEY:
		var spec: Array = FOLEY[key]
		event.cooldown = 0.045
		if key in [&"city_whistle", &"street_broom"]:
			event.cooldown = 2.0
			event.max_distance = 42.0 if key == &"city_whistle" else 19.0
			event.max_voices = 2
		if key == &"bicycle_bell":
			event.cooldown = 0.4
		if key == &"bell":
			event.max_distance = 145.0
			event.unit_size = 12.0
		if not _restore(event, key, 4):
			for i in 4:
				event.variants.append(Samples.render(hash(key) + i, spec[4],
						spec[0] * (0.94 + i * 0.04), spec[1], spec[2], spec[3]))
	else:
		return null
	_events[key] = event
	return event
