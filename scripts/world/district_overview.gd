extends Camera3D

@onready var district := get_parent()
@onready var lighting := district.get_node("Lighting")
@onready var world_environment := lighting.get_node("WorldEnvironment") as WorldEnvironment
@onready var sun := lighting.get_node("DirectionalLight3D") as DirectionalLight3D

var previous_camera: Camera3D
var previous_mouse_mode: Input.MouseMode
var previous_shadow_distance: float
var hidden_layers: Array[CanvasLayer] = []


func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if current and (event.physical_keycode == KEY_F7 or event.is_action_pressed(&"ui_cancel")):
		_close()
	elif event.physical_keycode == KEY_F7 and not get_tree().paused:
		_open()
	else:
		return
	get_viewport().set_input_as_handled()


func _open() -> void:
	previous_camera = get_viewport().get_camera_3d()
	previous_mouse_mode = Input.mouse_mode
	previous_shadow_distance = sun.directional_shadow_max_distance
	sun.directional_shadow_max_distance = far
	lighting.set_overview_lighting(true)
	environment = world_environment.environment.duplicate() as Environment
	environment.fog_enabled = false
	for layer: CanvasLayer in district.find_children("*", "CanvasLayer", true, false):
		if layer.visible:
			hidden_layers.append(layer)
			layer.hide()
	make_current()
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN


func _close() -> void:
	if is_instance_valid(previous_camera):
		previous_camera.make_current()
	else:
		clear_current()
	for layer in hidden_layers:
		if is_instance_valid(layer):
			layer.show()
	hidden_layers.clear()
	sun.directional_shadow_max_distance = previous_shadow_distance
	lighting.set_overview_lighting(false)
	get_tree().paused = false
	Input.mouse_mode = previous_mouse_mode
