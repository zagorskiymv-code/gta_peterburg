extends Node3D

signal transport_entered(vehicle: Node3D)
## Emitted after the car stops and the player successfully steps out.
signal transport_exited(vehicle: Node3D)

const Victoria = preload("res://scripts/vehicles/benz_victoria.gd")
const Player = preload("res://scripts/player/player_controller.gd")
const Agent = preload("res://scripts/systems/traffic_agent.gd")
const TrafficVictoria = preload("res://scripts/vehicles/traffic_victoria.gd")
const VICTORIA_SCENE = preload("res://scenes/vehicles/benz_victoria.tscn")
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


func configure(player: Player, car: Victoria) -> void:
	_player = player
	_car = car
	_original_car = car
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



func _input(event: InputEvent) -> void:
	if not _driving or _player.is_dead or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if event is InputEventMouseMotion:
		_follow_arm.rotation.y = wrapf(
				_follow_arm.rotation.y - event.screen_relative.x * Player.MOUSE_SENSITIVITY, -PI, PI)
		_follow_arm.rotation.x = clampf(
				_follow_arm.rotation.x - event.screen_relative.y * Player.MOUSE_SENSITIVITY,
				deg_to_rad(Player.MIN_CAMERA_PITCH), deg_to_rad(Player.MAX_CAMERA_PITCH))
		# Keep the walking camera's orientation intact while driving.
		get_viewport().set_input_as_handled()


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo or event.physical_keycode != KEY_E:
		return
	if _player.is_dead:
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
		_car.set_drive_input(Input.get_axis(&"move_backward", &"move_forward"),
				Input.get_axis(&"move_right", &"move_left"), handbrake, _exit_pending)
		_visual.pose_seated(_car.steering)
		if _exit_pending and absf(_car.drive_speed) < 0.15 and _car.is_on_floor():
			_exit_pending = false
			var site := _safe_exit()
			_exit_denied = not site.is_finite()
			if not _exit_denied:
				_stepping_out = true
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
		if distance < nearest and not vehicle.has_driver and vehicle.is_on_floor() and absf(vehicle.drive_speed) < 0.15:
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
	_car.set_drive_input(0.0, 0.0, true)
	_car.set_driver_occupied(false)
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
		_player.spring_arm.get_node("Camera3D").make_current()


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
		else:
			hud_hint = ""
	else:
		if _mount_after_pull:
			hud_hint = "Водитель покидает машину"
		elif _hijack_request:
			hud_hint = "Машина останавливается"
		else:
			var available := _near_free_car()
			if available:
				hud_hint = "E — сесть за управление (%s)" % available.display_name
			elif _near_traffic():
				hud_hint = "Рядом нет места для выхода" if _exit_denied else "E — вытащить водителя"
			else:
				hud_hint = ""
				_exit_denied = false
