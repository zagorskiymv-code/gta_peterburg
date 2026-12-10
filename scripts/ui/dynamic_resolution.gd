extends Node

const TARGETS := [30, 45, 60, 90, 120]

var _window: Window
var _scale_limit := 1.0
var _min_scale := 0.6
var _target_ms := 1000.0 / 60.0
var _elapsed := 0.0
var _gpu_total := 0.0
var _cpu_total := 0.0
var _physics_total := 0.0
var _samples := 0
var _direction := 0
var _stable_windows := 0


func configure(window: Window, enabled: bool, upper: float, lower: float, target: int) -> void:
	_window = window
	_scale_limit = upper
	_min_scale = minf(lower, upper)
	_target_ms = 1000.0 / TARGETS[target]
	_elapsed = 0.0
	_reset_samples()
	_direction = 0
	_stable_windows = 0
	_window.scaling_3d_scale = upper
	set_process(enabled and DisplayServer.get_name() != "headless")


func _process(delta: float) -> void:
	var rid := _window.get_viewport_rid()
	var gpu_ms := RenderingServer.viewport_get_measured_render_time_gpu(rid)
	var cpu_ms := RenderingServer.viewport_get_measured_render_time_cpu(rid)
	if gpu_ms > 0.0 and cpu_ms > 0.0:
		_gpu_total += minf(gpu_ms, _target_ms * 3.0)
		_cpu_total += minf(cpu_ms, _target_ms * 3.0)
		_physics_total += minf(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, _target_ms * 3.0)
		_samples += 1
	_elapsed += delta
	if _elapsed < 0.5:
		return
	_elapsed = 0.0
	var direction := 0
	if _samples >= 4:
		direction = scale_direction(_gpu_total / _samples, _cpu_total / _samples, _target_ms, _physics_total / _samples)
	_reset_samples()
	if direction != _direction:
		_direction = direction
		_stable_windows = 0
	_stable_windows += 1
	var scale_now := _window.scaling_3d_scale
	var next := scale_now
	if direction < 0 and _stable_windows >= 2:
		next = maxf(_min_scale, scale_now - 0.04)
	elif direction > 0 and _stable_windows >= 4:
		next = minf(_scale_limit, scale_now + 0.025)
	if not is_equal_approx(next, scale_now):
		_window.scaling_3d_scale = next
		_stable_windows = 0


func _reset_samples() -> void:
	_gpu_total = 0.0
	_cpu_total = 0.0
	_physics_total = 0.0
	_samples = 0


static func scale_direction(gpu_ms: float, cpu_render_ms: float, target_ms: float, physics_ms := 0.0) -> int:
	if gpu_ms <= 0.0 or cpu_render_ms <= 0.0:
		return 0
	if gpu_ms > target_ms * 1.05 and gpu_ms > maxf(cpu_render_ms, physics_ms) * 1.1:
		return -1
	if gpu_ms < target_ms * 0.82:
		return 1
	return 0
