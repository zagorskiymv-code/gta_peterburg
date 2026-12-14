class_name ImmersiveAudio
extends Node

static var instance: ImmersiveAudio

const Zone = preload("res://scripts/audio/acoustic_zone.gd")
const Event = preload("res://scripts/audio/audio_event.gd")
const VoiceProfile = preload("res://scripts/audio/voice_profile.gd")
const Library = preload("res://scripts/audio/audio_library.gd")
const BUDGETS := [20, 32, 48]
const RAYS_PER_TICK := [0, 3, 6]

class Voice:
	var player: AudioStreamPlayer3D
	var event: Event
	var identity: String
	var owner: Node3D
	var gain_db: float
	var target_db: float
	var occlusion := 0.0
	var blocked := 0.0
	var releasing := false
	var priority := 0.0
	var refreshed := 0.0

var music := preload("res://scripts/audio/music_director.gd").new()
var library := Library.new()
var quality := 1
var rng := RandomNumberGenerator.new()
var _voices: Array[Voice] = []
var _loops: Dictionary[String, Voice] = {}
var _last_variant: Dictionary[int, int] = {}
var _cooldowns: Dictionary[String, float] = {}
var _time := 0.0
var _last_scene_id := 0
var _ray_cursor := 0
var _ray_tick := 0.0
var _occlusion_ray := PhysicsRayQueryParameters3D.new()
var _ui: AudioStreamPlayer
var _room_target := 0.32


func _ready() -> void:
	instance = self
	add_child(music)
	if OS.is_debug_build():
		add_child(preload("res://scripts/audio/audio_debug.gd").new())
	for i in BUDGETS[-1]:
		var voice := Voice.new()
		voice.player = AudioStreamPlayer3D.new()
		voice.player.name = "Voice%d" % i
		add_child(voice.player)
		_voices.append(voice)
	_ui = AudioStreamPlayer.new()
	_ui.process_mode = Node.PROCESS_MODE_ALWAYS
	_ui.bus = &"UI"
	add_child(_ui)


func _exit_tree() -> void:
	_ui.stop()
	_ui.stream = null
	for voice in _voices:
		_clear(voice)
	instance = null


func play_ui(key: StringName) -> void:
	var event := library.get_event(key)
	if event == null:
		return
	_ui.stream = _pick_variant(event)
	_ui.volume_db = event.volume_db - 5.0
	_ui.play()


func wetness() -> float:
	var atmosphere := get_tree().get_first_node_in_group(&"district_atmosphere")
	return atmosphere.surface_wetness() if atmosphere else 0.0


func audible(point: Vector3, distance: float) -> bool:
	var camera := get_viewport().get_camera_3d()
	return camera != null and camera.global_position.distance_squared_to(point) < distance * distance


func play_surface(kind: StringName, source: Node3D, point: Vector3, collider: Node, gain := 0.0, pitch := 1.0) -> void:
	if not audible(point, 33.0 if kind == &"hoof" else 23.0):
		return
	var surface := Library.material_at(collider, wetness())
	var hero := source.get_parent() != null and source.get_parent().is_in_group(&"district_explorer")
	if kind == &"step":
		gain += 6.0 if hero else -4.0
	play_event(StringName("%s/%s" % [kind, surface]), source, point, gain, &"", 14 if hero else -1, pitch)


func probe_ground(source: Node3D, point: Vector3) -> Dictionary:
	return source.get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(point + Vector3.UP * 0.24, point - Vector3.UP * 0.45, 1))


func play_event(key: StringName, source: Node3D, point: Vector3, gain := 0.0,
		bus: StringName = &"", priority := -1, pitch := 1.0) -> void:
	var event := library.get_event(key)
	if event != null:
		var voice := _start(event, "%s:%s" % [source.get_instance_id(), key], point, gain, bus, priority)
		if voice and not is_equal_approx(pitch, 1.0):
			voice.player.pitch_scale *= pitch


func speak(profile: VoiceProfile, key: StringName, source: Node3D, urgent := false) -> void:
	if profile == null or not profile.lines.get(key) or not audible(source.global_position, profile.distance):
		return
	# A crowd can share one line across many actors. Suppress echoes of that
	# recording, independently of each actor's own cooldown.
	var line := profile.lines[key] as AudioStream
	var line_id := "line:%s" % line.get_instance_id()
	if _cooldowns.get(line_id, 0.0) > _time:
		return
	var town_voice_count := 0
	for voice in _voices:
		if voice.event != null and voice.player.bus == &"Voices":
			town_voice_count += 1
			if not urgent or town_voice_count >= 2:
				return
	var event := Event.new()
	event.variants.append(line)
	event.category = &"Voices"
	event.volume_db = -8.0 if urgent else -10.0
	event.unit_size = 3.6
	event.gain_variation_db = 0.5
	event.pitch_variation = 0.008
	event.max_distance = profile.distance
	event.cooldown = profile.cooldown
	var identity := "%s:%s" % [source.get_instance_id(), "urgent" if urgent else "voice"]
	if _start(event, identity, source.global_position + Vector3.UP * 1.4, 0.0, &"", 17 if urgent else 11):
		_cooldowns[line_id] = _time + (3.0 if urgent else 8.0)


func play_stream(sound: AudioStream, point: Vector3, gain: float, priority := 18, bus: StringName = &"Combat") -> void:
	if sound == null:
		return
	var event := Event.new()
	event.variants.append(sound)
	event.category = bus
	event.volume_db = 0.0
	event.max_distance = 74.0
	event.unit_size = 5.0
	_start(event, str(sound.get_instance_id()), point, gain, &"", priority)


func set_loop(key: StringName, source: Node3D, level: float, pitch := 1.0) -> void:
	var identity := "%s:%s" % [source.get_instance_id(), key]
	var existing: Voice = _loops.get(identity)
	if existing:
		existing.target_db = linear_to_db(level) if level >= 0.006 else -80.0
		existing.refreshed = _time
		existing.player.pitch_scale = pitch
		existing.releasing = level < 0.006
		return
	if level < 0.006 or not audible(source.global_position, 55.0):
		return
	var event := library.get_event(key)
	if event == null or not event.looping:
		return
	var voice := _start(event, identity, source.global_position, linear_to_db(level) - event.volume_db, &"", -1)
	if voice:
		_loops[identity] = voice
		voice.owner = source
		voice.refreshed = _time
		voice.player.pitch_scale = pitch


func _start(event: Event, identity: String, point: Vector3, gain: float,
		bus: StringName, priority: int) -> Voice:
	if event.variants.is_empty() or not audible(point, event.max_distance):
		return null
	if event.cooldown > 0.0 and _cooldowns.get(identity, 0.0) > _time:
		return null
	var importance := event.priority if priority < 0 else priority
	var listener := get_viewport().get_camera_3d().global_position
	var active := 0
	var matching := 0
	var free: Voice
	var weakest: Voice
	var min_score := INF
	var weakest_match: Voice
	var min_matching_score := INF
	for voice in _voices:
		if voice.event == null:
			if free == null:
				free = voice
			continue
		active += 1
		var score := _score(voice.priority, voice.player.global_position, listener, voice.blocked, voice.gain_db)
		if voice.event == event or voice.identity == identity:
			matching += 1
			if score < min_matching_score:
				min_matching_score = score
				weakest_match = voice
		if score < min_score:
			min_score = score
			weakest = voice
	var selected := free
	var new_score := _score(importance, point, listener, 0.0, event.volume_db + gain)
	if matching >= event.max_voices:
		if min_matching_score + 0.5 >= new_score:
			return null
		selected = weakest_match
	elif active >= BUDGETS[quality]:
		if min_score + 0.5 >= new_score:
			return null
		selected = weakest
	if selected == null:
		return null
	if selected.event != null:
		_clear(selected)
	if event.cooldown > 0.0:
		_cooldowns[identity] = _time + event.cooldown
	var player := selected.player
	selected.event = event
	selected.identity = identity
	selected.priority = importance
	selected.target_db = event.volume_db + gain + rng.randf_range(-event.gain_variation_db, event.gain_variation_db)
	selected.gain_db = -58.0 if event.looping else selected.target_db
	player.stream = _pick_variant(event)
	player.bus = event.category if bus.is_empty() else bus
	player.global_position = point
	player.max_distance = event.max_distance
	player.unit_size = event.unit_size
	player.area_mask = Zone.LAYER
	player.attenuation_model = event.attenuation
	player.attenuation_filter_cutoff_hz = 14000.0
	player.attenuation_filter_db = -7.0
	player.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_PHYSICS_STEP if event.looping and quality > 0 else AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
	player.pitch_scale = rng.randf_range(1.0 - event.pitch_variation, 1.0 + event.pitch_variation)
	player.volume_db = selected.gain_db
	player.play()
	return selected


func _pick_variant(event: Event) -> AudioStream:
	var count := event.variants.size()
	if count == 1:
		return event.variants[0]
	var event_id := event.get_instance_id()
	var previous := _last_variant.get(event_id, -1) as int
	var selected := rng.randi_range(0, count - 1 if previous < 0 else count - 2)
	if previous >= 0 and selected >= previous:
		selected += 1
	_last_variant[event_id] = selected
	return event.variants[selected]


func _score(priority: float, point: Vector3, listener: Vector3, blocked: float, gain: float) -> float:
	return priority - point.distance_to(listener) * 0.23 - blocked * 4.0 + gain * 0.10


func _clear(voice: Voice) -> void:
	_loops.erase(voice.identity)
	voice.identity = ""
	voice.player.stop()
	voice.player.stream = null
	voice.event = null
	voice.owner = null
	voice.blocked = 0.0
	voice.occlusion = 0.0
	voice.releasing = false


func active_counts() -> Vector2i:
	var counts := Vector2i.ZERO
	for voice in _voices:
		if voice.event != null:
			if voice.event.looping:
				counts.x += 1
			else:
				counts.y += 1
	return counts


func set_quality(value: int) -> void:
	quality = clampi(value, 0, BUDGETS.size() - 1)
	var remaining: int = BUDGETS[quality]
	# Keep important sources when changing the budget from the pause menu.
	var active := _voices.filter(func(voice: Voice) -> bool: return voice.event != null)
	active.sort_custom(func(a: Voice, b: Voice) -> bool: return a.priority > b.priority)
	for voice: Voice in active:
		if remaining <= 0:
			_clear(voice)
			continue
		remaining -= 1
		voice.player.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_PHYSICS_STEP if quality > 0 and voice.event.looping else AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
		if quality == 0:
			voice.blocked = 0.0


func _physics_process(delta: float) -> void:
	_time += delta
	var reverb := AudioServer.get_bus_effect(AudioServer.get_bus_index(&"Reverb"), 0) as AudioEffectReverb
	reverb.room_size = move_toward(reverb.room_size, _room_target, delta * 0.52)
	var scene := get_tree().current_scene
	var scene_id := scene.get_instance_id() if scene else 0
	if _last_scene_id != scene_id:
		_last_scene_id = scene_id
		_room_target = 0.32
		music.reset(scene != null and scene.scene_file_path == "res://scenes/ui/main_menu.tscn")
		for voice in _voices:
			if voice.event != null:
				_clear(voice)
		_cooldowns.clear()
	var camera := get_viewport().get_camera_3d()
	for voice in _voices:
		if voice.event == null:
			continue
		var player := voice.player
		if voice.event.looping and is_instance_valid(voice.owner):
			player.global_position = voice.owner.global_position
			if _time - voice.refreshed > 0.25:
				voice.target_db = -80.0
				voice.releasing = true
		if not player.playing or (voice.event.looping and (not is_instance_valid(voice.owner)
				or not audible(player.global_position, voice.event.max_distance + 2.0))):
			_clear(voice)
			continue
		if voice.event.looping:
			# Smooth in amplitude so a new rev band reaches the mix before the
			# outgoing one has faded, even during rapid acceleration.
			var level := lerpf(db_to_linear(voice.gain_db), db_to_linear(voice.target_db), 1.0 - exp(-delta * 22.0))
			voice.gain_db = linear_to_db(level)
		voice.occlusion = move_toward(voice.occlusion, voice.blocked, delta * 4.0)
		player.volume_db = voice.gain_db - voice.occlusion * 9.0
		player.attenuation_filter_cutoff_hz = lerpf(14000.0, 1150.0, voice.occlusion)
		if voice.releasing and voice.gain_db < -49.0:
			_clear(voice)
	_ray_tick += delta
	if _ray_tick < 0.095:
		return
	_ray_tick = 0.0
	for key in _cooldowns.keys():
		if _cooldowns[key] <= _time:
			_cooldowns.erase(key)
	if camera == null or quality == 0:
		return
	var pending: int = RAYS_PER_TICK[quality]
	var space := camera.get_world_3d().direct_space_state
	_occlusion_ray.collision_mask = 1
	_occlusion_ray.from = camera.global_position
	for i in _voices.size():
		var voice := _voices[_ray_cursor]
		_ray_cursor = (_ray_cursor + 1) % _voices.size()
		if voice.event == null:
			continue
		_occlusion_ray.to = voice.player.global_position + Vector3.UP * 0.15
		voice.blocked = float(not space.intersect_ray(_occlusion_ray).is_empty())
		pending -= 1
		if pending == 0:
			break


func set_room(profile: StringName) -> void:
	_room_target = float({
		&"Neva": 0.21, &"Palace": 0.19, &"Canal": 0.42, &"Courtyards": 0.49, &"Stables": 0.42,
		&"Cathedral": 0.93, &"Gallery": 0.66, &"Cellar": 0.45, &"Showroom": 0.34,
		&"BirmenburgTunnel": 0.84,
	}.get(profile, 0.32))


func describe_sources() -> PackedStringArray:
	var rows := PackedStringArray()
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return rows
	for voice in _voices:
		if voice.event != null:
			rows.append("%s  %.1f m  occlusion %.0f%%" % [voice.identity, camera.global_position.distance_to(voice.player.global_position),
					voice.occlusion * 100.0])
	return rows


func source_radii() -> Array[Vector4]:
	var radii: Array[Vector4] = []
	for voice in _voices:
		if voice.event != null:
			var point := voice.player.global_position
			radii.append(Vector4(point.x, point.y, point.z, voice.event.max_distance))
	return radii
