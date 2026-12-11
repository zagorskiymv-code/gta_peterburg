extends CanvasLayer

const Period = preload("res://scripts/ui/period_theme.gd")
const Audio = preload("res://scripts/audio/audio_manager.gd")

var frame: PanelContainer
var body: VBoxContainer
var hint: Label
var previous_mouse := Input.MOUSE_MODE_CAPTURED
var buttons: Array[Button] = []


func _ready() -> void:
	layer = 8
	hint = _label("", 17, Period.CREAM)
	hint.autowrap_mode = TextServer.AUTOWRAP_OFF
	hint.position = Vector2(26, 122)
	hint.add_theme_color_override("font_shadow_color", Color.BLACK)
	hint.add_theme_constant_override("shadow_offset_x", 1)
	hint.add_theme_constant_override("shadow_offset_y", 2)
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hint)
	frame = PanelContainer.new()
	frame.position = Vector2(24, 146)
	frame.custom_minimum_size.x = 475
	frame.add_theme_stylebox_override("panel", Period.paper(Vector4(17, 15, 17, 15)))
	add_child(frame)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = 286
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	frame.add_child(scroll)
	body = VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(body)
	frame.hide()


func begin(title: String) -> void:
	if not frame.visible:
		previous_mouse = Input.mouse_mode
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		Audio.instance.play_ui(&"paper")
	for item in body.get_children():
		body.remove_child(item)
		item.queue_free()
	buttons.clear()
	body.add_child(_label(title, 30))
	body.add_child(HSeparator.new())
	frame.show()


func close() -> void:
	if frame.visible:
		frame.hide()
		Input.mouse_mode = previous_mouse


func line(content: String, size := 18, column: Control = null) -> void:
	(column if column else body).add_child(_label(content, size))


func button(content: String, callback: Callable) -> void:
	var item := Button.new()
	item.text = content
	item.add_theme_font_override("font", Period.typeface())
	item.add_theme_font_size_override("font_size", 17)
	for key in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color"]:
		item.add_theme_color_override(key, Period.INK)
	item.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	item.add_theme_stylebox_override("hover", Period.framed(Period.CREAM, Period.BRASS, Vector4(6, 2, 6, 2)))
	item.alignment = HORIZONTAL_ALIGNMENT_LEFT
	item.pressed.connect(callback)
	body.add_child(item)
	buttons.append(item)


func columns() -> Array[VBoxContainer]:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 13)
	body.add_child(row)
	var result: Array[VBoxContainer] = []
	for index in 2:
		if index:
			row.add_child(VSeparator.new())
		var column := VBoxContainer.new()
		column.custom_minimum_size.x = 230
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(column)
		result.append(column)
	return result


func _label(content: String, size: int, color: Color = Period.INK) -> Label:
	var label := Label.new()
	label.text = content
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_override("font", Period.typeface())
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label
