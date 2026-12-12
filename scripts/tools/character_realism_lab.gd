extends Node3D

## F6 compares two real builds at the same physics tick. Keep this scene and
## its two scripts portable to the previous release, including the old rig.
const Player := preload("res://scenes/player/player.tscn")
const Preview := preload("res://scenes/player/historical_character_preview.tscn")
const Citizen := preload("res://scenes/npc/citizen_npc.tscn")
const Baranov := preload("res://scenes/npc/baranov.tscn")
const Lineup := preload("res://scenes/npc/citizen_lineup.tscn")
const LineupScript = preload("res://scripts/tools/citizen_lineup.gd")
const Controller = preload("res://scripts/player/player_controller.gd")
const Step = preload("res://scripts/world/character_step.gd")
const Overlay = preload("res://scripts/tools/character_lab_overlay.gd")
const REFERENCE := "user://hr5-reference"
const MOVES := ["Покой", "Шаг", "Бег", "Торможение", "Поворот 90°", "Разворот 180°",
		"Боковой шаг", "Назад", "Прыжок", "Разговор"]
const GAITS := ["По роли", "Прогулка", "Деловая", "Усталость", "Пожилой", "Строй",
		"Рабочий", "Платье", "Пальто", "Спешка"]

@onready var overlay: Overlay = $HUD/Overlay
var actor: CharacterBody3D
var visual: Node3D
var camera: Camera3D
var _key: DirectionalLight3D
var _environment: Environment
var _probe := KinematicCollision3D.new()
var _role: OptionButton
var _identity: SpinBox
var _next_face: Button
var _next_build: Button
var _gait: OptionButton
var _level: OptionButton
var _light: OptionButton
var _surface: OptionButton
var _move: OptionButton
var _view: OptionButton
var _numbers: Label
var _notice: Label
var _ticks := 0
var _time := 0.0
var _direction := 1.0
var _paused := false
var _capture := 0
var _pose_us := 0.0


func _ready() -> void:
	# Inherit actual preview lighting & camera without adding its static models.
	var preview := Preview.instantiate()
	for path in ["Environment", "KeyLight", "Camera3D"]:
		var child := preview.get_node(path)
		child.owner = null
		preview.remove_child(child)
		add_child(child)
	preview.free()
	camera = $Camera3D
	camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	camera.fov = 35.0
	_key = $KeyLight
	_environment = $Environment.environment.duplicate()
	$Environment.environment = _environment
	_panel()
	_lighting()
	_build()
	_spawn()


func _choice(box: Control, caption: String, items: Array) -> OptionButton:
	var row := HBoxContainer.new()
	box.add_child(row)
	var title := Label.new()
	title.text = caption
	title.custom_minimum_size.x = 90
	row.add_child(title)
	var picker := OptionButton.new()
	picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for value: String in items:
		picker.add_item(value)
	row.add_child(picker)
	return picker


func _panel() -> void:
	var panel := PanelContainer.new()
	$HUD.add_child(panel)
	panel.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	panel.offset_left = 10
	panel.offset_top = 10
	panel.offset_bottom = -10
	panel.offset_right = 320
	var scroll := ScrollContainer.new()
	panel.add_child(scroll)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(box)
	var title := Label.new()
	title.text = " ПЕТЕРБУРГЪ    /    ЛЮДИ  5.0"
	title.modulate = Color("#e6be79")
	box.add_child(title)
	_role = _choice(box, "Роль", ["Герой"] + LineupScript.OUTFIT_NAMES + ["Извозчик", "Баранов"])
	_role.item_selected.connect(func(_i: int): _spawn())
	var row := HBoxContainer.new()
	box.add_child(row)
	var label := Label.new()
	label.text = "Облик · seed"
	row.add_child(label)
	_identity = SpinBox.new()
	_identity.min_value = 1
	_identity.max_value = 4294967295
	_identity.value = 1899
	_identity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_identity)
	_identity.value_changed.connect(func(_v: float): _spawn())
	var variants := HBoxContainer.new()
	box.add_child(variants)
	_next_face = Button.new()
	_next_face.text = "Лицо ›"
	_next_face.pressed.connect(func(): _next_shape(true))
	_next_build = Button.new()
	_next_build.text = "Телосложение ›"
	_next_build.pressed.connect(func(): _next_shape(false))
	for button in [_next_face, _next_build]:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		variants.add_child(button)
	_gait = _choice(box, "Походка", GAITS)
	_gait.item_selected.connect(func(_i: int): _spawn())
	_level = _choice(box, "Детали", ["LOD 0", "LOD 1", "LOD 2", "LOD 3"])
	_level.item_selected.connect(func(_i: int): _apply_level())
	_move = _choice(box, "Действие", MOVES)
	_move.item_selected.connect(func(_i: int): _spawn())
	_surface = _choice(box, "Опора", ["Площадка", "Лестница", "Уклон", "Брусчатка"])
	_surface.item_selected.connect(func(_i: int): _build(); _spawn())
	_light = _choice(box, "Свет", ["День", "Фонарь", "Дождь", "Интерьер"])
	_light.item_selected.connect(func(_i: int): _lighting())
	_view = _choice(box, "Камера", ["Анфас", "Профиль", "Три четверти", "Лицо", "Стопы", "Спина"])
	_view.item_selected.connect(func(_i: int): _frame())
	var debug := CheckButton.new()
	debug.text = "Скелет и контакты"
	debug.toggled.connect(func(on: bool): overlay.debug = on; overlay.queue_redraw())
	box.add_child(debug)
	_numbers = Label.new()
	box.add_child(_numbers)
	var help := Label.new()
	help.text = "Голубой · кости    Песочный · Jolt\nЗелёный · опора   Розовый · IK\nЗолото · ЦМ    Красный · v × ¼ с\nP пауза   R повтор   H скрыть\nF5 эталон    F6 сравнить\n← → граница    Esc закрыть"
	help.modulate = Color("#c5d4dd")
	help.add_theme_font_size_override("font_size", 14)
	box.add_child(help)
	_notice = Label.new()
	_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_notice.modulate = Color("#e6be79")
	box.add_child(_notice)


func _spawn() -> void:
	_clear_reference()
	if actor:
		actor.free()
	var role := _role.selected
	if role == 0:
		actor = Player.instantiate()
	elif role == 14:
		actor = Baranov.instantiate()
	else:
		actor = Citizen.instantiate()
		actor.set("outfit", role)
		# Consult the packed lineup: do not construct an unused district
		# atmosphere or 11 other actors on each seed change.
		var state := Lineup.get_state()
		for slot in state.get_node_count():
			var costume := 0
			var social_class := 0
			for i in state.get_node_property_count(slot):
				match state.get_node_property_name(slot, i):
					&"outfit": costume = state.get_node_property_value(slot, i)
					&"citizen_type": social_class = state.get_node_property_value(slot, i)
			if costume == role:
				actor.name = state.get_node_name(slot)
				actor.set("citizen_type", social_class)
				break
		actor.set("variation_seed", int(_identity.value))
		actor.set("crowd_lod", true)
	actor.position = Vector3(0, 0.01, 0)
	add_child(actor)
	actor.set_physics_process(false)
	actor.set_process_input(false)
	actor.set_process_unhandled_input(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	camera.make_current()
	visual = actor.get_node("CharacterVisual")
	var presence := visual.get_node_or_null("StoryPresence")
	if presence:
		presence.set_physics_process(false)
	# In the original build the blink depends on the transient instance ID.
	# Use the same onset in both captures, without changing game behaviour.
	visual.set("_blink_time", 0.0)
	overlay.track(actor, camera)
	_identity.editable = actor.has_method("set_city_goal")
	_next_face.disabled = not _identity.editable or not visual.get("appearance")
	_next_build.disabled = _next_face.disabled
	_gait.disabled = not actor.has_method("set_gait_kind")
	_level.disabled = not actor.has_method("set_preview_lod")
	if not _gait.disabled:
		actor.call("set_gait_kind", _gait.selected - 1)
	_apply_level()
	_ticks = 0
	_time = 0
	_direction = 1.0
	_pose_us = 0.0
	_frame()


func _next_shape(face: bool) -> void:
	# Only offer combinations reachable through the production wardrobe for
	# this role. The selected seed is reproducible in the actual population.
	var current = visual.get("appearance")
	var schema: Script = current.get_script()
	var key := &"face_id" if face else &"build_id"
	var start := int(current.get(key))
	var options := {}
	for id in range(1, 513):
		var candidate = schema.call("create", 0, Color.WHITE, Color.BLACK, id, _role.selected)
		var value := int(candidate.get(key))
		if not options.has(value):
			options[value] = id
	for offset in range(1, 33):
		var choice := (start + offset) % 32
		if options.has(choice):
			_identity.value = options[choice]
			return


func _apply_level() -> void:
	if not _level.disabled:
		actor.call("set_preview_lod", _level.selected)


func _lighting() -> void:
	var mode := _light.selected
	_environment.background_color = [Color("#667485"), Color("#151d2b"), Color("#394a5c"), Color("#554638")][mode]
	_environment.ambient_light_energy = [0.73, 0.15, 0.52, 0.29][mode]
	_key.light_energy = [1.05, 0.09, 0.34, 0.35][mode]
	$Gas.visible = mode == 1 or mode == 3
	$Gas.light_energy = 2.5 if mode == 1 else 1.45
	for parameter in [&"district_wetness", &"district_rain", &"district_lamplight"]:
		var lit := mode == 1 if parameter == &"district_lamplight" else mode == 2
		RenderingServer.global_shader_parameter_set(parameter, float(lit))


func _block(center: Vector3, size: Vector3, hue: Color, slope := 0.0) -> void:
	var ground := StaticBody3D.new()
	ground.position = center
	ground.rotation.x = slope
	$Course.add_child(ground)
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	collider.shape = box
	ground.add_child(collider)
	var surface := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	var stone := StandardMaterial3D.new()
	stone.albedo_color = hue
	stone.roughness = 0.89
	mesh.material = stone
	surface.mesh = mesh
	ground.add_child(surface)


func _build() -> void:
	for tile in $Course.get_children():
		tile.free()
	_block(Vector3(0, -0.11, 0), Vector3(28, 0.22, 32), Color("#665f56"))
	var stone := Color("#88817a")
	match _surface.selected:
		1:
			for i in 8:
				var height := 0.14 * (i + 1)
				_block(Vector3(0, height * 0.5, -1.24 - 0.48 * i), Vector3(5, height, 0.48), stone)
			_block(Vector3(0, 0.56, -8.84), Vector3(5, 1.12, 8), stone)
		2:
			var angle := atan2(1.12, 3.84)
			var origin := Vector3(0, 0.56, -2.92) - Vector3.UP.rotated(Vector3.RIGHT, angle) * 0.1
			_block(origin, Vector3(5, 0.2, Vector2(3.84, 1.12).length()), stone, angle)
			_block(Vector3(0, 0.56, -8.84), Vector3(5, 1.12, 8), stone)
		3:
			for i in 36:
				var h := 0.011 + (i * 17 % 11) * 0.003
				_block(Vector3(0, h * 0.5, -0.815 - 0.23 * i), Vector3(5, h, 0.226), stone.darkened(h * 5.0))


func _frame() -> void:
	var view := _view.selected
	var focus := actor.position + Vector3.UP * 0.98
	var angle := deg_to_rad([0.0, 90.0, 36.0, 10.0, 73.0, 180.0][view])
	var extent := 2.6
	if view == 3:
		focus = visual.call("head_hit_center")
		extent = 0.68 if _role.selected in [1, 13] else 0.61
	elif view == 4:
		focus.y -= 0.7
		extent = 0.99
	var distance := extent / (2.0 * tan(deg_to_rad(camera.fov * 0.5)))
	camera.position = focus + Vector3(sin(angle), 0.035, -cos(angle)) * distance
	camera.look_at(focus)
	$Gas.position = actor.position + Vector3(-1.0, 2.03, -1.2)


func _physics_process(delta: float) -> void:
	if _paused:
		return
	_ticks += 1
	_time = _ticks * delta
	var mode := _move.selected
	var running := mode in [2, 3]
	var travel := Vector3.FORWARD
	var speed := Controller.SPRINT_SPEED if running else Controller.WALK_SPEED
	if mode == 1 and actor.has_method("set_gait_kind"):
		speed = float(actor.get("walk_speed")) * actor.get("gait_profile").pace
	if mode in [0, 4, 5, 9] or (mode == 3 and fmod(_time, 3.0) >= 1.45):
		speed = 0.0
	if mode == 6:
		travel = Vector3.RIGHT
	elif mode == 7:
		travel = Vector3.BACK
	var progress := actor.position.dot(travel)
	if progress > 7.0:
		_direction = -1.0
	elif progress < -0.18:
		_direction = 1.0
	travel *= _direction
	var facing := travel
	if mode in [4, 5]:
		facing = Vector3.FORWARD if fmod(_time, 4.0) < 2.0 else (Vector3.RIGHT if mode == 4 else Vector3.BACK)
	elif mode in [6, 7]:
		facing = Vector3.FORWARD
	var horizontal := actor.velocity.slide(Vector3.UP)
	var brake := speed < horizontal.length() or travel.dot(horizontal) < 0.0
	horizontal = horizontal.move_toward(travel * speed,
			(Controller.GROUND_BRAKING if brake else Controller.GROUND_ACCELERATION) * delta)
	actor.velocity.x = horizontal.x
	actor.velocity.z = horizontal.z
	if not actor.is_on_floor():
		actor.velocity += actor.get_gravity() * delta
	elif mode == 8 and fmod(_time, 2.0) >= 0.6 and fmod(_time - delta, 2.0) < 0.6:
		actor.velocity.y = Controller.JUMP_SPEED
	var start := actor.position
	var stepped := actor.is_on_floor() and actor.velocity.y <= 0.0 and Step.try_step(
			actor, horizontal * delta, overlay.collider.shape.radius, _probe)
	actor.move_and_slide()
	if stepped:
		actor.apply_floor_snap()
	var stride := float(actor.get("stride_scale")) if actor.has_method("set_city_goal") else 1.0
	var tick := Time.get_ticks_usec()
	visual.call("animate", delta, actor.position - start, facing, actor.is_on_floor(),
			actor.get_floor_normal() if actor.is_on_floor() else Vector3.UP, actor.velocity.y,
			running, stride, _level.disabled or _level.selected <= 1)
	if mode == 0:
		visual.call("pose_attention", delta, 0.0, false)
	elif mode == 9:
		visual.call("pose_conversation", fmod(_time, 3.5), 3.5, fmod(_time, 7.0) < 3.5)
	_pose_us = lerpf(_pose_us, Time.get_ticks_usec() - tick, 1.0 - exp(-delta * 7.0))
	_frame()
	if overlay.debug or _ticks % 6 == 1:
		_update_stats()
	if _capture and _ticks >= Engine.physics_ticks_per_second * 2 + 15:
		_paused = true
		_compare()


func _update_stats() -> void:
	var snapshot := {}
	if visual.has_method("locomotion_snapshot"):
		snapshot = visual.call("locomotion_snapshot")
	overlay.stats = snapshot
	if overlay.debug:
		overlay.queue_redraw()
	var state := str(snapshot.get("state", MOVES[_move.selected]))
	_numbers.text = "%s   ·   φ %.3f\n%.2f м/с   ·   поза %.0f мкс\nТакт %d   ·   %d Гц" % [
			state, visual.get("phase"), actor.velocity.length(), _pose_us,
			_ticks, Engine.physics_ticks_per_second]
	if not _next_face.disabled:
		var person = visual.get("appearance")
		_numbers.text += "\nЛицо %02d   ·   тип %d   ·   %d лет" % [
				person.face_id + 1, person.build_id + 1, person.age]
		if visual.get("upper_body").has_node("UniversityCollar"):
			_numbers.text += "\nСтуденческий сюртук"


func _key_for_capture() -> String:
	return str([_role.selected, _identity.value, _move.selected, _surface.selected,
			_light.selected, _view.selected, _gait.selected, _level.selected,
			Engine.physics_ticks_per_second, get_viewport().get_visible_rect().size])


func _clear_reference() -> void:
	_paused = false
	_capture = 0
	$HUD.visible = true
	overlay.reference = null
	_notice.text = ""
	overlay.queue_redraw()


func _compare() -> void:
	var operation := _capture
	var key := _key_for_capture()
	await RenderingServer.frame_post_draw
	if operation != _capture or key != _key_for_capture():
		_clear_reference()
		return
	_clear_reference()
	_paused = true
	if operation == 1:
		var image := get_viewport().get_texture().get_image()
		var file := FileAccess.open(REFERENCE + ".txt", FileAccess.WRITE)
		if file and image and image.save_png(REFERENCE + ".png") == OK:
			file.store_string(key)
			_notice.text = "Эталон записан. Повторите с F6 в другой сборке."
		else:
			_notice.text = "Не удалось записать эталон."
	elif FileAccess.file_exists(REFERENCE + ".txt") and FileAccess.get_file_as_string(REFERENCE + ".txt") == key:
		var saved := Image.load_from_file(REFERENCE + ".png")
		if saved and not saved.is_empty():
			overlay.reference = ImageTexture.create_from_image(saved)
			overlay.queue_redraw()
			_notice.text = "Слева эталон, справа текущая сборка."
		else:
			_notice.text = "Нет файла эталона."
	else:
		_notice.text = "Нужен эталон F5 с тем же ракурсом, режимом и окном."


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.physical_keycode:
		KEY_R: _spawn()
		KEY_H: $HUD.visible = not $HUD.visible
		KEY_P:
			if overlay.reference:
				_clear_reference()
			else:
				_paused = not _paused
		KEY_ESCAPE: _clear_reference()
		KEY_LEFT, KEY_RIGHT:
			overlay.wipe = clampf(overlay.wipe + (-0.05 if event.physical_keycode == KEY_LEFT else 0.05), 0.0, 1.0)
			overlay.queue_redraw()
		KEY_F5, KEY_F6:
			if DisplayServer.get_name() != "headless":
				_spawn()
				_capture = 1 if event.physical_keycode == KEY_F5 else 2
				$HUD.visible = false
