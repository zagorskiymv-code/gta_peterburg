extends Control

const Period = preload("res://scripts/ui/period_theme.gd")

const Plan = preload("res://scripts/ui/district_map_plan.gd")

var _plan: Plan
var _marker: Polygon2D
var _dragging := false
var _fit_zoom := 1.0
var _marker_world := Vector2.ZERO
var _zoom: Tween
var _pin := Label.new()
var _destination := Vector2.INF
var _max_zoom := 1.0


func center_player() -> void:
	if _zoom:
		_zoom.kill()
	_plan.scale = Vector2.ONE*clampf(_fit_zoom*4.,1.,2.)
	_plan.queue_redraw()
	_plan.position = size*.5-_marker_world*_plan.scale
	_place_marker()


func configure(source: Node2D, world: Node3D) -> void:
	clip_contents = true
	mouse_filter = MOUSE_FILTER_STOP
	mouse_default_cursor_shape = CURSOR_DRAG
	var paper := ColorRect.new()
	paper.color = Period.PAPER
	paper.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(paper)
	paper.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_plan = Plan.new()
	add_child(_plan)
	_plan.copy_geometry_from(source, world)
	var grain := Period.grain_overlay()
	add_child(grain)
	grain.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_marker = Polygon2D.new()
	_marker.polygon = PackedVector2Array([Vector2(0, -12), Vector2(8, 8), Vector2(0, 4), Vector2(-8, 8)])
	_marker.color = Period.BURGUNDY
	_marker.antialiased = true
	var outline := Line2D.new()
	outline.points = _marker.polygon
	outline.width = 1.7
	outline.default_color = Period.CREAM
	outline.closed = true
	_marker.add_child(outline)
	add_child(_marker)
	_pin.text = "◆"
	_pin.add_theme_color_override("font_color",Color("c53824"))
	_pin.add_theme_constant_override("outline_size",4)
	_pin.add_theme_font_size_override("font_size",26)
	_pin.mouse_filter = MOUSE_FILTER_IGNORE
	_pin.hide()
	add_child(_pin)
	resized.connect(reset_view)
	mouse_exited.connect(func() -> void: _dragging = false)


func set_walk_stops(stops: Array[Dictionary]) -> void:
	_plan.set_walk_stops(stops)


func reset_view() -> void:
	if _zoom:
		_zoom.kill()
	if not _plan or size.x < 1.0 or size.y < 1.0:
		return
	var extent := _plan.map_bounds.size * Plan.SCALE
	_fit_zoom = maxf(0.01, minf((size.x - 36.0) / extent.x, (size.y - 32.0) / extent.y))
	_max_zoom = maxf(2.,_fit_zoom*5.)
	_plan.scale = Vector2.ONE * _fit_zoom
	_plan.queue_redraw()
	_plan.position = size * 0.5 - _plan.map_bounds.get_center() * Plan.SCALE * _fit_zoom
	_place_marker()
	queue_redraw()


# The pause map is stationary between player updates, resize, zoom and drag.
func _place_marker() -> void:
	if _destination.is_finite():
		_pin.position = _plan.position + _destination*_plan.scale - _pin.size*.5
	_marker.position = _plan.position + _marker_world * _plan.scale


func show_player(position: Vector3, facing: Vector3) -> void:
	_marker_world = Plan.project(position)
	_marker.rotation = atan2(facing.x, -facing.z)
	_place_marker()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_MIDDLE]:
			_dragging = event.pressed
			if _zoom:
				_zoom.kill()
			accept_event()
		elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			var current := _plan.scale.x
			var factor := 1.18 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.18
			var zoom := clampf(current * factor, _fit_zoom * 0.65, _max_zoom)
			if _zoom:
				_zoom.kill()
			var cursor: Vector2 = event.position
			var anchor := (cursor-_plan.position)/current
			_zoom = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
			_zoom.tween_method(func(value: float):
				_plan.position = cursor-anchor*value
				_plan.scale = Vector2.ONE*value
				_plan.queue_redraw()
				_place_marker(),current,zoom,.13)
			_zoom.custom_step(.016)
			accept_event()
	elif event is InputEventMouseMotion and _dragging:
		_plan.position += event.relative
		_place_marker()
		accept_event()

func search(query: String, directory: Dictionary) -> String:
	_pin.hide()
	_destination = Vector2.INF
	var terms := query.to_lower().replace(","," ").strip_edges().split(" ",false)
	if terms.is_empty():
		return ""
	var best := ""
	var score := INF
	for title: String in directory:
		var lower := title.to_lower()
		var address := lower.get_slice(" · ",1) if " · " in lower else lower
		var cost := float(address.length())
		if " лит" in address and not address.ends_with(" лита"):
			cost += 15
		for term in terms:
			if not lower.contains(term):
				cost = INF
				break
			if term.is_valid_int():
				var found := false
				for token in address.split(" "):
					if token.begins_with(term) and (token.length()==term.length() or not token[term.length()].is_valid_int()):
						found = true
						if token != term:
							cost += 100
						break
				if not found:
					cost = INF
					break
		if cost < score:
			best = title
			score = cost
	if best.is_empty():
		return "Совпадений нет"
	if _zoom:
		_zoom.kill()
	_destination = directory[best]*Plan.SCALE
	_plan.scale = Vector2.ONE*1.35
	_plan.position = size*.5-_destination*_plan.scale
	_plan.queue_redraw()
	_pin.show()
	_place_marker()
	return best
