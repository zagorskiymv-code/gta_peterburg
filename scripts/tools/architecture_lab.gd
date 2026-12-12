extends CanvasLayer
## F10 in the architecture-lab scene. Visit the REAL game's registered houses and plots.
const Registry = preload("res://scripts/world/city_building_registry.gd")
const Overlay = preload("res://scripts/tools/architecture_lab_overlay.gd")
enum View { STREET, YARD, PLAN, DISTANT }
const VIEWS := ["Уличный фасад", "Дворовый фасад", "План сверху", "Дальний фасад / HLOD"]

var _world: Node3D
var _registry: Registry
var _ids: Array[StringName]
var _houses := {}
var _blocks := {}
var _courts := {}
var _configurations := {}
var _stats: Label
var _readout: Label
var _picker: OptionButton
var _view: OptionButton
var _layers: OptionButton
var _rows: VBoxContainer
var _overlay: Overlay
var _camera: Camera3D
var _playing_camera: Camera3D
var _focus: Node3D
var _yard := {}
var _whole_block := false
var _elapsed := 0.0
var _frame_ms := PackedFloat32Array()

func _ready() -> void:
	hide()
	_setup.call_deferred()

func _setup() -> void:
	layer = 12
	_world = get_parent()
	_registry = _world.get_node("CityBuildingRegistry")
	_ids = _registry.building_ids()
	for house: Node3D in get_tree().get_nodes_in_group(Registry.GROUP):
		if not _world.is_ancestor_of(house): continue
		var record = house.get_meta(&"city_building")
		_houses[record.id] = house
		var config := String(house.get_meta(&"ap4_configuration",""))
		if config != "":
			if not _configurations.has(config): _configurations[config] = []
			_configurations[config].append(record.id)
	for block: Node3D in get_tree().get_nodes_in_group(&"ap4_city_block"):
		if not _world.is_ancestor_of(block): continue
		_blocks[String(_world.get_path_to(block))] = block
		for court: Dictionary in block.get_meta(&"ap4_courts",[]):
			_courts[String(court.id)] = {"node":block,"court":court}
	_playing_camera = get_viewport().get_camera_3d()
	_camera = Camera3D.new(); _camera.name = "SurveyCamera"; _camera.far = 1050; _camera.near = 0.08
	_world.add_child(_camera)
	_overlay = Overlay.new(); _overlay.name = "SurveyOverlay"; _world.add_child(_overlay)
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	panel.offset_left = 12; panel.offset_right = 360; panel.offset_top = 14; panel.offset_bottom = -14
	add_child(panel)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	_rows = VBoxContainer.new(); _rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL; scroll.add_child(_rows)
	_label("АРХИТЕКТУРНАЯ ЛАБОРАТОРИЯ  ·  F10")
	var mode := _choice("Выбор", ["Адрес","Конфигурация фасада","Квартал","Двор и его назначение"])
	_picker = _choice("Объект / профиль", [])
	mode.item_selected.connect(_fill)
	_picker.item_selected.connect(func(_i: int) -> void: _select())
	_view = _choice("Камера",VIEWS)
	_view.item_selected.connect(func(_i: int) -> void: _position_camera())
	_layers = _choice("Показать поверх сцены",Overlay.LABELS)
	_layers.item_selected.connect(func(_i: int) -> void: _redraw())
	_readout = _label("")
	var visit := Button.new(); visit.text = "Перейти ко входу пешком"
	visit.pressed.connect(func() -> void:
		if _focus and _focus.has_meta(&"city_building"): _visit(_ids.find(_focus.get_meta(&"city_building").id)))
	_rows.add_child(visit)
	var profiles := _choice("Дальность и детализация", ["Low","Medium","High","Ultra"])
	profiles.select(_world.get_node("CityRenderChunks").profile)
	profiles.item_selected.connect(func(index: int) -> void:
		_world.get_node("CityRenderChunks").set_profile(index)
		_world.get_node("Lighting").set_render_profile(index)
		_position_camera())
	_label("Время суток"); var time := HSlider.new()
	time.min_value=0; time.max_value=23.99; time.step=0.05; time.value=_world.get_node("Lighting").hour
	time.value_changed.connect(func(hour: float) -> void: _world.get_node("Lighting").restore_city_time(roundi(hour*60)))
	_rows.add_child(time)
	var weather := _choice("Погода", ["Ясно","Пасмурно","Дождь","Туман"])
	weather.item_selected.connect(func(index: int) -> void:
		var lighting := _world.get_node("Lighting")
		lighting.weather = index; lighting._weather_elapsed = 0.0)
	_stats = _label("")
	_fill(0)

func _label(title: String) -> Label:
	var l := Label.new(); l.text = title; l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_rows.add_child(l); return l

func _choice(title: String, names: Array) -> OptionButton:
	_label(title)
	var button := OptionButton.new(); button.fit_to_longest_item = false; button.clip_text = true
	for item in names: button.add_item(item)
	_rows.add_child(button); return button

func _add(text: String, data: Dictionary) -> void:
	_picker.add_item(text)
	_picker.set_item_metadata(_picker.item_count-1,data)
	_picker.set_item_tooltip(_picker.item_count-1,text)

func _fill(mode: int) -> void:
	_picker.clear()
	match mode:
		0:
			for id in _ids: _add(_registry.find_building(id).title,{"house":id})
		1:
			var profiles = load("res://scripts/world/facade_composition.gd")
			for profile: Dictionary in profiles.all():
				var id := String(profile.id)
				var instances: Array = _configurations.get(id,[])
				if instances.is_empty(): _add("%s · нет в городе" % id,{"missing":id})
				else: _add("%s · %s · ×%d" % [profile.family,id,instances.size()],{"house":instances[0]})
		2:
			var paths := _blocks.keys(); paths.sort()
			for path: String in paths: _add(path.get_file(),{"block":path})
		3:
			var ids := _courts.keys(); ids.sort()
			for id: String in ids:
				_add("%s · %s" % [_courts[id].court.archetype,id],{"yard":id})
	if _picker.item_count > 0: _picker.select(0)
	_select()

func _select() -> void:
	_yard.clear(); _focus = null; _whole_block = false
	if _picker.selected >= 0:
		var data: Dictionary = _picker.get_item_metadata(_picker.selected)
		if data.has("house"): _focus = _houses.get(data.house)
		elif data.has("block"):
			_focus = _blocks[data.block]; _whole_block = true
			var list: Array = _focus.get_meta(&"ap4_courts",[])
			if not list.is_empty(): _yard = list[0].duplicate()
		elif data.has("yard"): _focus = _courts[data.yard].node; _yard = _courts[data.yard].court.duplicate()
	if not _focus:
		_readout.text="Нет экземпляра этого типа в текущей игровой сцене."
		return
	if _focus.has_meta(&"city_building"):
		var r = _focus.get_meta(&"city_building")
		_readout.text="%s\n%s · %d эт. · %s" % [r.id,r.purpose,r.floors,r.architectural_style]
	else:
		_readout.text="%s\n%s" % [_world.get_path_to(_focus), _yard.get("archetype","")]
	_position_camera()
	_redraw()

func _redraw() -> void:
	if visible: _overlay.draw(_world,_layers.selected,_focus)

func _position_camera() -> void:
	if not visible or not _focus: return
	var shape := PackedVector2Array()
	var edges = []
	var height := 8.0
	if _focus.has_meta(&"city_building"):
		var r = _focus.get_meta(&"city_building")
		shape = Overlay._world_poly(_focus,r.footprint); height=r.dimensions.y
		var key := &"ap4_court_edges" if _view.selected==View.YARD else &"ap4_street_edges"
		edges = _focus.get_meta(key,[])
	elif _whole_block and _view.selected==View.PLAN and _focus.has_meta(&"ap4_parcel"):
		shape=_focus.get_meta(&"ap4_parcel")
	elif not _yard.is_empty(): shape = _yard.polygon
	if shape.size()<3: return
	var c := Vector2.ZERO; var bounds := Rect2(shape[0],Vector2.ZERO)
	for v in shape: c+=v; bounds=bounds.expand(v)
	c/=shape.size()
	var eye: Vector3
	var aim := Vector3(c.x,1.3,c.y)
	_camera.projection=Camera3D.PROJECTION_PERSPECTIVE
	if _view.selected==View.PLAN:
		_camera.projection=Camera3D.PROJECTION_ORTHOGONAL
		_camera.size=maxf(20,maxf(bounds.size.x,bounds.size.y)*1.5)
		eye=Vector3(c.x,65,c.y); _camera.global_position=eye
		_camera.look_at(Vector3(c.x,0,c.y),Vector3.FORWARD)
	else:
		var i := int(edges[0]) if not edges.is_empty() else (2 % shape.size() if _view.selected == View.STREET else 0)
		i=posmod(i,shape.size())
		var a := shape[i]; var b := shape[(i+1)%shape.size()]
		var mid := (a+b)*0.5
		var n := (b-a).orthogonal().normalized()
		if n.dot(mid-c)<0: n=-n
		var d := 2.8 if _view.selected==View.YARD else clampf(a.distance_to(b)*0.47,3.8,11)
		if _view.selected==View.DISTANT:
			d=_world.get_node("CityRenderChunks").CLOSE_RANGE[_world.get_node("CityRenderChunks").profile]+55.0
		if not _yard.is_empty() and _view.selected==View.YARD:
			eye=Vector3(c.x,1.65,c.y)
		else:
			var v := mid+n*d
			eye=Vector3(v.x,1.8 if _view.selected!=View.DISTANT else 18.0,v.y)
		aim=Vector3(mid.x,clampf(height*0.39,2.1,5.6),mid.y)
		_camera.global_position=eye
		if eye.distance_squared_to(aim)>0.001: _camera.look_at(aim)
	_camera.make_current()

func set_open(on: bool) -> void:
	if not _camera: return
	visible=on
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE if on else Input.MOUSE_MODE_CAPTURED
	if visible:
		var city = _world.get_node_or_null("CitySimulation")
		if city: city.panel.close()
		_frame_ms.clear(); _elapsed=0.0
		_position_camera(); _redraw()
	else:
		_overlay.draw(_world,Overlay.Mode.NONE,null)
		if is_instance_valid(_playing_camera): _playing_camera.make_current()

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode==KEY_F10:
		set_open(not visible); get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	if not visible or not _stats: return
	_frame_ms.append(delta*1000)
	if _frame_ms.size()>180: _frame_ms.remove_at(0)
	_elapsed+=delta
	if _elapsed<0.5: return
	_elapsed=0
	var s := _frame_ms.duplicate(); s.sort()
	var total := 0.0
	for v in s: total+=v
	var stream: Dictionary = _world.get_node("CityRenderChunks").streaming_stats()
	_stats.text="%d адресов · HLOD %d/%d\nКадр %.1f мс · P95 %.1f · P99 %.1f (окно %d)\n%d вызовов · %d примитивов · %.1f МиБ\n%s" % [
		_ids.size(),stream.resident,stream.total,total/s.size(),s[ceili(s.size()*0.95)-1],s[ceili(s.size()*0.99)-1],s.size(),
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		Performance.get_monitor(Performance.MEMORY_STATIC)/1048576.0,RenderingServer.get_current_rendering_method()]
	if _focus and _focus.has_meta(&"city_building"):
		var shell := _focus.get_node_or_null("Masonry") as GeometryInstance3D
		if not shell: shell = _focus.get_node_or_null("PolygonMasonry") as GeometryInstance3D
		if shell and not shell.visibility_parent.is_empty():
			var hlod := shell.get_node_or_null(shell.visibility_parent) as GeometryInstance3D
			if hlod:
				_stats.text+="\n%s: HLOD %.0f–%.0f м" % [hlod.name,hlod.visibility_range_begin,hlod.visibility_range_end]

func _visit(index: int) -> void:
	if index<0 or index>=_ids.size(): return
	var record := _registry.find_building(_ids[index])
	var player: CharacterBody3D=_world.get_node("PlayerSpawn/Player")
	if not record.has_main_entrance or not player.interior_location.is_empty(): return
	var front := record.entrance_outward
	set_open(false)
	player.respawn_at(record.main_entrance+front*1.3+Vector3.UP*0.1)
	player.camera_yaw=atan2(front.x,front.z); player._update_camera_pivot()
