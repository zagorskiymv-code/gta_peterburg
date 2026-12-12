extends Control

const Period = preload("res://scripts/ui/period_theme.gd")

const BRASS := Period.BRASS
const BRIGHT := Period.BRASS_LIGHT
const INK := Period.INK
const FACE := Period.CREAM
const SWEEP_START := 0.75 * PI
const SWEEP_END := 2.25 * PI

var dial_font: Font
var vehicle_name := ""
var speed_kmh := 0.0
var _needle := 0.0
var _dial_limit := 25
var _status := ""
var _warning := ""
var _fuel := 1.0
var _gear := 0
var _percent := -1
var _running := false
var _brake := false


func show_condition(gear: int, fuel: float, health: float, running: bool, brake: bool) -> void:
	# The dial needle is continuous but its caption only displays whole
	# percentages. Evaluate warning thresholds on the original floats.
	var percent := roundi(health * 100.0) if running else -1
	var warning := "НЕИСПРАВНОСТЬ" if health < 0.45 else "МАЛО ТОПЛИВА" if fuel < 0.12 else ""
	gear = maxi(gear, -1)
	var changed := _status.is_empty() or _gear != gear or _percent != percent or _running != running or _brake != brake
	if changed:
		_gear = gear
		_percent = percent
		_running = running
		_brake = brake
		var position := "R" if gear < 0 else ("N" if gear == 0 else str(gear))
		_status = "%s  ·  %s%s" % [position, ("%d%%" % percent) if running else "ВЫКЛ.", "  ·  ТОРМОЗ" if brake else ""]
	if changed or _warning != warning or absf(_fuel - fuel) > 0.005:
		_warning = warning
		_fuel = fuel
		queue_redraw()


func show_speed(title: String, actual_speed: float, delta: float, top_speed: float) -> void:
	var previous_needle := _needle
	var dial_limit := maxi(5, ceili(top_speed / 5.0) * 5)
	var changed_vehicle := vehicle_name != title or _dial_limit != dial_limit
	_dial_limit = dial_limit
	vehicle_name = title
	speed_kmh = actual_speed
	_needle = lerpf(_needle, speed_kmh, 1.0 - exp(-delta * 19.0))
	if changed_vehicle or absf(previous_needle - _needle) > 0.005:
		queue_redraw()


func clear_reading() -> void:
	vehicle_name = ""
	speed_kmh = 0.0
	_needle = 0.0
	queue_redraw()


func needle_angle() -> float:
	return lerpf(SWEEP_START, SWEEP_END, clampf(_needle / _dial_limit, 0.0, 1.0))


func _draw() -> void:
	if not dial_font:
		return
	var center := Vector2(size.x * 0.5, 72)
	draw_circle(center + Vector2(0, 2), 67, Period.SHADOW, true, -1.0, true)
	draw_circle(center, 66, BRASS, true, -1.0, true)
	draw_arc(center, 64.5, 0.0, TAU, 48, BRIGHT, 1.5, true)
	draw_circle(center, 59.5, FACE, true, -1.0, true)
	draw_arc(center, 57.5, 0.0, TAU, 48, Period.BRASS.darkened(0.20), 1.0, true)
	for tick in _dial_limit + 1:
		var mark := Vector2.from_angle(lerpf(SWEEP_START, SWEEP_END, float(tick) / _dial_limit))
		var major := tick % 5 == 0
		draw_line(center + mark * (43 if major else 48), center + mark * 53, INK, 1.4 if major else 0.85, true)
		if major:
			var caption_at := center + mark * 35 + Vector2(-9, 3.5)
			draw_string(dial_font, caption_at, str(tick), HORIZONTAL_ALIGNMENT_CENTER, 18, 11, INK)
	var angle := needle_angle()
	var direction := Vector2.from_angle(angle)
	draw_line(center - direction * 6.0, center + direction * 49.0, Period.BURGUNDY, 2.0, true)
	draw_circle(center, 3.5, BRASS, true, -1.0, true)
	draw_string(dial_font, center + Vector2(-26, 22), "км/ч",
			HORIZONTAL_ALIGNMENT_CENTER, 52, 12, INK)

	var plaque := Rect2(0, 145, size.x, 72)
	draw_rect(plaque, Period.DARK)
	draw_rect(plaque, BRASS, false, 1.0)
	draw_line(plaque.position, Vector2(plaque.end.x, plaque.position.y), BRIGHT, 1.0, true)
	draw_string(dial_font, Vector2(0, 165), vehicle_name, HORIZONTAL_ALIGNMENT_CENTER, size.x, 15, FACE)
	draw_string(dial_font, Vector2(0, 183), _status, HORIZONTAL_ALIGNMENT_CENTER, size.x, 11, BRIGHT)
	draw_string(dial_font, Vector2(11, 196), "Бензин", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, BRIGHT)
	draw_rect(Rect2(48, 191, size.x - 62, 4), BRASS.darkened(0.65))
	draw_rect(Rect2(48, 191, (size.x - 62) * _fuel, 4), BRIGHT)
	draw_string(dial_font, Vector2(0, 209), _warning if not _warning.is_empty() else "E — Выйти",
			HORIZONTAL_ALIGNMENT_CENTER, size.x, 11, BRIGHT)
