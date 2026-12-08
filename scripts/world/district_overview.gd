extends Camera3D

@onready var district := get_parent()
@onready var lighting := district.get_node("Lighting")
@onready var world_environment := lighting.get_node("WorldEnvironment") as WorldEnvironment
@onready var sun := lighting.get_node("DirectionalLight3D") as DirectionalLight3D

var previous_camera: Camera3D
var previous_mouse_mode: Input.MouseMode
var previous_shadow_distance: float
var hidden_layers: Array[CanvasLayer] = []
var staff_shadows: Node3D
var staff_casters: Dictionary[GeometryInstance3D, GeometryInstance3D.ShadowCastingSetting] = {}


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
	_use_overview_staff_shadow()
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
	_restore_staff_shadow()
	get_tree().paused = false
	Input.mouse_mode = previous_mouse_mode

# Use a lower shadow silhouette for this façade in the overview. The detailed
# building and its original shadows are restored for the street camera.
func _use_overview_staff_shadow() -> void:
	var staff := district.get_node("Landmarks/GeneralStaff") as Node3D
	var arch := staff.get_node("TriumphalArch") as Node3D
	if staff_shadows == null:
		staff_shadows = Node3D.new()
		staff_shadows.name = "OverviewShadow"
		staff.add_child(staff_shadows)
		var flatten := Transform3D(Basis.from_scale(Vector3(1.0, 0.53, 1.0)), Vector3.ZERO)
		var staff_local := staff.global_transform.affine_inverse()
		var shell := staff.find_children("CurvedWingBay*", "MeshInstance3D", false, false)
		shell.append(staff.get_node("CurvedMetalRoof"))
		shell.append(arch.get_node("Vault"))
		for source: MeshInstance3D in shell:
			var caster := MeshInstance3D.new()
			caster.mesh = source.mesh
			caster.transform = flatten * staff_local * source.global_transform
			caster.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			staff_shadows.add_child(caster)
	for node in staff.get_children() + arch.get_children():
		var detail := node as GeometryInstance3D
		if detail != null:
			staff_casters[detail] = detail.cast_shadow
			detail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	staff_shadows.show()


func _restore_staff_shadow() -> void:
	if staff_shadows == null:
		return
	staff_shadows.hide()
	for caster in staff_casters:
		caster.cast_shadow = staff_casters[caster]
	staff_casters.clear()
