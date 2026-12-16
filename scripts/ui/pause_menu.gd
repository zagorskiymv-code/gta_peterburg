extends CanvasLayer

const GameAudio = preload("res://scripts/audio/audio_manager.gd")

const Period = preload("res://scripts/ui/period_theme.gd")

const MapView = preload("res://scripts/ui/pause_city_map.gd")
const PetersburgWalk = preload("res://scripts/city/petersburg_walk.gd")
const Preferences = preload("res://scripts/ui/game_preferences.gd")
const GAME := "res://scenes/world/new_game.tscn"
const FREE_PLAY := "res://scenes/world/petersburg_district.tscn"
const CONTINUE := "res://scenes/world/continue_game.tscn"
const CityRecord = preload("res://scripts/city/city_record.gd")
const Wallet = preload("res://scripts/systems/wallet.gd")
const ISAAC := "res://scenes/world/isaac_1899.tscn"
const DRIVING_GROUND := "res://scenes/vehicles/driving_ground.tscn"
const MAIN := "res://scenes/ui/main_menu.tscn"
const GOLD := Period.BRASS_LIGHT
const Stories = preload("res://scripts/ui/stories.gd")
const INK := Stories.IVORY
var _panel: PanelContainer
var _intro: Tween
var _navigation: VBoxContainer
var _backup := {}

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
		var rain := AudioStreamPlayer.new()
		var event := GameAudio.instance.library.get_event(&"rain")
		rain.bus = event.category
		rain.stream = event.variants[0]
		rain.volume_db = -23
		add_child(rain)
		rain.tree_exiting.connect(func():
			rain.stop()
			rain.stream = null)
		rain.play()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_focus_first.call_deferred()
	else:
		_overlay.hide()


func _focus_first() -> void:
	for button in _overlay.find_children("*","Button",true,false):
		if button.is_visible_in_tree() and not button.disabled:
			button.grab_focus()
			break


func configure(world: Node3D, player: CharacterBody3D, plan: Node2D, preferences: Preferences) -> void:
	_world = world
	_player = player
	_visual = player.get_node("CharacterVisual")
	_source = plan
	_settings = preferences


func _input(event: InputEvent) -> void:
	if _leaving:
		get_viewport().set_input_as_handled()
		return
	if main_menu and event.is_pressed() and _intro and _intro.is_running():
		_intro.custom_step(3.)
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed(&"ui_cancel") and _panel.visible and main_menu:
		_panel.hide()
		get_viewport().set_input_as_handled()
		return
	if main_menu or not event.is_action_pressed(&"ui_cancel", false) or not is_instance_valid(_player):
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
	_focus_first()
	Stories.reveal(_overlay)


func _resume() -> void:
	GameAudio.instance.play_ui(&"paper")
	_is_open = false
	_overlay.hide()
	Input.mouse_mode = _prior_mouse
	get_tree().paused = false


func _start_game() -> void:
	if FileAccess.file_exists(Wallet.SAVE_PATH):
		_page("Новая игра")
	else:
		_change_scene(GAME)


func _change_scene(path: String) -> void:
	if _leaving:
		return
	_leaving = true
	var tree := get_tree()
	var cover := CanvasLayer.new()
	cover.layer = 125
	cover.process_mode = Node.PROCESS_MODE_ALWAYS
	tree.root.add_child(cover)
	var screen := ColorRect.new()
	screen.color = Color.BLACK
	cover.add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var art := preload("res://resources/quay.png")
	if path==CONTINUE:
		art = preload("res://screenshots/birmenburg_mouth.jpg")
	elif path==DRIVING_GROUND:
		art = preload("res://screenshots/birmenburg_arrival.jpg")
	Stories.backdrop(screen,art)
	var column := VBoxContainer.new()
	screen.add_child(column)
	column.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	column.position = Vector2(62,screen.size.y*.32)
	column.custom_minimum_size.x = 390
	Stories.logo(column,44)
	column.add_child(_label("",25,GOLD))
	var status := _label("Загрузка…",24,INK)
	column.add_child(status)
	column.add_child(_label("Esc  ·  Меню паузы и карта" if path in [GAME,CONTINUE,FREE_PLAY,ISAAC] else "Esc  ·  Главное меню",17,GOLD))
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var error := ResourceLoader.load_threaded_request(path,"PackedScene")
	_overlay.hide()
	column.modulate.a = .84
	cover.create_tween().tween_property(column,"modulate:a",1.,.16)
	while error==OK:
		var progress := []
		var state := ResourceLoader.load_threaded_get_status(path,progress)
		if state==ResourceLoader.THREAD_LOAD_LOADED:
			var scene := ResourceLoader.load_threaded_get(path) as PackedScene
			status.text = "Петербург" if path in [GAME,CONTINUE,FREE_PLAY,ISAAC] else ("Автополигон" if path==DRIVING_GROUND else "Главное меню")
			await tree.process_frame
			await tree.process_frame
			if scene==null:
				error = ERR_CANT_OPEN
				break
			if path==GAME:
				error = CityRecord.start_new_city()
				if error!=OK:
					break
			tree.paused = false
			error = tree.change_scene_to_packed(scene)
			if error==OK:
				var fade := cover.create_tween()
				fade.stop()
				fade.tween_property(screen,"modulate:a",0.,.35)
				fade.tween_callback(cover.queue_free)
				tree.scene_changed.connect(fade.play,CONNECT_ONE_SHOT)
				return
			break
		if state!=ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			error = ERR_CANT_OPEN
			break
		status.text = "Загрузка  ·  %d%%" % int(progress[0]*100)
		await tree.process_frame
	cover.queue_free()
	_overlay.show()
	tree.paused = not main_menu
	_leaving = false
	_page("Ошибка загрузки")


func _build_shell() -> void:
	get_window().title = "GANGSTABURG 1899: STORIES"
	_overlay = Control.new()
	_overlay.name = "MenuLayout"
	_overlay.theme = Stories.theme()
	add_child(_overlay)
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if main_menu:
		Stories.backdrop(_overlay)
	var shade := ColorRect.new()
	shade.color = Color("080d12cd") if not main_menu else Color("060b1019")
	_overlay.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var spread := HBoxContainer.new()
	_overlay.add_child(spread)
	spread.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	spread.offset_left = 45
	spread.offset_top = 30
	spread.offset_bottom = -30
	spread.offset_right = -40
	spread.add_theme_constant_override("separation",36)
	var navigation := VBoxContainer.new()
	_navigation = navigation
	navigation.alignment = BoxContainer.ALIGNMENT_CENTER
	navigation.custom_minimum_size.x = 365
	spread.add_child(navigation)
	Stories.logo(navigation,46)
	var spacer := Control.new()
	spacer.custom_minimum_size.y = 31
	navigation.add_child(spacer)
	if main_menu:
		var resume := _button("Продолжить сюжет",func(): _change_scene(CONTINUE))
		resume.disabled = not _valid_save()
		navigation.add_child(resume)
		navigation.add_child(_button("Начать сюжет", _start_game))
		navigation.add_child(_button("Свободная игра", func(): _change_scene(FREE_PLAY)))
		navigation.add_child(_button("Центр 1:1 · Исаакий и Невский",func(): _change_scene(ISAAC)))
		navigation.add_child(_button("Автополигон",func(): _change_scene(DRIVING_GROUND)))
	else:
		navigation.add_child(_button("Продолжить",_resume))
		navigation.add_child(_button("Карта",func(): _page("Карта")))
		if _world and _world.scene_file_path == FREE_PLAY:
			navigation.add_child(_button("Перейти в центр 1:1",func(): _change_scene(ISAAC)))
	for section in ["Загрузить игру","Настройки","Управление","Авторы" if main_menu else "Главное меню","Выход"]:
		navigation.add_child(_button(section,func(): _page(section)))
	_panel = PanelContainer.new()
	_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_panel.add_theme_stylebox_override("panel",Stories.panel(Color("10171bf5"),22))
	spread.add_child(_panel)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	_panel.add_child(scroll)
	_content = VBoxContainer.new()
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation",12)
	scroll.add_child(_content)
	_heading = _label("",30,GOLD)
	_content.add_child(_heading)
	_panel.hide()
	_panel.hidden.connect(func():
		_navigation.show()
		_focus_first.call_deferred())
	if main_menu:
		_intro = create_tween().set_parallel()
		for i in navigation.get_child_count():
			var item := navigation.get_child(i) as Control
			item.modulate.a = 0
			_intro.tween_property(item,"modulate:a",1.,.43).set_delay(i*.068)
		Stories.reveal(_overlay)
		GameAudio.instance.play_ui(&"paper")


func _valid_save() -> bool:
	var file := ConfigFile.new()
	if file.load(Wallet.SAVE_PATH)!=OK:
		return false
	var mission = file.get_value("campaign","current_mission","")
	if not mission is String or not file.get_value("campaign","story_chapter",1) is int:
		return false
	if mission.is_empty():
		return file.has_section("again_twenty_five") or file.has_section_key("campaign","story_chapter")
	return mission.is_valid_identifier() and ResourceLoader.exists("res://resources/missions/%s.tres" % mission)


func _page(title: String) -> void:
	_navigation.visible = title!="Карта"
	if title=="Пауза":
		_panel.hide()
		return
	_panel.show()
	for previous in _pages.values():
		previous.hide()
	_heading.text = title
	if title in ["Загрузить игру","Карта"] and _pages.has(title):
		_pages[title].queue_free()
		_pages.erase(title)
	if not _pages.has(title):
		var page := VBoxContainer.new()
		page.size_flags_vertical = Control.SIZE_EXPAND_FILL
		page.add_theme_constant_override("separation",10)
		_content.add_child(page)
		_pages[title] = page
		match title:
			"Карта":
				_build_map(page)
			"Управление":
				_build_controls(page)
			"Настройки":
				_build_settings(page)
			"Авторы":
				page.add_child(_label("GANGSTABURG 1899: STORIES\n\nРазработка  ·  zagorskiymv-code\nДвижок  ·  Godot Engine\nШрифт  ·  Old Standard\nИллюстрация набережной  ·  OpenAI ImageGen",20,INK))
			"Загрузить игру":
				if _valid_save():
					var file := ConfigFile.new()
					file.load(Wallet.SAVE_PATH)
					var date := Time.get_datetime_string_from_unix_time(FileAccess.get_modified_time(Wallet.SAVE_PATH),true)
					var mission := str(file.get_value("campaign","current_mission",""))
					if not mission.is_empty():
						page.add_child(_label(load("res://resources/missions/%s.tres" % mission).title,26,GOLD))
					page.add_child(_label("Городская хроника  ·  Глава %s\n%s UTC" % [file.get_value("campaign","story_chapter",1),date],20,INK))
					page.add_child(_button("Загрузить сохранение",func(): _change_scene(CONTINUE)))
				else:
					page.add_child(_label("Сохранение недоступно" if FileAccess.file_exists(Wallet.SAVE_PATH) else "Сохранений пока нет",20,INK))
			"Ошибка загрузки":
				page.add_child(_label("Не удалось открыть сцену или городскую хронику.",18,INK))
			_:
				var question := "Завершить игру?"
				if title=="Главное меню":
					question = "Завершить текущую поездку?"
				elif title=="Новая игра":
					question = "Начать заново? Текущая городская хроника будет заменена."
				page.add_child(_label(question,20,INK))
				page.add_child(_button("Подтвердить",func():
					if title=="Выход":
						get_tree().quit()
					else:
						_change_scene(GAME if title=="Новая игра" else MAIN)))
		page.add_child(_button("Назад",_panel.hide))
	var active: Control = _pages[title]
	active.show()
	(_content.get_parent() as ScrollContainer).scroll_vertical = 0
	for control in active.find_children("*","BaseButton",true,false):
		if control.is_visible_in_tree() and not control.disabled:
			control.grab_focus()
			break
	Stories.reveal(active)
	if title=="Карта":
		for node in _world.get_children():
			if node.has_method("_player_area"):
				_heading.text = "Карта   /   "+node._player_area()
		_refresh_map()
		_map.reset_view.call_deferred()
		GameAudio.instance.play_ui(&"paper")


func _build_map(page: Control) -> void:
	_map = MapView.new()
	_map.name = "CityMap"
	_map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_map.custom_minimum_size.y = 176
	page.add_child(_map)
	_map.configure(_source, _world)
	var atlas = _world if _world.has_method("map_directory") else _world.get_node_or_null("Capital1899")
	if atlas:
		var directory: Dictionary = atlas.map_directory()
		var query := LineEdit.new()
		query.placeholder_text = "Улица, дом или название · Enter"
		var result := _label("",16,INK)
		result.clip_text = true
		var row := HBoxContainer.new()
		query.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		result.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		page.add_child(row)
		row.add_child(query)
		row.add_child(result)
		query.text_submitted.connect(func(value: String): result.text = _map.search(value,directory))
	_walk_legend = _label("", 16, INK)
	_walk_legend.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(_walk_legend)
	var tools := HBoxContainer.new()
	page.add_child(tools)
	var hint := _label("Колесо — масштаб · Перетаскивание — обзор", 16, INK)
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tools.add_child(hint)
	tools.add_child(_button("К игроку",_map.center_player))
	if _world.has_method("map_features"):
		page.add_child(_label("▲  Вы здесь     ◆  Объект       © OpenStreetMap contributors · openstreetmap.org/copyright",15,GOLD))
	else:
		page.add_child(_label("▲  Вы здесь     ◆  Объект     ★  Цель     ┄  Тоннель     ●  Остановка прогулки",15,GOLD))
		if atlas:
			page.add_child(_label("© OpenStreetMap contributors · ODbL 1.0 · openstreetmap.org/copyright",14,GOLD))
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
		page.add_child(_label(row[0], 20, GOLD))
		page.add_child(_label(row[1], 16, INK))


func _build_settings(parent: Control) -> void:
	if _backup.is_empty():
		_backup = _snapshot(_settings)
	var tabs := HBoxContainer.new()
	parent.add_child(tabs)
	var groups := []
	for category in ["Звук","Графика","Игра"]:
		var group := VBoxContainer.new()
		group.add_theme_constant_override("separation",10)
		group.visible = groups.is_empty()
		parent.add_child(group)
		groups.append(group)
		tabs.add_child(_button(category,func():
			for entry in groups:
				entry.visible = entry==group
			Stories.reveal(group)))
	parent.add_child(_button("Отменить изменения",func(): _restore(_backup)))
	parent.add_child(_button("По умолчанию",func(): _restore(_snapshot(Preferences.new()))))
	var page: Control = groups[0]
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
	page = groups[1]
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
	page = groups[2]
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
	parent.add_child(_feedback)


func _snapshot(source: Preferences) -> Dictionary:
	var values := {}
	for prop in source.get_property_list():
		if prop.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
			values[prop.name] = source.get(prop.name)
	return values.duplicate(true)


func _restore(values: Dictionary) -> void:
	values = values.duplicate(true)
	for key in values:
		_settings.set(key,values[key])
	_save_settings()
	_rebuild_graphics_settings.call_deferred()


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
	var format := "%s — %.0f" if maximum>1 else "%s — %.0f%%"
	var factor := 1 if maximum>1 else 100
	var label := _label(format % [caption,initial*factor],18,INK)
	page.add_child(label)
	var slider := HSlider.new()
	slider.min_value = minimum
	slider.max_value = maximum
	slider.step = 0.05
	slider.value = initial
	slider.value_changed.connect(func(value: float) -> void:
		label.text = format % [caption,value*factor]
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
	if pixels>=20:
		label.add_theme_font_override("font", _font)
	label.add_theme_font_size_override("font_size", pixels)
	label.add_theme_color_override("font_color", tint)
	return label


func _button(text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.custom_minimum_size.y = 43
	button.add_theme_font_override("font", _font)
	button.add_theme_font_size_override("font_size",21)
	button.add_theme_stylebox_override("normal",Stories.panel(Color.TRANSPARENT,9))
	button.mouse_entered.connect(func():
		button.create_tween().tween_property(button,"modulate",GOLD,.13))
	button.mouse_exited.connect(func():
		button.create_tween().tween_property(button,"modulate",Color.WHITE,.13))
	button.pressed.connect(func() -> void:
		GameAudio.instance.play_ui(&"stamp")
		action.call())
	return button
