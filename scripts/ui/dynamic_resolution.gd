extends Node

const TARGETS := [30, 45, 60, 90, 120]

var _window: Window
var _scale_limit := 1.0
var _min_scale := 0.6
var _target_ms := 1000.0 / 60.0
var _elapsed := 0.0
var _average_ms := 0.0


func configure(window: Window, enabled: bool, upper: float, lower: float, target: int) -> void:
	_window = window
	_scale_limit = upper
	_min_scale = minf(lower, upper)
	_target_ms = 1000.0 / TARGETS[target]
	_elapsed = 0.0
	_average_ms = _target_ms
	_window.scaling_3d_scale = upper
	set_process(enabled and DisplayServer.get_name() != "headless")


func _process(delta: float) -> void:
	var gpu_ms := RenderingServer.viewport_get_measured_render_time_gpu(_window.get_viewport_rid())
	var sample := gpu_ms if gpu_ms > 0.0 else delta * 1000.0
	_average_ms = lerpf(_average_ms, minf(sample, _target_ms * 3.0), 0.075)
	_elapsed += delta
	if _elapsed < 0.5:
		return
	_elapsed = 0.0
	var scale_now := _window.scaling_3d_scale
	if _average_ms > _target_ms * 1.08:
		_window.scaling_3d_scale = maxf(_min_scale, scale_now - 0.035)
	elif _average_ms < _target_ms * 0.86:
		_window.scaling_3d_scale = minf(_scale_limit, scale_now + 0.018)
