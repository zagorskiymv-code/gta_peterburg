extends Node3D
## Interactive source, weather and spatial-audio comparison.

const GameAudio = preload("res://scripts/audio/audio_manager.gd")
const Library = preload("res://scripts/audio/audio_library.gd")
const Geometry = preload("res://scripts/world/district_geometry.gd")
const DistrictAudio = preload("res://scripts/audio/district_audio.gd")
const VehicleAudio = preload("res://scripts/vehicles/vehicle_audio.gd")
const Powertrain = preload("res://scripts/vehicles/vehicle_powertrain.gd")
const Surface = preload("res://scripts/vehicles/vehicle_surface.gd")
const TownVoices = preload("res://scripts/audio/town_voices.gd")
const Weapon = preload("res://resources/weapons/audio/revolver.wav")

@export var voice_profile: GameAudio.VoiceProfile

var camera := Camera3D.new()
var emitter := Node3D.new()
var engine := VehicleAudio.new()
var _powertrain := Powertrain.new()
var ambience := DistrictAudio.new()
var _source_time := 0.0
var _moving := false
var _rpm := 0.0
var _rain := 0.0
var _material := &"cobble"
var _surface_option: OptionButton
var _voice_index := 0
var _boxing_index := 0
var _wall: StaticBody3D
var _reverb_zone: Area3D


func _ready() -> void:
	add_child(camera)
	camera.position = Vector3(0, 3.2, 10.5)
	camera.look_at(Vector3(0, 1, 0))
	camera.make_current()
	add_child(emitter)
	emitter.position = Vector3(0, 0.4, 0)
	emitter.add_child(engine)
	_powertrain.configure(preload("res://resources/vehicles/benz_victoria.tres"))
	add_child(ambience)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-55, -35, 0)
	add_child(light)
	var metal := Geometry.solid_material(Color("#7b6e5f"))
	var stone := Geometry.solid_material(Color("#9e9384"))
	for i in 5:
		Geometry.box(self, "Surface", Vector3((i - 2) * 3.0, -0.15, 0), Vector3(2.94, 0.3, 10.0),
				Geometry.solid_material(Color.from_hsv(0.10 + i * 0.09, 0.22, 0.48 + i * 0.055)), true)
	_wall = Geometry.collider(self, "AcousticBarrier", Vector3(0, 1.5, 5), Vector3(6, 3, 0.25))
	_wall.collision_layer = 0
	Geometry.box(emitter, "Source", Vector3.UP * 0.2, Vector3(0.52, 0.52, 0.52), metal)
	Geometry.box(self, "BackWall", Vector3(0, 1.5, -5.2), Vector3(15, 3, 0.3), stone, true)
	_reverb_zone = GameAudio.Zone.mount(self, Vector3.ZERO, Vector3(21, 12, 31), 0.42)
	_reverb_zone.reverb_bus_enabled = false
	_controls()


func _controls() -> void:
	var canvas := CanvasLayer.new()
	add_child(canvas)
	var panel := VBoxContainer.new()
	panel.position = Vector2(18, 14)
	canvas.add_child(panel)
	var title := Label.new()
	title.text = "Audio Test Lab · F10 — диагностика"
	panel.add_child(title)
	_surface_option = OptionButton.new()
	for material in Library.MATERIALS:
		_surface_option.add_item(String(material))
	_surface_option.item_selected.connect(func(index: int) -> void:
		_material = StringName(_surface_option.get_item_text(index)))
	panel.add_child(_surface_option)
	_button(panel, "Шаг", func() -> void: _event(StringName("step/" + _material)))
	_button(panel, "Копыто", func() -> void: _event(StringName("hoof/" + _material)))
	_button(panel, "Велосипедный механизм", func() -> void: _event(&"pedal"))
	_button(panel, "Экипаж: скрип и сбруя", func() -> void:
		_event(&"creak")
		_event(&"harness"))
	_button(panel, "Движущийся автомобиль", func() -> void: _moving = not _moving)
	_button(panel, "Benz Victoria / Racer 1899 / Романов", func() -> void:
		_rpm = 0.0
		engine.engine_family = {"victoria": "racer", "racer": "romanov", "romanov": "victoria"}[engine.engine_family])
	_button(panel, "Дождь: выкл. / слабый / сильный", func() -> void:
		_rain = 0.35 if _rain == 0.0 else (1.0 if _rain < 0.5 else 0.0))
	_button(panel, "Выстрел", func() -> void:
		GameAudio.instance.play_stream(Weapon, emitter.global_position, -7.0)
		_event(&"report_tail"))
	_button(panel, "Городские животные", func() -> void: _event([&"dog", &"cat", &"horse", &"sparrow", &"gull"].pick_random()))
	_button(panel, "Удар в лицо / грудь / живот / блок", func() -> void:
		_event(Library.BOXING.keys()[_boxing_index])
		_boxing_index = (_boxing_index + 1) % Library.BOXING.size())
	_button(panel, "Препятствие", func() -> void: _wall.collision_layer = 1 - _wall.collision_layer)
	_button(panel, "Неф / улица", func() -> void:
		var inside := not camera.is_in_group(&"interior_camera")
		if inside:
			camera.add_to_group(&"interior_camera")
			camera.set_meta(&"audio_room", &"Cathedral")
		else:
			camera.remove_from_group(&"interior_camera")
		_reverb_zone.reverb_bus_enabled = inside
		GameAudio.instance.set_room(&"Cathedral" if inside else &"Street")
		_event(&"bell"))
	_button(panel, "Русские реплики", func() -> void:
		var profiles := [TownVoices.CLERK, TownVoices.VENDOR, TownVoices.TOWNSWOMAN, TownVoices.TRAFFIC]
		var profile: GameAudio.VoiceProfile = voice_profile if voice_profile else profiles[_voice_index]
		var key: StringName = profile.lines.keys()[0]
		GameAudio.instance.play_stream(profile.lines[key], emitter.global_position, -10.0, 14, &"Voices")
		_voice_index = (_voice_index + 1) % profiles.size())
	_button(panel, "Музыка: салон / прогулка / финал", func() -> void:
		var music := GameAudio.instance.music
		music.cue(&"exploration" if music.state == &"menu" else (&"success" if music.state == &"exploration" else &"menu")))
	_button(panel, "Качество: низкое / среднее / высокое", func() -> void:
		GameAudio.instance.set_quality((GameAudio.instance.quality + 1) % 3))


func _physics_process(delta: float) -> void:
	if _moving:
		_source_time += delta
		emitter.position.x = sin(_source_time * 0.65) * 8.0
		_rpm = 0.5 + 0.45 * sin(_source_time * 0.88)
	_powertrain.running = _moving
	_powertrain.throttle = _rpm if _moving else 0.0
	_powertrain.rpm = lerpf(_powertrain.profile.idle_rpm, _powertrain.profile.redline_rpm, _powertrain.throttle)
	engine.update_audio(_powertrain, 4.0 if _moving else 0.0, 0.69, 0.0,
			false, 1.0, Surface.Kind.COBBLE, _rain, delta)
	ambience.update_mix(camera, 17.0, _rain, _rain, delta)


func _event(key: StringName) -> void:
	GameAudio.instance.play_event(key, emitter, emitter.global_position)


func _button(panel: Control, title: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = title
	button.pressed.connect(action)
	panel.add_child(button)
	return button
