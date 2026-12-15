extends Node3D

const GameAudio = preload("res://scripts/audio/audio_manager.gd")
## Layer weights use metres to landmarks, with no switch at a district boundary.

const PROFILES := [
	[&"Nevsky", Vector2(-44, -449), 120.0, Vector3(0.65, 0.21, 0.0)],
	[&"Palace", Vector2(-113, -535), 84.0, Vector3(0.23, 0.69, 0.03)],
	[&"Neva", Vector2(-85, -161), 106.0, Vector3(0.12, 0.8, 0.72)],
	[&"Canal", Vector2(47, -8), 96.0, Vector3(0.19, 0.30, 0.68)],
	[&"Courtyards", Vector2(-39, -39), 73.0, Vector3(0.10, 0.24, 0.03)],
	[&"Isaac", Vector2(-270, -405), 56.0, Vector3(0.18, 0.46, 0.04)],
	[&"Stables", Vector2(-63, -273), 49.0, Vector3(0.10, 0.28, 0.02)],
]
const LAYERS := GameAudio.Library.BEDS + GameAudio.Library.LICENSED_BEDS
const SHIP_WHISTLE := Vector3(-148.0, 5.0, -207.0)
const CATHEDRAL_BELL := Vector3(-270, 23.0, -405)

var district: StringName = &"Nevsky"
var acoustic: StringName = &"Street"
var rain := 0.0
var _layers: Array[AudioStreamPlayer] = []
var _base_gain := PackedFloat32Array()
var _duck_db := 0.0
var _previous_minute := -1
var _drip_delay := 2.0
var _birds_delay := 6.0
var _outside := 1.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group(&"district_audio")
	if get_parent().is_in_group(&"district_atmosphere"):
		GameAudio.Zone.mount(self, Vector3(-39, 3, -39), Vector3(22, 8, 24), 0.12)
		GameAudio.Zone.mount(self, Vector3(47, 2, -8), Vector3(25, 7, 37), 0.10)
		GameAudio.Zone.mount(self, Vector3(-113, 3, -535), Vector3(70, 8, 70), 0.04)
	for i in LAYERS.size():
		var track := AudioStreamPlayer.new()
		var event := GameAudio.instance.library.get_event(LAYERS[i])
		track.bus = event.category
		track.stream = event.variants[0]
		track.volume_db = -64.0
		add_child(track)
		_layers.append(track)
		_base_gain.append(-64.0)


func _exit_tree() -> void:
	for track in _layers:
		track.stop()
		track.stream = null


func _process(delta: float) -> void:
	var dialogue := GameAudio.instance.music.dialogue
	_duck_db = move_toward(_duck_db, -16.0 if dialogue else 0.0, delta * 36.0)
	var menu_paused := get_tree().paused and not dialogue
	for i in _layers.size():
		var track := _layers[i]
		track.stream_paused = menu_paused
		track.volume_db = _base_gain[i] + _duck_db


func blend_at(point: Vector3) -> Vector3:
	var xz := Vector2(point.x, point.z)
	var blend := Vector3(0.025, 0.08, 0.015)
	var sum := 0.12
	var highest := 0.0
	district = &"Outskirts"
	for profile in PROFILES:
		var center: Vector2 = profile[1]
		var distance := xz.distance_to(center)
		var weight := pow(maxf(0.0, 1.0 - distance / float(profile[2])), 2.0)
		blend += Vector3(profile[3]) * weight
		sum += weight
		if weight > highest:
			highest = weight
			district = profile[0]
	var mix := blend / sum
	var country := smoothstep(210,330,point.x) * (1.0-smoothstep(566,605,point.x))
	var shelter := (1.0-smoothstep(6,12,absf(point.z+27))) * smoothstep(511,535,point.x) * (1.0-smoothstep(569,585,point.x))
	return mix.lerp(Vector3(0,1.0-.92*shelter,0),country)


func update_mix(camera: Camera3D, hour: float, intensity: float, wetness: float, delta: float) -> void:
	if camera == null or _layers.is_empty():
		return
	var position := camera.global_position
	var interior := camera.is_in_group(&"interior_camera")
	_outside = move_toward(_outside, 0.18 if interior else 1.0, delta * 0.65)
	var scene_mix := blend_at(position)
	var in_tunnel := position.x >= 521 and position.x < 585 and absf(position.z+27) < 6
	if in_tunnel:
		district = &"BirmenburgTunnel"
	var current_profile: StringName = camera.get_meta(&"audio_room", &"Room") if interior else district
	if acoustic != current_profile:
		acoustic = current_profile
		GameAudio.instance.set_room(acoustic)
	rain = intensity
	var levels := layer_levels(position, scene_mix, hour, intensity)
	if in_tunnel:
		levels[3] *= .17
		levels[4] *= .17
	for i in _layers.size():
		var track := _layers[i]
		var target := linear_to_db(maxf(0.0002, float(levels[i]) * _outside))
		_base_gain[i] = move_toward(_base_gain[i], target, delta * 18.0)
		if _base_gain[i] > -59.0 and not track.playing:
			track.play()
		elif target < -62.0 and _base_gain[i] < -60.0 and track.playing:
			track.stop()

	var minute := floori(hour * 60.0)
	if minute == _previous_minute + 1 and not interior:
		if minute in [420, 1080]:
			GameAudio.instance.play_event(&"bell", self, CATHEDRAL_BELL, 4.0, &"World", 20)
		elif minute in [510, 935]:
			GameAudio.instance.play_event(&"ship_steam", self, SHIP_WHISTLE)
	_previous_minute = minute
	_drip_delay -= delta
	if _drip_delay <= 0.0:
		_drip_delay = GameAudio.instance.rng.randf_range(1.7, 7.0)
		if in_tunnel:
			var wall := -31.4 if GameAudio.instance.rng.randf() < .5 else -22.6
			GameAudio.instance.play_event(&"drip",self,Vector3(position.x,1.3,wall),-2.0,&"Weather")
		elif not interior and wetness > 0.25 and intensity < 0.14:
			var offset := Vector3(GameAudio.instance.rng.randf_range(-6.0, 6.0), -1.0, GameAudio.instance.rng.randf_range(-6.0, 6.0))
			GameAudio.instance.play_event(&"drip", self, position + offset, -8.0, &"Weather")


	_birds_delay -= delta
	if _birds_delay <= 0.0:
		_birds_delay = GameAudio.instance.rng.randf_range(8.0, 24.0) if hour < 9.0 else GameAudio.instance.rng.randf_range(18.0, 38.0)
		if not interior and not in_tunnel and intensity < 0.53 and hour > 5.0 and hour < 20.5:
			_play_birds(position)


static func layer_levels(position: Vector3, scene_mix: Vector3, hour: float, intensity: float) -> PackedFloat32Array:
	var activity := 0.13 + 0.87 * smoothstep(5.2, 9.0, hour) * (1.0 - smoothstep(18.5, 23.0, hour))
	var heavy := smoothstep(0.42, 0.95, intensity)
	var point := Vector2(position.x, position.z)
	var shoreline := 1.0 - smoothstep(16.0, 110.0, point.distance_to(Vector2(-85, -161)))
	var canal_bank := Vector2(clampf(point.x, 48.0, 62.0), clampf(point.y, -90.0, 90.0))
	var canal := 1.0 - smoothstep(5.0, 29.0, point.distance_to(canal_bank))
	# Keep the constant wind bed beneath Foley in sheltered districts.
	var wind := lerpf(0.034, 0.115, smoothstep(0.35, 0.80, scene_mix.y))
	return PackedFloat32Array([scene_mix.x * activity * 0.15, scene_mix.y * wind,
			scene_mix.z * maxf(canal, shoreline) * 0.15, intensity * (1.0 - heavy * 0.65) * 0.19,
			intensity * heavy * 0.24, shoreline * 0.14])


func _play_birds(listener: Vector3) -> void:
	var audio := GameAudio.instance
	if district == &"Neva":
		var river := Vector3(-105.0, 8.0, listener.z + audio.rng.randf_range(-20.0, 20.0))
		audio.play_event(&"gull", self, river)
		return
	var angle := audio.rng.randf_range(0.0, TAU)
	var distance := audio.rng.randf_range(10.0, 34.0)
	var perch := listener + Vector3(cos(angle) * distance, 5.0, sin(angle) * distance)
	var route := audio.rng.randf()
	var bird := &"crow" if route < 0.18 else (&"pigeon" if route < 0.43 else &"sparrow")
	audio.play_event(bird, self, perch)


func reset_clock(minute: int) -> void:
	_previous_minute = minute
