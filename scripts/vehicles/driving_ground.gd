extends Node3D
## Standalone driving trials. The campaign and its save file are independent of these sessions.

const Victoria = preload("res://scripts/vehicles/benz_victoria.gd")
const VICTORIA = preload("res://scenes/vehicles/benz_victoria.tscn")
const RACER = preload("res://scenes/vehicles/racer_1899.tscn")
const Visual = preload("res://scripts/player/historical_character_visual.gd")
const DRIVER = preload("res://scenes/player/historical_character_visual.tscn")
const G = preload("res://scripts/world/district_geometry.gd")
const Dynamics = preload("res://scripts/vehicles/vehicle_dynamics.gd")
const Surface = preload("res://scripts/vehicles/vehicle_surface.gd")
const Paving = preload("res://materials/cobblestone.gdshader")
const Preferences = preload("res://scripts/ui/game_preferences.gd")
const Period = preload("res://scripts/ui/period_theme.gd")

enum Trial { RACE, SLALOM, STOP, DRIFT }
const RACE_GATES: Array[Vector3] = [
	Vector3(0, 0, -68), Vector3(0, 0, -124), Vector3(21, 0, -149), Vector3(65, 0, -149),
	Vector3(92, 0, -120), Vector3(92, 0, -37), Vector3(65, 0, -3), Vector3(21, 0, -3), Vector3(0, 0, -20)
]
const SLALOM_GATES: Array[Vector3] = [
	Vector3(-2.2, 0, -27), Vector3(2.2, 0, -40), Vector3(-2.2, 0, -53),
	Vector3(2.2, 0, -66), Vector3(-2.2, 0, -79), Vector3(2.2, 0, -92)
]
const TITLES := ["Уличная гонка", "Слалом", "Тормозной путь", "Тренировка заноса"]
const STOP_LINE := -77.0

var car: Victoria
var _rival: Victoria
var _trial := Trial.RACE
var _racing_car := true
var _gate := 0
var _rival_gate := 0
var _clock := 0.0
var _stop_at := Vector3.ZERO
var _stop_distance := 0.0
var _entry_speed := 0.0
var _drift_score := 0.0
var _cone_touches := 0
var _cone_contact := false
var _active := false
var _result := ""
var _label: Label
var _camera: Camera3D
var _arm: SpringArm3D
var _marker: Node3D
var _preferences := Preferences.new()
var _slalom_posts: Node3D
var _driver: Visual
var _rival_driver: Visual
var _rival_stuck := 0.0
var _rival_reverse := 0.0


func _ready() -> void:
	_preferences.load_values()
	_build_ground()
	_build_interface()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_restart()


func _physics_process(delta: float) -> void:
	if not is_instance_valid(car):
		return
	_pose_driver(car, _driver)
	if is_instance_valid(_rival):
		_pose_driver(_rival, _rival_driver)
	var gas := Input.get_axis(&"move_backward", &"move_forward")
	var steer := Input.get_axis(&"move_right", &"move_left")
	var handbrake := Input.is_action_pressed(&"jump")
	var brake := Input.is_physical_key_pressed(KEY_CTRL)
	car.set_drive_input(gas, steer, handbrake, brake or not _result.is_empty())
	if not _result.is_empty():
		if is_instance_valid(_rival):
			_rival.set_drive_input(0.0, 0.0, false, true)
		return
	if not _active:
		_active = gas > 0.05 and car.is_on_floor()
		if not _active:
			return
	_clock += delta
	match _trial:
		Trial.RACE:
			_update_race()
		Trial.SLALOM:
			_update_slalom()
		Trial.STOP:
			_update_stop()
		Trial.DRIFT:
			var slip := absf(car.dynamics.slip_angle)
			if car.road_speed_kmh > 9.0 and car.wetness > 0.32 and slip > 0.14 and slip < 1.15:
				_drift_score += 10.0 * slip * car.road_speed_kmh / 3.6 * delta
			if _clock >= 30.0:
				_result = "Результат заноса: %.1f очков за 30 с" % _drift_score
	if _clock > 150.0 and _result.is_empty():
		_result = "Время испытания истекло"


func _process(delta: float) -> void:
	if not is_instance_valid(car):
		return
	_camera.fov = lerpf(_camera.fov, 62.0 + car.road_speed_kmh * 0.16, 1.0 - exp(-delta * 5.0))
	var progress := ""
	match _trial:
		Trial.RACE:
			progress = "Ворота %d/%d · соперник %d/%d" % [_gate, RACE_GATES.size(), _rival_gate, RACE_GATES.size()]
		Trial.SLALOM:
			progress = "Ворота %d/%d · штраф %d с" % [_gate, SLALOM_GATES.size(), _cone_touches * 2]
		Trial.STOP:
			progress = "Пересеките поперечную линию на 25 км/ч или быстрее, затем удерживайте Ctrl"
			if _entry_speed > 0.0:
				progress = "Вход %.1f км/ч · путь %.1f м" % [_entry_speed, _stop_distance]
		Trial.DRIFT:
			progress = "Занос на тёмной мокрой площадке · %.1f очков" % _drift_score
	_label.text = "%s · %s · %.1f км/ч · %.1f с\n%s\n%s" % [
		TITLES[_trial], car.display_name, car.road_speed_kmh, _clock,
		_result if not _result.is_empty() else progress,
		"1 Гонка · 2 Слалом · 3 Торможение · 4 Занос · Tab Машина · R Повтор · Esc Меню\nWASD Управление · Ctrl Тормоз · Пробел Ручник · I Мотор · H Гудок · L Фары"]


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.physical_keycode:
		KEY_1, KEY_2, KEY_3, KEY_4:
			_trial = (event.physical_keycode - KEY_1) as Trial
			_restart()
		KEY_TAB:
			_racing_car = not _racing_car
			_restart()
		KEY_R:
			_restart()
		KEY_I:
			car.engine.toggle(car.damage.engine)
		KEY_H:
			car.horn()
		KEY_L:
			car.toggle_headlights()
		KEY_ESCAPE:
			get_tree().change_scene_to_file.call_deferred("res://scenes/ui/main_menu.tscn")
		_:
			return
	get_viewport().set_input_as_handled()


func _restart() -> void:
	if is_instance_valid(car):
		_arm.reparent(self)
		car.free()
	if is_instance_valid(_rival):
		_rival.free()
	_rival = null
	_gate = 0
	_rival_gate = 0
	_rival_stuck = 0.0
	_rival_reverse = 0.0
	_clock = 0.0
	_active = false
	_entry_speed = 0.0
	_stop_distance = 0.0
	_drift_score = 0.0
	_cone_touches = 0
	_cone_contact = false
	_result = ""
	_slalom_posts.visible = _trial == Trial.SLALOM
	for collider in _slalom_posts.get_children():
		if collider is StaticBody3D:
			collider.set_deferred("collision_layer", 1 if _trial == Trial.SLALOM else 0)
	var start := Vector3(0, 0.11, 0)
	if _trial == Trial.DRIFT:
		start = Vector3(-28, 0.11, -66)
	car = _spawn(RACER if _racing_car else VICTORIA, start)
	car.set_driver_occupied(true)
	_driver = _create_driver(car)
	_arm.reparent(car, false)
	_arm.clear_excluded_objects()
	_arm.add_excluded_object(car.get_rid())
	_arm.rotation.x = deg_to_rad(-15.0)
	_arm.position = Vector3.UP * 1.5
	_camera.make_current()
	if _trial == Trial.RACE:
		_rival = _spawn(VICTORIA if _racing_car else RACER, Vector3(3.1, 0.11, 0))
		_rival_driver = _create_driver(_rival)
	var gates := RACE_GATES if _trial == Trial.RACE else SLALOM_GATES
	_marker.visible = _trial in [Trial.RACE, Trial.SLALOM]
	_marker.position = gates[0]


func _spawn(scene: PackedScene, at: Vector3) -> Victoria:
	var vehicle := scene.instantiate() as Victoria
	vehicle.position = at
	add_child(vehicle)
	vehicle.dynamics.mode = _preferences.driving_mode as Dynamics.Mode
	return vehicle


func _create_driver(vehicle: Victoria) -> Visual:
	var driver := DRIVER.instantiate() as Visual
	vehicle.add_child(driver)
	_pose_driver(vehicle, driver)
	return driver


func _pose_driver(vehicle: Victoria, driver: Visual) -> void:
	driver.position = vehicle.driver_seat() + Vector3.UP * vehicle.suspension.attitude.y
	driver.pose_seated(vehicle.steering)
	driver.basis = vehicle.model.basis * Basis(Vector3.BACK, vehicle.suspension.attitude.z * 0.65)


func _update_race() -> void:
	if _gate < RACE_GATES.size() and _at_gate(car, RACE_GATES[_gate], 9.0):
		_gate += 1
		if _gate == RACE_GATES.size():
			_result = "Победа · %.2f с" % _clock
			_marker.hide()
			_rival.set_drive_input(0, 0, false, true)
			return
		_marker.position = RACE_GATES[_gate]

	var target := RACE_GATES[_rival_gate] + Vector3.RIGHT * 2.25
	if _at_gate(_rival, target, 4.7):
		_rival_gate += 1
		if _rival_gate == RACE_GATES.size():
			_result = "Соперник финишировал за %.2f с" % _clock
			_marker.hide()
			_rival.set_drive_input(0, 0, false, true)
			return
		target = RACE_GATES[_rival_gate] + Vector3.RIGHT * 2.25
	var to_target := target - _rival.global_position
	var heading_error := angle_difference(_rival.rotation.y, atan2(-to_target.x, -to_target.z))
	var delta := 1.0 / Engine.physics_ticks_per_second
	if _rival_reverse > 0.0:
		_rival_reverse -= delta
		_rival.set_drive_input(-0.88, clampf(-heading_error * 2.25, -1.0, 1.0), false)
		return
	_rival_stuck = _rival_stuck + delta if absf(_rival.drive_speed) < 0.3 else 0.0
	if _rival_stuck > 2.0:
		_rival_stuck = 0.0
		_rival_reverse = 1.6
	var braking := absf(heading_error) > 0.45 and absf(_rival.drive_speed) > 3.8
	var accelerator := 0.64 if absf(heading_error) > 0.5 else 0.94
	_rival.set_drive_input(accelerator, clampf(heading_error * 2.1, -1.0, 1.0), false, braking)


func _update_slalom() -> void:
	var touching := false
	for index in car.get_slide_collision_count():
		var collider := car.get_slide_collision(index).get_collider() as Node
		touching = touching or (collider != null and collider.is_in_group(&"slalom_posts"))
	if touching and not _cone_contact:
		_cone_touches += 1
	_cone_contact = touching
	if _at_gate(car, SLALOM_GATES[_gate], 1.75):
		_gate += 1
		if _gate == SLALOM_GATES.size():
			_result = "Слалом: %.2f с с учётом касаний" % (_clock + _cone_touches * 2.0)
			_marker.hide()
			return
		_marker.position = SLALOM_GATES[_gate]
	elif car.global_position.z < SLALOM_GATES[_gate].z - 4.0:
		_result = "Пропущены ворота %d" % (_gate + 1)


func _update_stop() -> void:
	if _entry_speed <= 0.0:
		if car.global_position.z > STOP_LINE:
			return
		_entry_speed = car.road_speed_kmh
		if _entry_speed < 24.9 or absf(car.global_position.x) > 5.0:
			_result = "Линию нужно пересечь в створе на скорости от 25 км/ч"
		_stop_at = car.global_position
	if absf(car.global_position.x) > 5.0 or car.global_position.z < -145.0:
		_result = "Автомобиль вышел из тормозного коридора"
	elif car.road_speed_kmh < 0.4:
		_result = "Остановка: %.2f м с %.1f км/ч" % [_stop_distance, _entry_speed]
	else:
		_stop_distance = maxf(_stop_distance, absf(car.global_position.z - _stop_at.z))


func _at_gate(vehicle: Victoria, center: Vector3, radius: float) -> bool:
	return (vehicle.global_position - center).slide(Vector3.UP).length_squared() < radius * radius


func _build_ground() -> void:
	var pavement := ShaderMaterial.new()
	pavement.shader = Paving
	var grass := G.solid_material(Color("#68674e"))
	var stone := G.solid_material(Color("#ab9d85"))
	var timber := G.solid_material(Color("#70533e"))
	var wet := G.solid_material(Color("#4b5656"))
	wet.roughness = 0.31
	_surface("Grass", Vector3(25, -0.31, -72), Vector3(290, 0.5, 270), grass, Surface.Kind.GRASS)
	for x in [0.0, 92.0]:
		_surface("CobbledStreet", Vector3(x, -0.14, -75), Vector3(13.0, 0.28, 165), pavement, Surface.Kind.COBBLE)
	for z in [-149.0, -3.0]:
		_surface("CrossStreet", Vector3(46, -0.14, z), Vector3(105.0, 0.28, 13.0), pavement, Surface.Kind.COBBLE)
	_surface("WetPractice", Vector3(-30, -0.11, -92), Vector3(42, 0.21, 81), wet, Surface.Kind.COBBLE, 1.0)
	_surface("WetLane", Vector3(0, -0.10, -95), Vector3(12.9, 0.23, 33), wet, Surface.Kind.COBBLE, 1.0)
	_surface("Dirt", Vector3(-23, -0.16, -24), Vector3(15, 0.28, 36), G.solid_material(Color("#857453")), Surface.Kind.DIRT)
	_surface("Mud", Vector3(-45, -0.16, -24), Vector3(16, 0.28, 36), G.solid_material(Color("#534536")), Surface.Kind.MUD, 0.85)
	_surface("Sand", Vector3(-64, -0.16, -24), Vector3(16, 0.28, 36), G.solid_material(Color("#c5ad7f")), Surface.Kind.SAND)
	_surface("Planks", Vector3(-64, -0.16, -75), Vector3(14, 0.28, 54), timber, Surface.Kind.WOOD)
	_surface("Snow", Vector3(-82, -0.16, -24), Vector3(14, 0.28, 36), G.solid_material(Color("#ced8df")), Surface.Kind.SNOW)
	_surface("Ice", Vector3(-82, -0.16, -75), Vector3(14, 0.28, 54), G.solid_material(Color("#8ba8bb")), Surface.Kind.ICE)
	var ramp := G.group(self, "Incline", Vector3(114, 0.68, -67))
	ramp.rotation.x = deg_to_rad(5.5)
	G.box(ramp, "Ramp", Vector3.ZERO, Vector3(12, 0.32, 33), stone, true)
	G.box(self, "Curb", Vector3(112, 0.07, -35), Vector3(6, 0.27, 4), stone, true)
	G.box(self, "TestBarrier", Vector3(114, 0.58, -89), Vector3(7, 1.2, 0.55), timber, true)
	G.box(self, "BrakeLine", Vector3(0, 0.013, STOP_LINE), Vector3(11, 0.007, 0.22), stone)
	_slalom_posts = G.group(self, "SlalomPosts")
	for index in SLALOM_GATES.size():
		var gate := SLALOM_GATES[index]
		for side in [-1.0, 1.0]:
			var post := gate + Vector3(side * 1.73, 0.32, 0)
			G.box(_slalom_posts, "SlalomPost", post, Vector3(0.14, 0.64, 0.14), timber)
			G.collider(_slalom_posts, "SlalomCollider", post, Vector3(0.14, 0.64, 0.14)).add_to_group(&"slalom_posts")
	# Low buildings line the race loop and retain clear sightlines at junctions.
	for z in range(-111, -38, 17):
		for x in [20.0, 72.0]:
			G.box(self, "StreetHouse", Vector3(x, 2.8, z), Vector3(8, 5.6, 10), stone, true)
			G.box(self, "Cornice", Vector3(x, 5.7, z), Vector3(8.5, 0.25, 10.4), timber)
	_marker = G.group(self, "GateMarker")
	G.box(_marker, "GateFlag", Vector3.UP * 3.1, Vector3(0.21, 0.83, 0.21), G.solid_material(Color("#dcaf5d")))


func _surface(title: String, at: Vector3, size: Vector3, material: Material, kind: Surface.Kind, wetness := 0.0) -> void:
	G.box(self, title, at, size, material)
	var body := G.collider(self, title + "Collision", at, size)
	body.set_meta(&"road_surface", kind)
	if wetness > 0.0:
		body.set_meta(&"surface_wetness", wetness)


func _build_interface() -> void:
	_arm = SpringArm3D.new()
	_arm.spring_length = 5.4
	_arm.collision_mask = 1
	var probe := SphereShape3D.new()
	probe.radius = 0.23
	_arm.shape = probe
	add_child(_arm)
	_camera = Camera3D.new()
	_camera.near = 0.08
	_arm.add_child(_camera)
	var hud := CanvasLayer.new()
	add_child(hud)
	_label = Label.new()
	_label.position = Vector2(18, 12)
	_label.add_theme_font_override("font", Period.typeface())
	_label.add_theme_font_size_override("font_size", 18)
	_label.add_theme_color_override("font_color", Period.CREAM)
	_label.add_theme_color_override("font_outline_color", Color("#16130f"))
	_label.add_theme_constant_override("outline_size", 7)
	hud.add_child(_label)
