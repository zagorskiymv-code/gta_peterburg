extends Control

const INK := Color("755b41")


func _ready() -> void:
	custom_minimum_size = Vector2(220, 68)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var scale_x := size.x / 220.0
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(scale_x, 1.0))
	_line(0, 51, 220, 51)
	_line(0, 54, 220, 54)
	for index in 16:
		var x := float(index * 17 % 220)
		var y := 55.0 + index * 0.59
		_line(x, y, minf(x + 10.0 + (index % 4) * 2.0, 220.0), y)
	_facade(3, 69, 33, 7)
	_facade(73, 70, 27, 8)
	_facade(144, 73, 34, 8)
	_line(93, 26, 108, 16)
	_line(108, 16, 123, 26)
	_line(108, 16, 108, 1)
	_line(105, 12, 108, 1)
	_line(111, 12, 108, 1)
	_line(101, 15, 105, 12)
	_line(115, 15, 111, 12)


func _facade(x: float, width: float, roof: float, columns: int) -> void:
	_line(x, roof, x + width, roof)
	_line(x, roof + 2, x + width, roof + 2)
	_line(x, roof, x, 51)
	_line(x + width, roof, x + width, 51)
	for index in columns:
		var bay := x + (index + 0.5) * width / columns
		_line(bay, roof + 4, bay, 48)
		_line(bay - 2, roof + 6, bay + 2, roof + 6)
		_line(bay - 2, 46, bay + 2, 46)
	for index in int(width / 3):
		var hatch := x + index * 3.0
		_line(hatch, 50, hatch + 2, 48)


func _line(x: float, y: float, end_x: float, end_y: float) -> void:
	draw_line(Vector2(x, y), Vector2(end_x, end_y), INK, 0.72, true)
