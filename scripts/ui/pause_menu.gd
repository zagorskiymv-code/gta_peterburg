extends CanvasLayer

const GameAudio = preload("res://scripts/audio/audio_manager.gd")

const Period = preload("res://scripts/ui/period_theme.gd")

const MapView = preload("res://scripts/ui/pause_city_map.gd")
const PetersburgWalk = preload("res://scripts/city/petersburg_walk.gd")
const Preferences = preload("res://scripts/ui/game_preferences.gd")
const GAME := "res://scenes/world/new_game.tscn"
const CONTINUE := "res://scenes/world/continue_game.tscn"
const CityRecord = preload("res://scripts/city/city_record.gd")
const Wallet = preload("res://scripts/systems/wallet.gd")
const DRIVING_GROUND := "res://scenes/vehicles/driving_ground.tscn"
const MAIN := "res://scenes/ui/main_menu.tscn"
const GOLD := Period.BRASS_LIGHT
const INK := Period.INK

@export var main_menu := false

var _world: Node3D
var _player: CharacterBody3D
var _visual: Node3D
var _source: Node2D
var _map: MapView
var petersburg_walk: PetersburgWalk
var _walk_legend: Label
var _overlay: Control
var _content: VBoxContainer
var _heading: Label
var _font := Period.typeface()
var _settings: Preferences
var _pages: Dictionary[String, Control] = {}
var _is_open := false
var _leaving := false
var _prior_mouse := Input.MOUSE_MODE_CAPTURED
var _feedback: Label
var _fps_option: CheckButton


func _ready() -> void:
	if _settings == null:
		_settings = Preferences.new()
		_settings.load_values()
	_settings.apply(get_tree().root)
	_build_shell()
	if main_menu:
		GameAudio.instance.music.cue(&"menu")
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_page("Главное меню")
	else:
		_overlay.hide()


func configure(world: Node3D, player: CharacterBody3D, plan: Node2D, preferences: Preferences) -> void:
	_world = world
	_player = player
	_visual = player.get_node("CharacterVisual")
	_source = plan
	_settings = preferences


func _input(event: InputEvent) -> void:
	if main_menu or _leaving or not event.is_action_pressed(&"ui_cancel", false) or not is_instance_valid(_player):
		return
	get_viewport().set_input_as_handled()
	if _is_open:
		_resume()
	else:
		_pause()


func _pause() -> void:
	GameAudio.instance.play_ui(&"paper")
	_prior_mouse = Input.mouse_mode
	_is_open = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_page("Пауза")
	_overlay.show()


func _resume() -> void:
	GameAudio.instance.play_ui(&"paper")
	_is_open = false
	_overlay.hide()
	Input.mouse_mode = _prior_mouse
	get_tree().paused = false


func _start_game() -> void:
	var result := CityRecord.start_new_city()
	if result != OK:
		if is_instance_valid(_feedback):
			_feedback.text = "Не удалось создать новую городскую хронику."
		return
	_change_scene(GAME)


func _change_scene(path: String) -> void:
	if _leaving:
		return
	_leaving = true
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file.call_deferred(path)


func _build_shell() -> void:
	_overlay = Control.new()
	_overlay.name = "MenuLayout"
	add_child(_overlay)
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	var shade := ColorRect.new()
	shade.color = Color("#1b1111ed") if main_menu else Color("#171112e4")
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var margins := MarginContainer.new()
	_overlay.add_child(margins)
	margins.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margins.add_theme_constant_override("margin_" + side, 24)
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", _style(Period.DARK, GOLD, 17))
	margins.add_child(frame)
	var spread := HBoxContainer.new()
	spread.add_theme_constant_override("separation", 18)
	frame.add_child(spread)
	var navigation := VBoxContainer.new()
	navigation.custom_minimum_size.x = 231
	navigation.add_theme_constant_override("separation", 7)
	spread.add_child(navigation)
	navigation.add_child(_label("Петербургъ", 35, Period.CREAM))
	navigation.add_child(_label("1899", 20, GOLD))
	var rule := HSeparator.new()
	navigation.add_child(rule)
	if main_menu:
		var save := ConfigFile.new()
		if save.load(Wallet.SAVE_PATH) == OK and (save.has_section("campaign") or save.has_section("again_twenty_five")):
			navigation.add_child(_button("Продолжить сюжет", func() -> void: _change_scene(CONTINUE)))
		navigation.add_child(_button("Начать игру", _start_game))
		navigation.add_child(_button("Автополигон", func() -> void: _change_scene(DRIVING_GROUND)))
	else:
		navigation.add_child(_button("Продолжить", _resume))
		navigation.add_child(_button("Карта", func() -> void: _page("Карта")))
		navigation.add_child(_button("Управление", func() -> void: _page("Управление")))
	navigation.add_child(_button("Настройки", func() -> void: _page("Настройки")))
	if not main_menu:
		navigation.add_child(_button("Выход в главное меню", func() -> void: _page("Главное меню")))

	var paper := PanelContainer.new()
	paper.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	paper.add_theme_stylebox_override("panel", Period.paper(Vector4(18, 18, 18, 18)))
	spread.add_child(paper)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	paper.add_child(scroll)
	_content = VBoxContainer.new()
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 10)
	scroll.add_child(_content)
	_heading = _label("", 31, INK)
	_content.add_child(_heading)


func _page(title: String) -> void:
	for page in _pages.values():
		page.hide()
	_heading.text = title
	if not _pages.has(title):
		var page := VBoxContainer.new()
		page.size_flags_vertical = Control.SIZE_EXPAND_FILL
		page.add_theme_constant_override("separation", 10)
		_content.add_child(page)
		_pages[title] = page
		match title:
			"Карта":
				_build_map(page)
			"Управление":
				_build_controls(page)
			"Настройки":
				_build_settings(page)
			"Главное меню":
				if not main_menu:
					page.add_child(_label("Текущая поездка завершится.", 19, INK))
					page.add_child(_button("Выйти в главное меню", func() -> void: _change_scene(MAIN)))
					page.add_child(_button("Назад", func() -> void: _page("Пауза")))
			_:
				page.add_child(_label("Esc — вернуться в игру", 19, INK))
	_pages[title].show()
	if title == "Карта":
		_refresh_map()
		_map.reset_view.call_deferred()


func _build_map(page: Control) -> void:
	_map = MapView.new()
	_map.name = "CityMap"
	_map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_map.custom_minimum_size.y = 176
	page.add_child(_map)
	_map.configure(_source, _world)
	_walk_legend = _label("", 16, INK)
	_walk_legend.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(_walk_legend)
	var tools := HBoxContainer.new()
	page.add_child(tools)
	var hint := _label("Колесо — масштаб · Перетаскивание — обзор", 16, INK)
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tools.add_child(hint)
	tools.add_child(_button("Вся карта", _map.reset_view))


func _refresh_map() -> void:
	var carrier := _visual.get_parent() as Node3D
	var map_position: Vector3 = _player.map_position() if carrier == _player else carrier.global_position
	_map.show_player(map_position, -(_visual.global_basis.z if carrier == _player else carrier.global_basis.z))
	_walk_legend.visible = petersburg_walk != null and petersburg_walk.started()
	if petersburg_walk:
		_map.set_walk_stops(petersburg_walk.map_stops())
	if _walk_legend.visible:
		var names := PackedStringArray()
		for index in petersburg_walk.sites.size():
			names.append("%d — %s" % [index + 1, petersburg_walk.sites[index].title])
		_walk_legend.text = "Прогулка: %s\nЗелёный кружок — место посещено" % " · ".join(names)


func _build_controls(page: Control) -> void:
	for row in [
		["Пешком", "WASD — движение · Shift — бег · Пробел — прыжок · F — вход и выход"],
		["Экипировка", "ЛКМ — атака · ПКМ — блок или прицел · R — перезарядка · Колесо — смена оружия"],
		["Ближний бой", "0 — кулаки · 1–3 — оружие из инвентаря · 4 — рапира · 5 — меч · 6 — шпага"],
		["Кулачный бой", "Наклоните камеру вниз, чтобы сменить высоту первого удара с лица на грудь или живот."],
		["Автомобиль", "W/S — газ и торможение / задний ход · A/D — поворот · Ctrl — тормоз · Пробел — ручник"],
		["Управление машиной", "I — двигатель · H — гудок · L — фары · P — стояночный тормоз · V — камера"],
		["Передачи и обслуживание", "M — ручной режим · Z/Q — передачи · U — обслуживание · G — толкать · F8 — телеметрия"],
		["Лошадь", "WASD — движение · Shift — галоп · Пробел — прыжок"],
		["Велосипед", "WASD — движение · Пробел — тормоз · H — звонок"],
		["Общие", "Мышь — камера · E — взаимодействие, посадка и выход · Esc — пауза"],
	]:
		page.add_child(_label(row[0], 20, Period.BURGUNDY))
		page.add_child(_label(row[1], 16, INK))


func _build_settings(page: Control) -> void:
	_feedback = _label("", 15, INK)
	_slider(page, "Общая громкость", 0.0, 1.0, _settings.volume, func(value: float) -> void:
		_settings.volume = value
		_save_settings())
	var labels := ["Музыка", "Окружающий мир", "Погода", "Транспорт", "Голоса", "Боевые эффекты", "Шаги", "Интерфейс"]
	for i in Preferences.MIX_BUSES.size():
		var bus: StringName = Preferences.MIX_BUSES[i]
		_slider(page, labels[i], 0.0, 1.0, _settings.audio_levels.get(bus, 1.0), func(value: float) -> void:
			_settings.audio_levels[bus] = value
			_save_settings())
	_audio_option(page, ["Кинотеатр", "Наушники", "Ночной режим", "Пользовательский"], _settings.dynamic_range,
			func(index: int) -> void:
				_settings.dynamic_range = index
				_save_settings())
	_slider(page, "Компрессия в пользовательском режиме", 0.0, 1.0, _settings.custom_compression, func(value: float) -> void:
		_settings.custom_compression = value
		_save_settings())
	_audio_option(page, ["Пространственное аудио — низкое", "Пространственное аудио — среднее", "Пространственное аудио — высокое"],
			_settings.spatial_quality, func(index: int) -> void:
				_settings.spatial_quality = index
				_save_settings())
	_audio_option(page, ["Custom · вручную", "Low", "Medium", "High", "Ultra", "GTX 1660 Ti — Optimized"], 0,
			func(index: int) -> void:
				if index > 0:
					_settings.use_preset(index - 1)
					_save_settings()
					_rebuild_graphics_settings.call_deferred())
	_audio_option(page, ["Нативное разрешение", "Билинейное масштабирование", "AMD FSR 1.0", "AMD FSR 2.2"],
			_settings.scaling_method, func(index: int) -> void:
				_settings.scaling_method = index
				_save_settings())
	_audio_option(page, ["Освещение — низкое", "Освещение — среднее", "Освещение — высокое", "Освещение — ультра"],
			_settings.lighting_quality, func(index: int) -> void:
				_settings.lighting_quality = index
				_save_settings())
	_audio_option(page, ["Тени — низкое", "Тени — среднее", "Тени — высокое", "Тени — ультра"],
			_settings.shadow_quality, func(index: int) -> void:
				_settings.shadow_quality = index
				_save_settings())
	_audio_option(page, ["Погода — низкое", "Погода — среднее", "Погода — высокое", "Погода — ультра"],
			_settings.weather_quality, func(index: int) -> void:
				_settings.weather_quality = index
				_save_settings())
	_audio_option(page, ["Текстуры — низкое", "Текстуры — среднее", "Текстуры — высокое", "Текстуры — ультра"],
			_settings.texture_quality, func(index: int) -> void:
				_settings.texture_quality = index
				_save_settings())
	_audio_option(page, ["Сглаживание выключено", "MSAA 2×", "MSAA 4×", "TAA (Forward+)"],
			_settings.antialiasing, func(index: int) -> void:
				_settings.antialiasing = index
				_save_settings())
	_audio_option(page, ["FPS без ограничения", "Лимит 30 FPS", "Лимит 45 FPS", "Лимит 60 FPS", "Лимит 90 FPS", "Лимит 120 FPS"],
			_settings.fps_limit, func(index: int) -> void:
				_settings.fps_limit = index
				_save_settings())
	_audio_option(page, ["Цель — 30 FPS", "Цель — 45 FPS", "Цель — 60 FPS", "Цель — 90 FPS", "Цель — 120 FPS"],
			_settings.resolution_target, func(index: int) -> void:
				_settings.resolution_target = index
				_save_settings())
	var adaptive := CheckButton.new()
	adaptive.text = "Динамическое разрешение"
	adaptive.button_pressed = _settings.dynamic_resolution
	adaptive.toggled.connect(func(enabled: bool) -> void:
		_settings.dynamic_resolution = enabled
		_save_settings())
	page.add_child(adaptive)
	_slider(page, "Минимум динамического разрешения", 0.5, 1.0, _settings.resolution_min, func(value: float) -> void:
		_settings.resolution_min = value
		_save_settings())
	_slider(page, "Резкость FSR", 0.0, 1.0, 1.0 - _settings.fsr_sharpness, func(value: float) -> void:
		_settings.fsr_sharpness = 1.0 - value
		_save_settings())
	_slider(page, "Масштаб 3D-рендера", 0.6, 1.0, _settings.render_scale, func(value: float) -> void:
		_settings.render_scale = value
		_save_settings())
	var detail := OptionButton.new()
	detail.name = "CityDetail"
	detail.add_theme_font_override("font", _font)
	detail.add_theme_font_size_override("font_size", 17)
	for option in ["Детализация города — низкая", "Детализация города — средняя", "Детализация города — высокая",
			"Детализация города — ультра"]:
		detail.add_item(option)
	detail.select(_settings.city_detail)
	detail.item_selected.connect(func(index: int) -> void:
		_settings.city_detail = index
		_save_settings())
	page.add_child(detail)
	_slider(page, "Дальность теней", 0.5, 1.0, _settings.shadow_distance, func(value: float) -> void:
		_settings.shadow_distance = value
		_save_settings())
	_slider(page, "Дальность города", 0.65, 1.0, _settings.view_distance, func(value: float) -> void:
		_settings.view_distance = value
		_save_settings())
	_slider(page, "Дальность мелкой растительности", 0.5, 1.0, _settings.vegetation_distance, func(value: float) -> void:
		_settings.vegetation_distance = value
		_save_settings())
	_slider(page, "Дальность полной анимации NPC, м", 12.0, 40.0, _settings.npc_simulation_distance, func(value: float) -> void:
		_settings.npc_simulation_distance = value
		_save_settings())
	_slider(page, "Детализация воды", 0.0, 1.0, _settings.water_detail, func(value: float) -> void:
		_settings.water_detail = value
		_save_settings())
	_slider(page, "Плотность тумана", 0.5, 1.0, _settings.fog_density, func(value: float) -> void:
		_settings.fog_density = value
		_save_settings())
	var reflections := CheckButton.new()
	reflections.text = "Экранные отражения (High / Ultra, Forward+)"
	reflections.button_pressed = _settings.reflections
	reflections.add_theme_font_override("font", _font)
	reflections.toggled.connect(func(enabled: bool) -> void:
		_settings.reflections = enabled
		_save_settings())
	page.add_child(reflections)
	var sync := CheckButton.new()
	sync.text = "Вертикальная синхронизация"
	sync.button_pressed = _settings.vsync
	sync.add_theme_font_override("font", _font)
	sync.add_theme_font_size_override("font_size", 17)
	for key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		sync.add_theme_color_override(key, INK)
	sync.toggled.connect(func(value: bool) -> void:
		_settings.vsync = value
		_save_settings())
	page.add_child(sync)
	_fps_option = CheckButton.new()
	_fps_option.name = "ShowFps"
	_fps_option.text = "Показывать счётчик FPS"
	_fps_option.button_pressed = _settings.show_fps
	_fps_option.add_theme_font_override("font", _font)
	_fps_option.add_theme_font_size_override("font_size", 17)
	for key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		_fps_option.add_theme_color_override(key, INK)
	_fps_option.toggled.connect(set_fps_visible)
	page.add_child(_fps_option)
	var effects := OptionButton.new()
	effects.add_theme_font_override("font", _font)
	effects.add_theme_font_size_override("font_size", 17)
	for option in ["Эффекты попаданий — выкл.", "Эффекты попаданий — минимум", "Эффекты попаданий — полные"]:
		effects.add_item(option)
	effects.select(_settings.contact_effects)
	effects.item_selected.connect(func(index: int) -> void:
		_settings.contact_effects = index
		_save_settings())
	page.add_child(effects)
	_slider(page, "Инерция камеры при ходьбе и беге", 0.0, 1.0, _settings.walk_camera, func(value: float) -> void:
		_settings.walk_camera = value
		_save_settings())
	var driving := OptionButton.new()
	driving.add_theme_font_override("font", _font)
	for option in ["Вождение — аркада", "Вождение — реализм", "Вождение — симуляция"]:
		driving.add_item(option)
	driving.select(_settings.driving_mode)
	driving.item_selected.connect(func(index: int) -> void:
		_settings.driving_mode = index
		_save_settings())
	page.add_child(driving)
	_slider(page, "Тряска автомобильной камеры", 0.0, 1.0, _settings.camera_shake, func(value: float) -> void:
		_settings.camera_shake = value
		_save_settings())
	page.add_child(_feedback)


func _rebuild_graphics_settings() -> void:
	var previous: Control = _pages.get("Настройки")
	if previous:
		_content.remove_child(previous)
		previous.queue_free()
		_pages.erase("Настройки")
	_page("Настройки")


func _audio_option(page: Control, options: Array[String], initial: int, change: Callable) -> void:
	var selector := OptionButton.new()
	selector.add_theme_font_override("font", _font)
	for option in options:
		selector.add_item(option)
	selector.select(initial)
	selector.item_selected.connect(change)
	page.add_child(selector)


func _slider(page: Control, caption: String, minimum: float, maximum: float, initial: float, change: Callable) -> void:
	var label := _label("%s — %d%%" % [caption, roundi(initial * 100)], 18, INK)
	page.add_child(label)
	var slider := HSlider.new()
	slider.min_value = minimum
	slider.max_value = maximum
	slider.step = 0.05
	slider.value = initial
	slider.value_changed.connect(func(value: float) -> void:
		label.text = "%s — %d%%" % [caption, roundi(value * 100)]
		change.call(value))
	page.add_child(slider)


func set_fps_visible(enabled: bool) -> void:
	_settings.show_fps = enabled
	if is_instance_valid(_fps_option):
		_fps_option.set_pressed_no_signal(enabled)
	_save_settings()


func _save_settings() -> void:
	_settings.apply(get_tree().root)
	var saved := _settings.save_values()
	if is_instance_valid(_feedback):
		_feedback.text = "" if saved == OK else "Не удалось сохранить настройки"


func _label(text: String, pixels: int, tint: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_override("font", _font)
	label.add_theme_font_size_override("font_size", pixels)
	label.add_theme_color_override("font_color", tint)
	return label


func _button(text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.custom_minimum_size.y = 36
	button.add_theme_font_override("font", _font)
	button.add_theme_font_size_override("font_size", 17)
	button.add_theme_color_override("font_color", Period.CREAM)
	button.add_theme_stylebox_override("normal", _style(Period.BURGUNDY_DARK, Period.BRASS, 8))
	button.add_theme_stylebox_override("hover", _style(Period.BURGUNDY, GOLD, 8))
	button.add_theme_stylebox_override("pressed", _style(Period.BURGUNDY_DARK.lightened(0.07), GOLD, 8))
	button.pressed.connect(func() -> void:
		GameAudio.instance.play_ui(&"stamp")
		action.call())
	return button


func _style(background: Color, border: Color, inset: int) -> StyleBoxFlat:
	return Period.framed(background, border, Vector4(inset, inset, inset, inset))
