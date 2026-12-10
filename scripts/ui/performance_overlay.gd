extends CanvasLayer

const Frames = preload("res://scripts/ui/frame_metrics.gd")
const HISTORY := 600
const MIB := 1048576.0
const BOTTLENECK_LABELS := {
	"within_budget": "В пределах бюджета",
	"shader_compilation": "Компиляция шейдеров",
	"streaming": "Стриминг",
	"physics": "Физика",
	"gpu": "GPU",
	"cpu_or_frame_wait": "CPU или ожидание кадра",
	"unknown": "Причина не определена",
}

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
var _pipelines := {}
var _snapshot := {}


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
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if visible and event.keycode == KEY_F10 and event.shift_pressed:
		_export_snapshot()
		get_viewport().set_input_as_handled()
		return
	if event.keycode != KEY_F10:
		return
	visible = not visible
	set_process(visible)
	if visible:
		_last = Time.get_ticks_usec()
		_samples.clear()
		_snapshot.clear()
		_pipelines = Frames.pipeline_counts()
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
	_refresh += delta
	if _refresh < 0.25 or _samples.is_empty():
		return
	_refresh = 0.0
	if _samples.size() > HISTORY:
		_samples = _samples.slice(_samples.size() - HISTORY)
	var statistics := Frames.summarize(_samples)
	var viewport := get_viewport()
	var rid := viewport.get_viewport_rid()
	var chunks := get_parent().get_node_or_null("CityRenderChunks")
	var lighting := get_parent().get_node_or_null("Lighting")
	var city := get_parent().get_node_or_null("CitySimulation")
	var stream: Dictionary = chunks.streaming_stats() if chunks else {}
	var sleeping := 0
	var active := 0
	for citizen in get_tree().get_nodes_in_group(&"street_citizens"):
		if citizen.city_at_home or (citizen._lod_sleeping and not citizen.is_fleeing() \
				and not (citizen.combat and citizen.combat.is_active())):
			sleeping += 1
		elif citizen.is_physics_processing():
			active += 1
	var cpu := RenderingServer.viewport_get_measured_render_time_cpu(rid)
	var gpu := RenderingServer.viewport_get_measured_render_time_gpu(rid)
	var physics := Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	var next_pipelines := Frames.pipeline_counts()
	var compiled := Frames.counter_delta(_pipelines, next_pipelines)
	_pipelines = next_pipelines
	_snapshot = {
		"engine": Engine.get_version_info().string, "driver": RenderingServer.get_current_rendering_driver_name(),
		"frame_ms": milliseconds, "cpu_frame_ms": Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		"render_cpu_ms": cpu if cpu > 0.0 else null, "render_gpu_ms": gpu if gpu > 0.0 else null,
		"physics_ms": physics, "statistics": statistics,
		"draw_calls": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		"render_primitives": int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
		"scene_nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"vram_bytes": int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)),
		"godot_memory_bytes": int(Performance.get_monitor(Performance.MEMORY_STATIC)),
		"active_npc": active, "sleeping_npc": sleeping,
		"active_traffic": get_tree().get_node_count_in_group(&"traffic_road_agents"),
		"active_rigid_bodies": int(Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS)),
		"active_lamps": lighting.active_lamp_count() if lighting else 0,
		"render_scale": viewport.scaling_3d_scale, "streaming": stream,
		"city_schedule_ms": float(city._minute_cost) / 1000.0 if city else null,
		"pipeline_compilations": next_pipelines, "pipelines_since_refresh": compiled,
		"bottleneck_hint": Frames.bottleneck(statistics.p95_ms, cpu, gpu, physics, stream.get("last_ms", 0.0), compiled),
	}
	_label.text = ("FPS %d · среднее %.1f · 1%% %.1f · 0,1%% %.1f\n" +
		"Кадр %.1f мс · p95 %.1f мс · p99 %.1f мс\n" +
		"CPU кадр %s · CPU рендер %s · GPU %s · физика %s\n" +
		"Draw calls %d · примитивы %d · узлы %d\n" +
		"VRAM %.0f МиБ · память Godot %.0f МиБ · масштаб %.0f%%\n" +
		"NPC %d · сон %d · транспорт %d · активные rigid bodies %d\n" +
		"HLOD %d/%d · очередь %d · загрузки %d · фонари %d\n" +
		"Стриминг %.2f мс · расписание %s · %s · Shift+F10 JSON") % [
		Engine.get_frames_per_second(), statistics.mean_fps, statistics.low_1_fps, statistics.low_01_fps,
		milliseconds, statistics.p95_ms, statistics.p99_ms,
		_render_time(_snapshot.cpu_frame_ms), _render_time(cpu), _render_time(gpu), _render_time(physics),
		_snapshot.draw_calls, _snapshot.render_primitives, _snapshot.scene_nodes,
		_snapshot.vram_bytes / MIB, _snapshot.godot_memory_bytes / MIB, _snapshot.render_scale * 100.0,
		active, sleeping, _snapshot.active_traffic, _snapshot.active_rigid_bodies,
		stream.get("resident", 0), stream.get("total", 0), stream.get("queued", 0), stream.get("loading", 0),
		_snapshot.active_lamps, stream.get("last_ms", 0.0), _render_time(_snapshot.city_schedule_ms),
		BOTTLENECK_LABELS[_snapshot.bottleneck_hint]]
	_graph.samples = _samples
	_graph.queue_redraw()


func _export_snapshot() -> void:
	if _snapshot.is_empty():
		return
	var path := "user://performance_snapshot.json"
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("Cannot write " + path)
		return
	var snapshot := _snapshot.duplicate()
	snapshot["frame_samples_ms"] = Array(_samples)
	snapshot["timestamp_utc"] = Time.get_datetime_string_from_system(true)
	file.store_string(JSON.stringify(snapshot, "\t") + "\n")
	file.close()
	print("PERFORMANCE JSON · " + ProjectSettings.globalize_path(path))


func _render_time(value: Variant) -> String:
	return "%.2f мс" % value if value != null and value > 0.0 else "нет данных"
