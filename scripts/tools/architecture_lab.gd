extends CanvasLayer

const Registry = preload("res://scripts/world/city_building_registry.gd")

var _world: Node3D
var _registry: Registry
var _ids: Array[StringName]
var _stats: Label
var _entry_preview: MeshInstance3D
var _elapsed := 0.0


func _ready() -> void:
	_setup.call_deferred()


func _setup() -> void:
	layer = 12
	_world = get_parent()
	_registry = _world.get_node("CityBuildingRegistry")
	_ids = _registry.building_ids()
	var panel := PanelContainer.new()
	panel.position = Vector2(16, 16)
	panel.custom_minimum_size.x = 400
	add_child(panel)
	var controls := VBoxContainer.new()
	panel.add_child(controls)
	var lots := OptionButton.new()
	for id in _ids:
		lots.add_item(_registry.find_building(id).title)
		lots.set_item_tooltip(lots.item_count - 1, String(id))
	controls.add_child(lots)
	var visit := Button.new()
	visit.text = "Осмотреть здание"
	visit.pressed.connect(func() -> void: _visit(lots.selected))
	controls.add_child(visit)
	var profiles := OptionButton.new()
	for title in ["Low", "Medium", "High", "Ultra"]:
		profiles.add_item(title)
	profiles.select(_world.get_node("CityRenderChunks").profile)
	profiles.item_selected.connect(func(index: int) -> void:
		_world.get_node("CityRenderChunks").set_profile(index)
		_world.get_node("Lighting").set_render_profile(index))
	controls.add_child(profiles)
	var time_label := Label.new()
	time_label.text = "Время суток"
	controls.add_child(time_label)
	var time := HSlider.new()
	time.min_value = 0.0
	time.max_value = 23.99
	time.step = 0.05
	time.value = _world.get_node("Lighting").hour
	time.value_changed.connect(func(hour: float) -> void:
		_world.get_node("Lighting").restore_city_time(roundi(hour * 60)))
	controls.add_child(time)
	var weather := OptionButton.new()
	for title in ["Ясно", "Пасмурно", "Дождь", "Туман"]:
		weather.add_item(title)
	weather.item_selected.connect(func(index: int) -> void:
		var lighting := _world.get_node("Lighting")
		lighting.weather = index
		lighting._weather_elapsed = 0.0)
	controls.add_child(weather)
	_stats = Label.new()
	controls.add_child(_stats)
	var model := SphereMesh.new()
	model.radius = 0.17
	model.height = 0.34
	var marker_material := StandardMaterial3D.new()
	marker_material.albedo_color = Color("#d3a344")
	marker_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_entry_preview = MeshInstance3D.new()
	_entry_preview.mesh = model
	_entry_preview.material_override = marker_material
	_entry_preview.hide()
	_world.add_child.call_deferred(_entry_preview)
	hide()


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo or event.physical_keycode != KEY_F10:
		return
	visible = not visible
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if visible else Input.MOUSE_MODE_CAPTURED
	get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not visible:
		return
	_elapsed += delta
	if _elapsed < 0.25:
		return
	_elapsed = 0.0
	_stats.text = "%d зданий · %d чанков · %d узлов\n%.1f мс/кадр · %d вызовов · %d примитивов\n%.1f МиБ статической памяти" % [
		_ids.size(), _world.get_node("CityRenderChunks").chunk_count(),
		Performance.get_monitor(Performance.OBJECT_NODE_COUNT), delta * 1000.0,
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
	]


func _visit(index: int) -> void:
	var record := _registry.find_building(_ids[index])
	var player: CharacterBody3D = _world.get_node("PlayerSpawn/Player")
	if not record.has_main_entrance or not player.interior_location.is_empty():
		return
	_entry_preview.global_position = record.main_entrance + Vector3.UP * 0.23
	_entry_preview.show()
	var front := record.entrance_outward
	player.respawn_at(record.main_entrance + front * 1.3 + Vector3.UP * 0.1)
	player.camera_yaw = atan2(front.x, front.z)
	player._update_camera_pivot()
