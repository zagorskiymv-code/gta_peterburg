extends Node3D

const GameAudio = preload("res://scripts/audio/audio_manager.gd")

signal transport_entered(vehicle: Node3D)
signal vehicle_taken
## Emitted after the car stops and the player successfully steps out.
signal transport_exited(vehicle: Node3D)

const Victoria = preload("res://scripts/vehicles/benz_victoria.gd")
const Player = preload("res://scripts/player/player_controller.gd")
const Agent = preload("res://scripts/systems/traffic_agent.gd")
const TrafficVictoria = preload("res://scripts/vehicles/traffic_victoria.gd")
const VICTORIA_SCENE = preload("res://scenes/vehicles/benz_victoria.tscn")
const Geometry = preload("res://scripts/world/district_geometry.gd")
const Dynamics = preload("res://scripts/vehicles/vehicle_dynamics.gd")
const Surface = preload("res://scripts/vehicles/vehicle_surface.gd")
const GARAGE := Vector3(-3.25, 0.0, 62.0)
const FUEL_STAND := Vector3(3.25, 0.0, 69.0)
const Visual = preload("res://scripts/player/historical_character_visual.gd")

const ENTRY_DISTANCE := 2.35
const ENTRY_DURATION := 0.65
const EXIT_DURATION := 0.55
const DEFAULT_CAMERA_PITCH := -17.0
const EXIT_OFFSETS: Array[Vector3] = [
	Vector3(-1.56, 0, 0.22), Vector3(1.56, 0, 0.22),
	Vector3(-1.59, 0, 1.02), Vector3(1.59, 0, 1.02), Vector3(0, 0, 2.19),
]

var _player: Player
var _car: Victoria
var _original_car: Victoria
var _original_pose: Transform3D
var _hijack_request: Agent
var _mount_after_pull: Victoria
var _pull_left := 0.0
var _visual: Visual
var _camera: Camera3D
var _follow_arm: SpringArm3D
var hud_hint := ""
var _parked_pose: Transform3D
var _visual_transform: Transform3D
var _player_layer := 0
var _player_mask := 0
var _interaction_pending := false
var _driving := false
var _exit_pending := false
var _exit_denied := false
var _driver_death := false
var _transfer_left := 0.0
var _stepping_out := false
var _transfer_site := Vector3.ZERO
var _approach_basis := Basis.IDENTITY
var driving_mode := Dynamics.Mode.REALISTIC
var camera_shake := 0.55
var telemetry := false
var _camera_mode := 0
var _cockpit: Camera3D
var _orbit_idle := 0.0
var _camera_clock := 0.0
var _camera_anchor := Vector3.ZERO
var _notice := ""
var _notice_left := 0.0
var _service_pending := false
var _repair_bay: Marker3D
var _fuel_bay: Marker3D


func set_driving_preferences(mode: int, shake: float) -> void:
	driving_mode = mode as Dynamics.Mode
	camera_shake = shake
	for node in get_tree().get_nodes_in_group(&"player_drivable"):
		var vehicle := node as Victoria
		vehicle.dynamics.mode = driving_mode
		if driving_mode == Dynamics.Mode.ARCADE:
			vehicle.engine.automatic = true


func configure(player: Player, car: Victoria, repair_bay: Marker3D, fuel_bay: Marker3D) -> void:
	add_to_group(&"district_driving")
	_player = player
	_car = car
	_original_car = car
	_repair_bay = repair_bay
	_fuel_bay = fuel_bay
	_visual = player.character_visual
	_original_pose = car.global_transform
	_parked_pose = _original_pose
	_car.driver_died.connect(_player.die)
	_player.died.connect(_on_driver_death)

	_follow_arm = SpringArm3D.new()
	_follow_arm.name = "DrivingCameraArm"
	_follow_arm.spring_length = 5.25
	_follow_arm.collision_mask = 1
	_follow_arm.margin = 0.13
	var shape := SphereShape3D.new()
	shape.radius = 0.21
	_follow_arm.shape = shape
	_follow_arm.position = Vector3(0, 1.53, 0.02)
	_follow_arm.rotation.x = deg_to_rad(DEFAULT_CAMERA_PITCH)
	_car.add_child(_follow_arm)
	_follow_arm.add_excluded_object(_car.get_rid())
	_follow_arm.add_excluded_object(_player.get_rid())
	_camera = Camera3D.new()
	_camera.fov = 63.0
	_camera.near = 0.08
	_follow_arm.add_child(_camera)
	_cockpit = Camera3D.new()
	_cockpit.name = "DriverView"
	_cockpit.near = 0.06
	_car.add_child(_cockpit)
	if repair_bay and fuel_bay:
		_build_service_stands()



func _input(event: InputEvent) -> void:
	if not _driving or _player.is_dead or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if event is InputEventMouseMotion:
		_orbit_idle = 3.0
		if _camera_mode == 1:
			_cockpit.rotation.y = clampf(_cockpit.rotation.y - event.screen_relative.x * Player.MOUSE_SENSITIVITY, -1.35, 1.35)
			_cockpit.rotation.x = clampf(_cockpit.rotation.x - event.screen_relative.y * Player.MOUSE_SENSITIVITY, -0.75, 0.75)
			get_viewport().set_input_as_handled()
			return
		_follow_arm.rotation.y = wrapf(
				_follow_arm.rotation.y - event.screen_relative.x * Player.MOUSE_SENSITIVITY, -PI, PI)
		_follow_arm.rotation.x = clampf(
				_follow_arm.rotation.x - event.screen_relative.y * Player.MOUSE_SENSITIVITY,
				deg_to_rad(Player.MIN_CAMERA_PITCH), deg_to_rad(Player.MAX_CAMERA_PITCH))
		# Keep the walking camera's orientation intact while driving.
		get_viewport().set_input_as_handled()


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if _player.is_dead:
		return
	if _driving and _transfer_left <= 0.0 and _vehicle_control(event.physical_keycode):
		get_viewport().set_input_as_handled()
		return
	if event.physical_keycode != KEY_E:
		return
	if _transfer_left > 0.0:
		get_viewport().set_input_as_handled()
		return
	if is_instance_valid(_hijack_request) or is_instance_valid(_mount_after_pull):
		get_viewport().set_input_as_handled()
		return
	if not _driving and not _can_enter() and not _near_traffic():
		return
	_player.interrupt_melee()
	_interaction_pending = true
	get_viewport().set_input_as_handled()


func _physics_process(delta: float) -> void:
	if _driver_death:
		_driver_death = false
		_dismount(_player.global_position)
		_car.reset_drive(_parked_pose)

	_notice_left = maxf(0.0, _notice_left - delta)
	if _service_pending:
		_service_pending = false
		_service()
	if not _driving and Input.is_physical_key_pressed(KEY_G):
		_try_push()
	_update_hijack(delta)
	if _interaction_pending:
		_interaction_pending = false
		if _driving:
			_exit_pending = true
		elif not _mount_after_pull:
			var available := _near_free_car()
			if available:
				_select_car(available)
				if _can_enter() and _entry_clear():
					_mount()
			elif not _hijack_request:
				var target := _near_traffic()
				if target:
					_hijack_request = target
					target.request_service_stop(true)

	if _transfer_left > 0.0:
		_update_transfer(delta)
	elif _driving:
		_player.global_position = _car.global_position
		var handbrake := not _exit_pending and Input.is_action_pressed(&"jump")
		var service_brake := _exit_pending or Input.is_physical_key_pressed(KEY_CTRL)
		_car.set_drive_input(Input.get_axis(&"move_backward", &"move_forward"),
				Input.get_axis(&"move_right", &"move_left"), handbrake, service_brake)
		_visual.position = _car.driver_seat() + Vector3.UP * _car.suspension.attitude.y
		_visual.pose_seated(_car.steering)
		_visual.basis = _car.model.basis * Basis(Vector3.BACK, _car.suspension.attitude.z * 0.65)
		if _exit_pending and _car.dynamics.planar_velocity.length() < 0.15 and _car.is_on_floor():
			_exit_pending = false
			var site := _safe_exit()
			_exit_denied = not site.is_finite()
			if not _exit_denied:
				_stepping_out = true
				if _camera_mode == 1:
					_camera_mode = 0
					_visual.show()
					_camera.make_current()
				_transfer_left = EXIT_DURATION
				_transfer_site = _car.to_local(site)
				_approach_basis = Basis(Vector3.UP, _approach_yaw(_transfer_site))
				_car.set_drive_input(0.0, 0.0, false, true)

	_update_prompt()


func _can_enter() -> bool:
	return _near_free_car() != null


func _on_foot() -> bool:
	return _player.is_physics_processing() and not _player.is_dead and _player.is_on_floor() and _player.equipment.selection_enabled()


func _near_free_car() -> Victoria:
	if not _on_foot():
		return null
	var found: Victoria
	var nearest := ENTRY_DISTANCE * ENTRY_DISTANCE
	for node in get_tree().get_nodes_in_group(&"player_drivable"):
		var vehicle := node as Victoria
		var distance := _player.global_position.distance_squared_to(vehicle.global_position)
		if distance < nearest and not vehicle.has_driver and vehicle.is_on_floor() and vehicle.dynamics.planar_velocity.length() < 0.15:
			found = vehicle
			nearest = distance
	return found


func _near_traffic() -> Agent:
	if not _on_foot():
		return null
	var found: Agent
	var nearest := ENTRY_DISTANCE * ENTRY_DISTANCE
	for node in get_tree().get_nodes_in_group(&"traffic_hijackable"):
		var vehicle := node as Agent
		var distance := _player.global_position.distance_squared_to(vehicle.global_position)
		if distance < nearest and _path_to_vehicle_clear(vehicle):
			found = vehicle
			nearest = distance
	return found


func _select_car(vehicle: Victoria) -> void:
	if _car != vehicle:
		_car.driver_died.disconnect(_player.die)
		_car = vehicle
		_car.driver_died.connect(_player.die)
		_follow_arm.reparent(_car, false)
		_cockpit.reparent(_car, false)
		_follow_arm.clear_excluded_objects()
		_follow_arm.add_excluded_object(_car.get_rid())
		_follow_arm.add_excluded_object(_player.get_rid())
	_parked_pose = _original_pose if vehicle == _original_car else vehicle.global_transform


func _update_hijack(delta: float) -> void:
	if is_instance_valid(_mount_after_pull):
		_pull_left -= delta
		if _pull_left <= 0.0:
			var car := _mount_after_pull
			_mount_after_pull = null
			if _on_foot() and _player.global_position.distance_to(car.global_position) <= ENTRY_DISTANCE and _path_to_vehicle_clear(car):
				_select_car(car)
				_mount()
	if not is_instance_valid(_hijack_request):
		return
	var agent := _hijack_request
	var distance := _player.global_position.distance_to(agent.global_position)
	if not _on_foot() or distance > ENTRY_DISTANCE + 3.1 or not _path_to_vehicle_clear(agent):
		agent.request_service_stop(false)
		_hijack_request = null
		return
	if not agent.stationary() or distance > ENTRY_DISTANCE:
		return
	_hijack_request = null
	var site := _safe_site(agent, [agent.get_rid()])
	if not site.is_finite():
		agent.request_service_stop(false)
		_exit_denied = true
		return
	var traffic_model := agent.get_node("TrafficVictoria") as TrafficVictoria
	var replacement := VICTORIA_SCENE.instantiate() as Victoria
	replacement.name = "TakenVictoria"
	replacement.paint = traffic_model.paint_index
	var pose := agent.global_transform
	traffic_model.release_driver(get_parent() as Node3D, site, _player.global_position)
	vehicle_taken.emit()
	agent.collision_layer = 0
	agent.remove_from_group(&"traffic_hijackable")
	agent.set_physics_process(false)
	agent.queue_free()
	add_child(replacement, true)
	replacement.reset_drive(pose)
	_mount_after_pull = replacement
	_pull_left = 0.38
	_exit_denied = false


func _entry_clear() -> bool:
	return _path_to_vehicle_clear(_car)


func _path_to_vehicle_clear(vehicle: PhysicsBody3D) -> bool:
	var shoulder := Vector3.UP * 0.96
	var route := PhysicsRayQueryParameters3D.create(_player.global_position + shoulder,
			vehicle.global_position + shoulder, 1 | 4 | 8, [vehicle.get_rid(), _player.get_rid()])
	return vehicle.get_world_3d().direct_space_state.intersect_ray(route).is_empty()


func _mount() -> void:
	_player.leave_combat_context()
	_player.equipment.set_suspended(&"transport", true)
	_driving = true
	_exit_denied = false
	_car.set_driver_occupied(true)
	GameAudio.instance.play_event(&"creak", _car, _car.global_position, -4.0, &"Vehicles")
	_player_layer = _player.collision_layer
	_player_mask = _player.collision_mask
	_player.collision_layer = 0
	_player.collision_mask = 0
	_player.velocity = Vector3.ZERO
	_player.set_physics_process(false)
	_visual_transform = _visual.transform
	_visual.reparent(_car)
	_transfer_site = _visual.position
	_approach_basis = _visual.basis.orthonormalized()
	_transfer_left = ENTRY_DURATION
	_car.set_drive_input(0.0, 0.0, false, true)
	_sample_transfer(0.0)
	_visual.reset_physics_interpolation()
	_follow_arm.rotation = Vector3(deg_to_rad(DEFAULT_CAMERA_PITCH), 0.0, 0.0)
	_cockpit.rotation = Vector3.ZERO
	_camera_mode = 0
	_orbit_idle = 0.0
	_camera_anchor = _car.global_position
	_camera.make_current()


func _approach_yaw(site: Vector3) -> float:
	var sideways := site - _car.driver_seat()
	return atan2(-sideways.x, -sideways.z)


func _sample_transfer(progress: float) -> void:
	var seat := _car.driver_seat()
	var side := -1.0 if _transfer_site.x < 0.0 else 1.0
	var step := Vector3(side * 0.74, seat.y * 0.53, seat.z - 0.18)
	var root := _transfer_site.lerp(step, smoothstep(0.0, 0.48, progress))
	_visual.position = root.lerp(seat, smoothstep(0.36, 1.0, progress))
	_visual.basis = _approach_basis.slerp(Basis.IDENTITY, smoothstep(0.12, 0.86, progress))
	_visual.pose_car_transfer(progress, side)


func _update_transfer(delta: float) -> void:
	_transfer_left = maxf(0.0, _transfer_left - delta)
	var duration := EXIT_DURATION if _stepping_out else ENTRY_DURATION
	var progress := _transfer_left / duration
	_sample_transfer(progress if _stepping_out else 1.0 - progress)
	if _transfer_left > 0.0:
		return
	if _stepping_out:
		var site := _safe_site(_car, [_player.get_rid()], [_transfer_site])
		if site.is_finite():
			_dismount(site)
			transport_exited.emit(_car)
		else:
			_stepping_out = false
			_exit_denied = true
			_visual.position = _car.driver_seat()
			_visual.pose_seated()
	else:
		_player.global_position = _car.global_position
		_visual.pose_seated()
		transport_entered.emit(_car)


func _dismount(site: Vector3) -> void:
	_driving = false
	_transfer_left = 0.0
	_stepping_out = false
	_exit_pending = false
	_car.set_drive_input(0.0, 0.0, false)
	_car.set_driver_occupied(false)
	GameAudio.instance.play_event(&"creak", _car, _car.global_position, -6.0, &"Vehicles")
	_visual.show()
	_player.global_position = site
	_player.velocity = Vector3.ZERO
	_player.collision_layer = _player_layer
	_player.collision_mask = _player_mask
	_visual.reparent(_player, false)
	_visual.transform = _visual_transform
	_visual.leave_seat()
	_player.reset_physics_interpolation()
	_player.set_physics_process(true)
	_player.equipment.set_suspended(&"transport", false)
	if not _player.is_dead:
		_player.get_game_camera().make_current()


func _safe_exit() -> Vector3:
	return _safe_site(_car, [_player.get_rid()])


func _safe_site(vehicle: PhysicsBody3D, exclusions: Array[RID], offsets: Array[Vector3] = EXIT_OFFSETS) -> Vector3:
	var space := vehicle.get_world_3d().direct_space_state
	var player_shape := _player.get_node("CollisionShape3D") as CollisionShape3D
	var fit := PhysicsShapeQueryParameters3D.new()
	fit.shape = player_shape.shape
	fit.collision_mask = 1 | 2 | 4 | 8
	fit.exclude = exclusions
	for offset in offsets:
		var beside := vehicle.to_global(offset)
		var floor_ray := PhysicsRayQueryParameters3D.create(beside + Vector3.UP * 0.55,
				beside - Vector3.UP * 0.30, 1, [vehicle.get_rid(), _player.get_rid()])
		var floor_hit := space.intersect_ray(floor_ray)
		if floor_hit.is_empty() or floor_hit.normal.y < 0.83:
			continue
		if absf(floor_hit.position.y - vehicle.global_position.y) > 0.28:
			continue
		var site: Vector3 = floor_hit.position + Vector3.UP * 0.045
		fit.transform = Transform3D(Basis.IDENTITY, site + player_shape.position)
		if not space.intersect_shape(fit, 1).is_empty():
			continue
		var shoulder := Vector3.UP * 0.92
		var side_ray := PhysicsRayQueryParameters3D.create(vehicle.global_position + shoulder, site + shoulder,
				1 | 4 | 8, [vehicle.get_rid(), _player.get_rid()])
		if space.intersect_ray(side_ray).is_empty():
			return site
	return Vector3.INF


func _on_driver_death(_reason: StringName) -> void:
	if _driving:
		_driver_death = true


func current_vehicle() -> Victoria:
	return _car if _driving else null


func _update_prompt() -> void:
	if _driving:
		if _stepping_out:
			hud_hint = "Выход из машины"
		elif _transfer_left > 0.0:
			hud_hint = "Посадка в машину"
		elif _exit_pending:
			hud_hint = "Остановка для выхода"
		elif _exit_denied:
			hud_hint = "Рядом нет безопасного места для выхода"
		elif _notice_left > 0.0:
			hud_hint = _notice
		else:
			var spot := _service_location()
			hud_hint = ["", "U — ремонт", "U — заправка"][spot]
	else:
		if _mount_after_pull:
			hud_hint = "Водитель покидает машину"
		elif _hijack_request:
			hud_hint = "Машина останавливается"
		else:
			var available := _near_free_car()
			if available:
				hud_hint = "E — сесть за управление (%s)" % available.display_name
				if not available.engine.running:
					hud_hint += " · G — толкать (ручник отпущен)"
			elif _near_traffic():
				hud_hint = "Рядом нет места для выхода" if _exit_denied else "E — вытащить водителя"
			else:
				hud_hint = ""
				_exit_denied = false


func _vehicle_control(key: int) -> bool:
	match key:
		KEY_I:
			var was_running := _car.engine.running
			_car.engine.toggle(_car.damage.engine)
			if not was_running and not _car.engine.running:
				GameAudio.instance.play_event(&"action", _car, _car.global_position, -3.0, &"Vehicles")
			_show_notice("Двигатель работает" if _car.engine.running else "Двигатель выключен")
		KEY_H:
			_car.horn()
		KEY_L:
			_show_notice("Фары включены" if _car.toggle_headlights() else "Фары выключены")
		KEY_P:
			if _car.dynamics.planar_velocity.length() < 0.45:
				_car.parking_brake = not _car.parking_brake
		KEY_M:
			if driving_mode != Dynamics.Mode.ARCADE:
				_car.engine.automatic = not _car.engine.automatic
				_show_notice("Автоматические передачи" if _car.engine.automatic else "Ручные передачи · Z / Q")
		KEY_Z, KEY_Q:
			if not _car.engine.automatic:
				_car.engine.shift(1 if key == KEY_Q else -1)
		KEY_V:
			_camera_mode = (_camera_mode + 1) % 3
			_visual.visible = _camera_mode != 1
			if _camera_mode == 1:
				_cockpit.make_current()
			else:
				_camera.make_current()
		KEY_F8:
			telemetry = not telemetry
		KEY_U:
			_service_pending = true
		_:
			return false
	return true


func _process(delta: float) -> void:
	if not _driving:
		return
	_orbit_idle = maxf(0.0, _orbit_idle - delta)
	_camera_clock += delta
	var speed := _car.road_speed_kmh / 3.6
	var speed_fraction := clampf(_car.road_speed_kmh / _car.top_speed_kmh, 0.0, 1.0)
	var shake := (_car.suspension.vibration * speed * 0.004 + _car.damage.impact_pulse * 0.055) * camera_shake
	var sway := sin(_camera_clock * 37.0) * shake
	var weight := 1.0 - exp(-delta * 5.0)
	_camera.fov = lerpf(_camera.fov, 63.0 + speed_fraction * 7.0, weight)
	_follow_arm.spring_length = lerpf(_follow_arm.spring_length, 5.25 + speed_fraction * 0.85
			+ maxf(0.0, _car.dynamics.acceleration.x) * 0.21, weight)
	var car_position := _car.global_position
	_camera_anchor = _camera_anchor.lerp(car_position, 1.0 - exp(-delta * 9.0))
	var lag := (_camera_anchor - car_position).slide(Vector3.UP).limit_length(0.45)
	var local_lag := _car.global_basis.transposed() * lag
	_follow_arm.position = Vector3(sway, 1.53 + sway * 0.6, 0.02) + local_lag
	if _orbit_idle <= 0.0 and _camera_mode != 1:
		var target := clampf(-_car.dynamics.yaw_rate * 0.34 + _car.dynamics.slip_angle * 0.25, -0.65, 0.65)
		if _camera_mode == 2:
			target += 1.13 + sin(_camera_clock * 0.42) * 0.40
		_follow_arm.rotation.y = lerp_angle(_follow_arm.rotation.y, target, weight * 0.54)
		_follow_arm.rotation.x = lerpf(_follow_arm.rotation.x, deg_to_rad(-12.0 if _camera_mode == 2 else DEFAULT_CAMERA_PITCH), weight * 0.54)
	_cockpit.position = _car.driver_seat() + Vector3(sway, 0.58 + _car.suspension.attitude.y, -0.16)
	_cockpit.fov = lerpf(_cockpit.fov, 69.0 + speed_fraction * 5.0, weight)
	_cockpit.rotation.z = _car.suspension.attitude.z * 0.45 + sway * 0.45
	if _camera_mode == 1 and _orbit_idle <= 0.0:
		_cockpit.rotation.x = lerpf(_cockpit.rotation.x, 0.0, weight * 0.5)
		_cockpit.rotation.y = lerpf(_cockpit.rotation.y, 0.0, weight * 0.5)


func _try_push() -> void:
	var vehicle := _near_free_car()
	if not vehicle:
		for node in get_tree().get_nodes_in_group(&"player_drivable"):
			var candidate := node as Victoria
			if candidate.global_position.distance_squared_to(_player.global_position) < ENTRY_DISTANCE * ENTRY_DISTANCE:
				vehicle = candidate
				break
	if not vehicle or not _on_foot() or vehicle.has_driver or vehicle.engine.running or vehicle.parking_brake:
		return
	if _path_to_vehicle_clear(vehicle):
		var direction := (_player.global_position.direction_to(vehicle.global_position)).slide(Vector3.UP).normalized()
		vehicle.push(direction)


func _service_location() -> int:
	if not _repair_bay or not _fuel_bay:
		return 0
	if _car.dynamics.planar_velocity.length() > 0.22:
		return 0
	if _car.global_position.distance_squared_to(GARAGE) <= 7.0 \
			or _car.global_position.distance_squared_to(_repair_bay.global_position) <= 4.41:
		return 1
	if _car.global_position.distance_squared_to(FUEL_STAND) <= 7.0 \
			or _car.global_position.distance_squared_to(_fuel_bay.global_position) <= 4.0:
		return 2
	return 0


func _service() -> void:
	var spot := _service_location()
	if spot == 0:
		_show_notice("Остановитесь у мастерской или у стойки «Бензинъ»")
	elif _car.engine.running:
		_show_notice("Выключите двигатель клавишей I")
	else:
		_car.service_vehicle(spot == 2, spot == 1)
		_show_notice("Бензобак заправлен" if spot == 2 else "Двигатель и колёса отремонтированы")


func _show_notice(message: String) -> void:
	_notice = message
	_notice_left = 3.5


func _build_service_stands() -> void:
	var wood := Geometry.solid_material(Color("#65472e"))
	var brass := Geometry.solid_material(Color("#b98b51"))
	var garage := GARAGE + Vector3.LEFT * 1.4
	var fuel := FUEL_STAND + Vector3.RIGHT * 1.4
	_add_service_sign("Мастерская", garage, Color("#ead2a4"))
	_add_service_sign("Бензинъ", fuel, Color("#ead2a4"))
	Geometry.box(self, "ToolChest", garage + Vector3.UP * 0.31, Vector3(0.42, 0.40, 0.84), wood)
	Geometry.box(self, "ToolChestLatch", garage + Vector3(0.22, 0.40, 0), Vector3(0.025, 0.12, 0.11), brass)
	Geometry.box(self, "PetrolCrate", fuel + Vector3.UP * 0.24, Vector3(0.47, 0.32, 0.57), wood)
	var tin := CylinderMesh.new()
	tin.top_radius = 0.14
	tin.bottom_radius = 0.14
	tin.height = 0.29
	Geometry.mesh_part(self, "PetrolTin", fuel + Vector3.UP * 0.55, tin, brass)
	Geometry.box(self, "TinHandle", fuel + Vector3.UP * 0.71, Vector3(0.16, 0.034, 0.048), wood)


func _add_service_sign(title: String, at: Vector3, color: Color) -> void:
	var signpost := Label3D.new()
	signpost.text = title
	signpost.font_size = 57
	signpost.pixel_size = 0.005
	signpost.modulate = color
	signpost.outline_size = 11
	signpost.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	add_child(signpost)
	signpost.global_position = at + Vector3.UP * 1.62


func telemetry_text() -> String:
	var d := _car.dynamics
	var sus := _car.suspension
	return ("Vx %.2f  Vy %.2f м/с  β %.1f°  ω %.1f°/с
Сцепление П/З %.0f/%.0f Н · нагрузки %.0f %.0f / %.0f %.0f Н
%s / %s · влага %.0f%% · торм. путь %.1f м · %.0f об/мин" %
			[d.longitudinal_speed, d.lateral_speed, rad_to_deg(d.slip_angle), rad_to_deg(d.yaw_rate),
			d.grips[0] + d.grips[1], d.grips[2] + d.grips[3], d.loads[0], d.loads[1], d.loads[2], d.loads[3],
			Surface.NAMES[sus.kinds[0]], Surface.NAMES[sus.kinds[1]], _car.wetness * 100.0,
			d.brake_distance, _car.engine.rpm])
