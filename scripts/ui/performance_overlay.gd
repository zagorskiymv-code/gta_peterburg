extends CanvasLayer

const Frames = preload("res://scripts/ui/frame_metrics.gd")
const HISTORY := 600
const MIB := 1048576.0

class FrameGraph extends Control:
	var samples := PackedFloat32Array()

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color("#1b2330"))
		draw_line(Vector2(0, size.y * 0.75), Vector2(size.x, size.y * 0.75), Color("#5d735e"))
		var line := PackedVector2Array()
		var count := mini(samples.size(), 150)
		for index in count:
			var sample := samples[samples.size() - count + index]
			line.append(Vector2(float(index) * size.x / 149.0, size.y * (1.0 - clampf(sample / 66.67, 0, 1))))
		if line.size() > 1:
			draw_polyline(line, Color("#6ed2bf"), 1.0, true)


var _label := Label.new()
var _graph := FrameGraph.new()
var _samples := PackedFloat32Array()
var _last := 0
var _refresh := 0.0


func _ready() -> void:
	layer = 90
	var panel := PanelContainer.new()
	panel.position = Vector2(16, 52)
	var column := VBoxContainer.new()
	_label.add_theme_font_size_override("font_size", 15)
	_graph.custom_minimum_size = Vector2(460, 92)
	for control: Control in [panel, column, _label, _graph]:
		control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(panel)
	panel.add_child(column)
	column.add_child(_label)
	column.add_child(_graph)
	hide()
	set_process(false)


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo or event.keycode != KEY_F10:
		return
	visible = not visible
	set_process(visible)
	if visible:
		_last = Time.get_ticks_usec()
		_samples.clear()
		_refresh = 0.25
	get_viewport().set_meta(&"overlay_render_timing", visible)
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(),
			visible or bool(get_viewport().get_meta(&"adaptive_render_timing", false)))
	get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	var now := Time.get_ticks_usec()
	var milliseconds := float(now - _last) / 1000.0
	_last = now
	if milliseconds > 0.0:
		_samples.append(milliseconds)
		if _samples.size() > HISTORY:
			_samples.remove_at(0)
	_refresh += delta
	if _refresh < 0.25 or _samples.is_empty():
		return
	_refresh = 0.0
	var statistics := Frames.summarize(_samples)
	var viewport := get_viewport()
	var rid := viewport.get_viewport_rid()
	var chunks := get_parent().get_node_or_null("CityRenderChunks")
	var lighting := get_parent().get_node_or_null("Lighting")
	var active_lamps: int = lighting.active_lamp_count() if lighting else 0
	_label.text = ("FPS %d · среднее %.1f · 1%% %.1f · 0,1%% %.1f\n" +
		"Кадр %.1f мс · p99 %.1f мс · линия 16,7 мс\n" +
		"CPU рендер %s · GPU %s\n" +
		"Draw calls %d · примитивы %d · объекты %d\n" +
		"VRAM %.0f МиБ · память Godot %.0f МиБ · узлы %d\n" +
		"Уличные NPC %d · транспорт %d · HLOD в памяти %d/%d · профиль %d\n" +
		"Активные физ. тела %d · фонари %d · масштаб %.0f%%") % [
		Engine.get_frames_per_second(), statistics.mean_fps, statistics.low_1_fps, statistics.low_01_fps,
		milliseconds, statistics.p99_ms, _render_time(RenderingServer.viewport_get_measured_render_time_cpu(rid)),
		_render_time(RenderingServer.viewport_get_measured_render_time_gpu(rid)),
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / MIB,
		Performance.get_monitor(Performance.MEMORY_STATIC) / MIB,
		Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		get_tree().get_node_count_in_group(&"street_citizens"),
		get_tree().get_node_count_in_group(&"traffic_road_agents"),
		chunks.resident_chunk_count() if chunks else 0,
		chunks.chunk_count() if chunks else 0, chunks.profile + 1 if chunks else 0,
		Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS), active_lamps, viewport.scaling_3d_scale * 100.0]
	_graph.samples = _samples
	_graph.queue_redraw()


func _render_time(value: float) -> String:
	return "%.2f мс" % value if value > 0.0 else "нет данных"
