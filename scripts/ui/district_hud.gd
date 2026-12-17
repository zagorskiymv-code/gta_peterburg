extends CanvasLayer

const Period = preload("res://scripts/ui/period_theme.gd")

const Notifications = preload("res://scripts/ui/district_notifications.gd")
const Instrument = preload("res://scripts/ui/vehicle_instrument.gd")
const Atmosphere = preload("res://scripts/world/district_atmosphere.gd")
const Minimap = preload("res://scripts/ui/district_minimap.gd")
const Weapon = preload("res://scripts/items/weapon_definition.gd")
const FISTS_ICON = preload("res://resources/weapons/icons/fists.svg")

const PARCHMENT := Period.CREAM
const GOLD := Period.BRASS
const INK := Period.INK
const INTRO_HINT := "WASD — ходьба · Shift — бег · Пробел — прыжок"
const AREAS := [
	[Rect2(23,-640,32,55), "Летний сад"],
	[Rect2(-13,-638,20,45), "Марсово поле"],
	[Rect2(35,-553,29,30), "Инженерный замок"],
	[Rect2(-186,-805,69,34), "Кронверк · Артиллерийский остров"],
	[Rect2(-44,-776,43,27), "Троицкая площадь"],
	[Rect2(-6,-740,22,17), "Домик Петра I"],
	[Rect2(-525,-850,705,145), "Петербургская сторона"],
	[Rect2(-333,-690,84,150), "Стрелка Васильевского острова"],
	[Rect2(-180,-615,130,121), "Дворцовая площадь"],
	[Rect2(-244,-553,65,58), "Адмиралтейство и Александровский сад"],
	[Rect2(-339,-490,73,53), "Сенатская площадь"],
	[Rect2(-314,-439,85,101), "Исаакиевская площадь"],
	[Rect2(91,-426,28,23), "Аничков мост"],
	[Rect2(-74,-439,53,49), "Казанский собор"],
	[Rect2(3,-421,64,45), "Гостиный двор"],
	[Rect2(152,-370,28,16.5), "Николаевский вокзал"],
	[Rect2(150,-387,49,46), "Знаменская площадь"],
	[Rect2(12,-511,13,35), "Михайловская площадь"],
	[Rect2(-410,-359,249,69), "Коломна"],
	[Rect2(-410,-644,230,285), "Адмиралтейская часть"],
	[Rect2(-180,-670,387,380), "Литейная часть"],
	[Rect2(521,-33,64,12), "Бирменбургский тоннель"],
	[Rect2(585,-224,180,107), "Бирменбург · Литейный двор"],
	[Rect2(765,-224,181,110), "Бирменбург · Товарная станция"],
	[Rect2(765,-114,75,268), "Бирменбург · Пристань на Ижоре"],
	[Rect2(840,-114,106,268), "Бирменбург · Рабочая слобода"],
	[Rect2(585,63,180,91), "Бирменбург · Складской посад"],
	[Rect2(62,140,192,99), "Обводный канал"],
	[Rect2(62,239,192,63), "Привокзальная площадь"],
	[Rect2(325,-270,90,64), "Липки"],
	[Rect2(391,146,91,60), "Горки"],
	[Rect2(202,-290,68,176), "Охтинская окраина"],
	[Rect2(270,-290,251,176), "Северный тракт"],
	[Rect2(521,-234,64,201), "Северный тракт"],
	[Rect2(62,90,28,50), "Обводный район"],
	[Rect2(254,78,331,164), "Торговый тракт"],
	[Rect2(201, -90, 384, 126), "Восточный пригород"],
	[Rect2(585, -117, 180, 88), "Бирменбург · Завод"],
	[Rect2(585, -29, 180, 92), "Бирменбург"],
	[Rect2(90, -290, 112, 113), "Кирпичная слобода"],
	[Rect2(90, -81, 110, 152), "Восточный берег"],
	[Rect2(-70, -281, 21, 24), "Конюшенный двор"],
	[Rect2(-82, -249, 32, 17), "Конюшенный переулок"],
	[Rect2(-63, -234, 27, 19), "Торговые ряды"],
	[Rect2(-36, -266, 107, 74), "Торговый посад"],
	[Rect2(4, 89, 60, 58), "Новая Голландия"],
	[Rect2(-83, -174, 71, 73), "Купеческие ряды"],
	[Rect2(40, -90, 32, 179), "Набережная канала"],
	[Rect2(-45, -190, 82, 38), "Мещанская часть"],
	[Rect2(-23, -152, 54, 177), "Садовая улица"],
	[Rect2(-90, 25, 180, 64), "Южные кварталы"],
]

@onready var _layout: Control = $Layout
var _player: CharacterBody3D
var _driving: Node
var _riding: Node
var _minimap: Minimap
var _instrument: Instrument
var _telemetry: Label
var _mission_card: PanelContainer
var _mission_title: Label
var _mission_goal: Label
var _health: ProgressBar
var _health_value: Label
var _weapon_icon: TextureRect
var _weapon_name: Label
var _weapon_slot: Label
var _ammo: Label
var _reticle: Label
var _wallet: Label
var _time_label: Label
var _hint: Label
var _hint_card: PanelContainer
var _notices: Notifications
var _paint := Period.typeface()
var _capital: Node
var _expansion_areas: Array = []
var _hare_shore := PackedVector2Array()
var _delta_shores: Array = []
var _delta_spans: Array = []
var _street_sections: Array = []
var _area_announced_at: Dictionary[String, float] = {}
var _clock := 0.0
var _hint_fade: Tween
var _health_fade: Tween
var _shown_area := ""
var _hint_target := ""
var _area_candidate := ""
var _candidate_time := 0.0
var _intro_left := 8.0
var _sample_time := 0.0
var _was_dead := false


func configure(player: CharacterBody3D, driving: Node, riding: Node, atmosphere: Atmosphere) -> void:
	_player = player
	_driving = driving
	_riding = riding
	_capital = get_parent().get_node_or_null("Capital1899")
	_hare_shore.clear()
	var survey: Dictionary = preload("res://scripts/world/capital1899/plan.json").data
	for p in survey.hare:
		_hare_shore.append(Vector2(p[0],p[1]))
	_expansion_areas.clear()
	for site in survey.expansion_areas:
		var points := PackedVector2Array()
		for p in site[1]:
			points.append(Vector2(p[0],p[1]))
		_expansion_areas.append([site[0],points])
	for estate in survey.estate_shores:
		if estate[0] == "vasily":
			var points := PackedVector2Array()
			for p in estate[1]:
				points.append(Vector2(p[0],p[1]))
			_expansion_areas.append(["Васильевский остров",points])
	_delta_shores.clear()
	for site in survey.islet_banks:
		var shore := PackedVector2Array()
		for p in site[1]:
			shore.append(Vector2(p[0],p[1]))
		_delta_shores.append([site[0],shore])
	_delta_spans.clear()
	for link in survey.north_links:
		_delta_spans.append([Vector2(link[1],link[2]),Vector2(link[3],link[4]),link[5]*.5,link[0]])

	_street_sections.clear()
	for i in survey.garden_spans.size():
		var span: Array = survey.garden_spans[i]
		var name := "1-й Инженерный мост" if i == 0 else "Пантелеймоновский мост"
		_street_sections.append([Vector2(span[0],span[1]),Vector2(span[2],span[3]),4.8,name,name])
	for section in survey.street_names:
		var points: Array = section[2]
		for i in range(1,points.size()):
			var a := Vector2(points[i-1][0],points[i-1][1])
			var b := Vector2(points[i][0],points[i][1])
			_street_sections.append([a,b,section[1],section[0],section[3] if section.size()>3 else section[0]])

	var health_card := _card(Period.DARK, Period.BRASS, Vector4(12, 9, 12, 10))
	health_card.name = "Health"
	_layout.add_child(health_card)
	_pin(health_card, Vector2(1, 0), Vector2(218, 61), Vector2(22, 21))
	var stack := VBoxContainer.new()
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_theme_constant_override("separation", 5)
	health_card.add_child(stack)
	var health_row := HBoxContainer.new()
	health_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(health_row)
	var health_title := _label("Здоровье", 16, PARCHMENT)
	health_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	health_row.add_child(health_title)
	_health_value = _label("", 16, PARCHMENT)
	_health_value.name = "HealthValue"
	health_row.add_child(_health_value)
	_health = ProgressBar.new()
	_health.name = "HealthBar"
	_health.show_percentage = false
	_health.max_value = player.health.get_max_health()
	_health.value = player.health.get_current_health()
	_health.custom_minimum_size = Vector2(0, 10)
	_health.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_health.add_theme_stylebox_override("background", _style(Period.BURGUNDY_DARK, Period.BRASS, Vector4.ZERO))
	_health.add_theme_stylebox_override("fill", _style(Period.BURGUNDY.lightened(0.12), Period.BRASS_LIGHT, Vector4.ZERO))
	stack.add_child(_health)
	_update_health(player.health.get_current_health(), player.health.get_max_health())
	player.health.health_changed.connect(_update_health)
	var wallet_card := _card(Period.DARK, Period.BRASS, Vector4(12, 5, 12, 5))
	wallet_card.name = "Wallet"
	_layout.add_child(wallet_card)
	_pin(wallet_card, Vector2(1, 0), Vector2(128, 33), Vector2(22, 87))
	wallet_card.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	var wallet_row := HBoxContainer.new()
	wallet_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wallet_row.add_theme_constant_override("separation", 8)
	wallet_card.add_child(wallet_row)
	_time_label = _label("", 16, PARCHMENT)
	_time_label.name = "Time"
	_time_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	wallet_row.add_child(_time_label)
	_wallet = _label("0 руб.", 16, Period.BRASS_LIGHT)
	_wallet.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_wallet.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	wallet_row.add_child(_wallet)
	atmosphere.minute_changed.connect(_update_game_clock)
	_update_game_clock(atmosphere.minute_of_day())
	_build_equipment_card()
	player.equipment.equipped_changed.connect(_update_equipment)
	player.equipment.ammunition_changed.connect(_update_ammo)
	player.firearm.status_changed.connect(_update_ammo)
	_update_equipment(player.equipment.equipped, player.equipment.active_slot)

	_notices = Notifications.new()
	_notices.name = "Notifications"
	_layout.add_child(_notices)
	_notices.configure(_paint)

	_hint_card = PanelContainer.new()
	_hint_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint_card.add_theme_stylebox_override("panel", Period.paper(Vector4(12, 8, 12, 8)))
	_hint_card.name = "ControlsHint"
	_layout.add_child(_hint_card)
	_pin(_hint_card, Vector2(0, 1), Vector2(405, 38), Vector2(22, 23))
	_hint = _label("", 15, INK)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint_card.add_child(_hint)
	_hint_card.modulate.a = 0.0
	_hint_card.hide()

	_minimap = Minimap.new()
	_minimap.name = "Minimap"
	_layout.add_child(_minimap)
	_minimap.configure(get_parent(), player, _paint)
	_instrument = Instrument.new()
	_instrument.name = "VehicleInstrument"
	_instrument.dial_font = _paint
	_instrument.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_instrument.hide()
	_instrument.resized.connect(_instrument.queue_redraw)
	_layout.add_child(_instrument)
	_telemetry = _label("", 15, PARCHMENT)
	_telemetry.add_theme_color_override("font_outline_color", Color.BLACK)
	_telemetry.add_theme_constant_override("outline_size", 6)
	_telemetry.position = Vector2(20, 120)
	_telemetry.hide()
	_layout.add_child(_telemetry)
	_mission_card = _card(Period.DARK, Period.BRASS, Vector4(13, 9, 13, 10))
	_mission_card.name = "MissionStatus"
	_layout.add_child(_mission_card)
	var mission_lines := VBoxContainer.new()
	mission_lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mission_card.add_child(mission_lines)
	_mission_title = _label("", 17, Period.BRASS_LIGHT)
	_mission_goal = _label("", 15, Period.CREAM)
	_mission_goal.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mission_lines.add_child(_mission_title)
	mission_lines.add_child(_mission_goal)
	_mission_card.hide()
	_layout.resized.connect(_fit)
	_fit()
	_layout.modulate.a = 0.0
	create_tween().tween_property(_layout, "modulate:a", 1.0, 0.38)
	_show_area(_player_area())


func _process(delta: float) -> void:
	if not is_instance_valid(_player):
		return
	_reticle.visible = _player.firearm.is_aiming and _player.firearm.aim > 0.15 \
			and _player.equipment.selection_enabled() and not _player.is_dead and not _player.uses_rifle_sights()
	var vehicle = _driving.current_vehicle()
	if is_instance_valid(vehicle) and not _player.is_dead:
		_instrument.show()
		_instrument.show_speed(vehicle.display_name, vehicle.road_speed_kmh, delta, vehicle.top_speed_kmh)
		_instrument.show_condition(vehicle.engine.gear, vehicle.engine.fuel / vehicle.profile.tank_litres,
				vehicle.damage.engine, vehicle.engine.running, vehicle.handbrake_engaged())
		_telemetry.visible = _driving.telemetry
		if _telemetry.visible:
			_telemetry.text = _driving.telemetry_text()
	elif _instrument.visible:
		_telemetry.hide()
		_instrument.hide()
		_instrument.clear_reading()
	_clock += delta
	_intro_left = maxf(0.0, _intro_left - delta)
	_sample_time += delta
	if _sample_time < 0.10:
		return
	var elapsed := _sample_time
	_sample_time = 0.0
	var dead: bool = _player.is_dead
	if dead != _was_dead:
		_was_dead = dead
		if dead:
			_notices.hide()
		_minimap.visible = not dead
	if dead:
		_show_hint("")
		return

	if _player.equipment.is_unarmed() or _player.melee.fencing:
		var combat = _player.melee
		_ammo.visible = combat.guarding or combat.guard_energy < 1.0
		if _ammo.visible:
			_ammo.text = "Блок сбит" if combat.exhausted else "Защита %d%%" % roundi(combat.guard_energy * 100)
	var area := _player_area()
	if area != _area_candidate:
		_area_candidate = area
		_candidate_time = 0.0
	else:
		_candidate_time += elapsed
	if area != _shown_area and _candidate_time >= 0.65:
		_show_area(area)

	var hint: String = _driving.hud_hint if not _driving.hud_hint.is_empty() else _riding.hud_hint
	if hint.is_empty() and _intro_left > 0.0 and not is_instance_valid(vehicle):
		hint = INTRO_HINT
	_show_hint(hint)


func _update_health(current: int, maximum: int) -> void:
	_health_value.text = "%d/%d" % [current, maximum]
	_health.max_value = maximum
	if _health_fade:
		_health_fade.kill()
	if not is_equal_approx(_health.value, float(current)):
		_health_fade = create_tween()
		_health_fade.tween_property(_health, "value", float(current), 0.30)


func _build_equipment_card() -> void:
	var card := _card(Period.DARK, Period.BRASS, Vector4(10, 5, 12, 5))
	card.name = "Equipment"
	_layout.add_child(card)
	_pin(card, Vector2(1, 0), Vector2(270, 61), Vector2(22, 126))
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 10)
	card.add_child(row)
	_weapon_icon = TextureRect.new()
	_weapon_icon.name = "WeaponIcon"
	_weapon_icon.custom_minimum_size = Vector2(35, 35)
	_weapon_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_weapon_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_weapon_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_weapon_icon)
	var stack := VBoxContainer.new()
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stack.alignment = BoxContainer.ALIGNMENT_CENTER
	stack.add_theme_constant_override("separation", 0)
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(stack)
	_weapon_name = _label("", 17, PARCHMENT)
	_weapon_name.name = "WeaponName"
	_weapon_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_weapon_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	stack.add_child(_weapon_name)
	_ammo = _label("", 15, Period.BRASS_LIGHT)
	_ammo.name = "Ammunition"
	stack.add_child(_ammo)
	_reticle = _label("+", 23, PARCHMENT)
	_reticle.name = "AimReticle"
	_reticle.add_theme_color_override("font_outline_color", Color("#35251c"))
	_reticle.add_theme_constant_override("outline_size", 4)
	_reticle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_reticle.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_reticle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layout.add_child(_reticle)
	_reticle.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_reticle.offset_left = -16.0
	_reticle.offset_top = -16.0
	_reticle.offset_right = 16.0
	_reticle.offset_bottom = 16.0
	_reticle.hide()
	_weapon_slot = _label("", 16, Period.BRASS_LIGHT)
	_weapon_slot.name = "WeaponSlot"
	row.add_child(_weapon_slot)


func _update_equipment(definition: Weapon, slot: int) -> void:
	_weapon_icon.texture = definition.icon if definition else FISTS_ICON
	_weapon_name.text = definition.display_name if definition else "Кулаки"
	_weapon_slot.text = str(slot)
	match slot:
		Weapon.Slot.RIFLE: _reticle.text = "·"
		Weapon.Slot.KNIFE: _reticle.text = "×"
		_: _reticle.text = "+"
	_update_ammo()


func _update_ammo() -> void:
	var definition: Weapon = _player.equipment.equipped
	_ammo.visible = definition != null and definition.is_firearm()
	if _ammo.visible:
		var count: Vector2i = _player.inventory.ammo_for(definition)
		var status := "Перезарядка · " if _player.firearm.reload_remaining > 0.0 else ""
		_ammo.text = "%s%d / %d" % [status, count.x, count.y]


func _update_game_clock(minute: int) -> void:
	@warning_ignore("integer_division")
	var hours := minute / 60
	_time_label.text = "%02d:%02d" % [hours, minute % 60]


func _player_area() -> String:
	if not _player.interior_location.is_empty():
		return _player.interior_location
	var pos := _player.global_position
	if _capital and pos.z < -290:
		var address: String = _capital.address_at(Vector2(pos.x,pos.z))
		if address:
			return address
	return _area_at(pos)


func _area_at(world: Vector3) -> String:
	var point := Vector2(world.x, world.z)
	if point.distance_to(Vector2(-269,-333))<11:
		return "Синий мост · Мойка"
	if point.y < -645:
		for span in _delta_spans:
			if point.distance_to(Geometry2D.get_closest_point_to_segment(point,span[0],span[1])) < span[2]:
				return span[3]
		for site in _delta_shores:
			if Geometry2D.is_point_in_polygon(point,site[1]):
				return site[0]
	if point.y < -550:
		for span in [[Vector2(-259,-597),Vector2(-231,-581),"Дворцовый мост"],
				[Vector2(-19,-652),Vector2(-34,-722),"Троицкий мост"]]:
			if point.distance_to(Geometry2D.get_closest_point_to_segment(point,span[0],span[1])) < 6:
				return span[2]
		if not _hare_shore.is_empty() and Geometry2D.is_point_in_polygon(point,_hare_shore):
			return "Заячий остров · Петропавловская крепость"
	if point.distance_to(Geometry2D.get_closest_point_to_segment(point,Vector2(-304,-443),Vector2(-420,-506)))<11:
		return "Николаевский мост"
	if Rect2(-48,-642,6,12).has_point(point):
		return "Эрмитажный мост"
	if absf(point.x+45.4)<2.2 and absf(point.y+587.22+(point.x+45.4)*.3724)<5.6:
		return "Зимний мост"
	if Rect2(-193, -476, 32, 15).has_point(point):
		return "Невский проспект · Адмиралтейство"
	if Rect2(90,-177,112,96).has_point(point):
		return "Торговые дворы"
	if point.x >= -209 and point.x < 162 and absf(point.y+487-(point.x+208)*.23077)<9:
		# A diagonal bridge: follow the banks, not just the X coordinate.
		var moika := Geometry2D.get_closest_point_to_segment(point,Vector2(-54,-478),Vector2(-95,-456))
		var bend := Geometry2D.get_closest_point_to_segment(point,Vector2(-95,-456),Vector2(-135,-407))
		if minf(point.distance_to(moika),point.distance_to(bend)) < 6:
			return "Полицейский мост"
		if absf(point.x+12)<5:
			return "Казанский мост"
		return "Аничков мост" if absf(point.x-104)<13 else "Невский проспект"
	if Rect2(-70,-350,34,21).has_point(point):
		return "Сенная площадь"
	if point.y < -325 or (point.y <= -290 and (point.x > 222 or point.x < -370)):
		for section in _street_sections:
			var start: Vector2 = section[0]
			var end: Vector2 = section[1]
			var closest := Geometry2D.get_closest_point_to_segment(point,start,end)
			if point.distance_squared_to(closest) < section[2]*section[2]:
				# The two numbered sides of a single V.O. street have
				# separate addresses. Face north: Cadet Line is on the right.
				return section[4] if (end-start).cross(point-start)>0 else section[3]
	if point.y <= -290 and (point.x < -333 or point.x > 222):
		for area in _expansion_areas:
			if Geometry2D.is_point_in_polygon(point,area[1]):
				return area[0]
	if point.x >= 162 and point.x <= 207 and point.y < -290 and (absf(point.y+400-(point.x-162))<12 or (point.x>188 and point.y>-373)):
		return "Невский проспект"
	if point.x < -215 and point.y > -290:
		return "Коломна"
	if point.x < -90 and point.y < -191 and point.y > -290:
		return "Переправа в Коломну"
	for area in AREAS:
		if area[0].has_point(point):
			return area[1]
	return "Литейная часть" if point.y < -95 and point.x > 30 else "Петербург"


func _show_area(area: String) -> void:
	_shown_area = area
	_notices.discard_pending_area()
	if _clock - _area_announced_at.get(area, -100.0) >= 20.0:
		_area_announced_at[area] = _clock
		_notices.post_area(area)


func set_city_wallet(formatted: String) -> void:
	_wallet.text = formatted


func set_wallet_balance(rubles: int) -> void:
	_wallet.text = "%d руб." % rubles


func set_mission_status(title: String, goal: String) -> void:
	_mission_title.text = title
	_mission_goal.text = goal
	_mission_card.visible = not title.is_empty()


func post_message(title: String, short_text: String, seconds: float = 3.0) -> void:
	_notices.post_message(title, short_text, seconds)

func _show_hint(text: String) -> void:
	if _hint_target == text:
		return
	_hint_target = text
	if _hint_fade:
		_hint_fade.kill()
	if not text.is_empty():
		_hint.text = text
		_hint_card.show()
	_hint_fade = create_tween()
	_hint_fade.tween_property(_hint_card, "modulate:a", 0.0 if text.is_empty() else 1.0, 0.24)
	if text.is_empty():
		_hint_fade.tween_callback(_hint_card.hide)


func _fit() -> void:
	var narrow := _layout.size.x < 760.0
	_pin(_mission_card, Vector2.ZERO, Vector2(246 if narrow else 290, 60), Vector2(18, 55))
	var notice_width := minf(420.0, _layout.size.x - 32.0)
	_pin(_notices, Vector2(0.5, 0.0), Vector2(notice_width, 55), Vector2(0, 183 if narrow else 27))
	_pin(_hint_card, Vector2(0, 1), Vector2(minf(440.0, maxf(200.0, _layout.size.x - 36.0)), 38),
			Vector2(18, 228 if narrow else 240))
	_pin(_instrument, Vector2.ONE, Vector2(162, 217), Vector2(18, 23))
	_pin(_minimap, Vector2(0, 1), Vector2(164, 164) if narrow else Vector2(198, 198), Vector2(18, 23))


func _pin(control: Control, anchor: Vector2, extent: Vector2, gap: Vector2) -> void:
	control.anchor_left = anchor.x
	control.anchor_right = anchor.x
	control.anchor_top = anchor.y
	control.anchor_bottom = anchor.y
	control.offset_left = gap.x * (1.0 - 2.0 * anchor.x) - extent.x * anchor.x
	control.offset_top = -extent.y - gap.y if anchor.y > 0 else gap.y
	control.offset_right = control.offset_left + extent.x
	control.offset_bottom = control.offset_top + extent.y
	control.grow_vertical = Control.GROW_DIRECTION_BEGIN if anchor.y > 0 else Control.GROW_DIRECTION_END


func _label(content: String, pixels: int, tint: Color) -> Label:
	var label := Label.new()
	label.text = content
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", _paint)
	label.add_theme_font_size_override("font_size", pixels)
	label.add_theme_color_override("font_color", tint)
	return label


func _card(background: Color, line: Color, margins: Vector4) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", _style(background, line, margins))
	return panel


func _style(background: Color, line: Color, margins: Vector4) -> StyleBoxFlat:
	return Period.framed(background, line, margins)
