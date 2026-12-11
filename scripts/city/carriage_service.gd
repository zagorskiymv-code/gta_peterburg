extends Node

const Actor = preload("res://scripts/player/player_controller.gd")
const Agent = preload("res://scripts/systems/traffic_agent.gd")
const Traffic = preload("res://scripts/systems/district_traffic.gd")
const Record = preload("res://scripts/city/city_record.gd")
const Wallet = preload("res://scripts/systems/wallet.gd")
const FARE := 8
const BOARDING_RADIUS := 3.8
const SEAT := Vector3(0, 1.12, 1.83)

signal dispatch(message: String)

var player: Actor
var traffic: Traffic
var record: Record
var coach: Agent
var aboard := false
var _remaining := 0.0
var _alighting := false
var _layer := 0
var _mask := 0
var _coach_rid := RID()
var _previous_heading := 0.0
var _sway := 0.0
var _standing_pose := Transform3D.IDENTITY
var _floor := PhysicsRayQueryParameters3D.new()
var _clearance := PhysicsShapeQueryParameters3D.new()


func configure(actor: Actor, fleet: Traffic, ledger: Record) -> void:
	player = actor
	traffic = fleet
	record = ledger
	_floor.collision_mask = 1
	_clearance.shape = (player.get_node("CollisionShape3D") as CollisionShape3D).shape
	set_physics_process(false)
	player.died.connect(_died)


func candidate() -> Agent:
	if not is_instance_valid(traffic) or is_instance_valid(coach) or player.is_dead \
			or not player.is_physics_processing() or player.interior_location != "":
		return null
	var distance := BOARDING_RADIUS * BOARDING_RADIUS
	var nearest: Agent
	for carriage in traffic.carriages:
		if not is_instance_valid(carriage) or not carriage.has_driver() or carriage.city_incident_speed < 1.0 \
				or carriage.at_terminal or carriage.is_queued_for_deletion():
			continue
		var point := carriage.to_global(Vector3(0, 0, 1.16))
		var gap := point.distance_squared_to(player.global_position)
		if gap < distance:
			nearest = carriage
			distance = gap
	return nearest


func hail(requested: Agent) -> void:
	if not is_instance_valid(requested) or requested != candidate():
		return
	coach = requested
	coach.request_service_stop(true)
	_remaining = 8.0
	set_physics_process(true)
	dispatch.emit("Извозчик останавливается. Подойдите к подножке.")


func request_exit() -> void:
	if aboard:
		_alighting = true
		coach.request_service_stop(true)
		dispatch.emit("Извозчик ищет место для остановки.")
	elif is_instance_valid(coach):
		_cancel()


func _physics_process(delta: float) -> void:
	if not aboard:
		_remaining -= delta
		if (_remaining <= 0.0 or not is_instance_valid(coach) or not coach.has_driver()
				or player.is_dead or not player.is_physics_processing() or player.interior_location != ""):
			_cancel()
			return
		if coach.stationary() and _at_step():
			if record.commit(func(file: ConfigFile) -> bool: return Wallet.apply_kopecks(file, -FARE)):
				_board()
			else:
				dispatch.emit("Для поездки нужно %d коп." % FARE)
				_cancel()
		return
	if not is_instance_valid(coach):
		_unseat(player.global_position)
		return
	player.global_position = coach.to_global(SEAT - Vector3.UP)
	var heading := coach.global_rotation.y
	var turn := angle_difference(_previous_heading, heading) / delta
	_sway = move_toward(_sway, clampf(-turn * 0.1, -0.13, 0.13), delta * 0.7)
	_previous_heading = heading
	_place_passenger(delta)
	if coach.at_terminal or not coach.has_driver():
		_alighting = true
	if _alighting and coach.stationary():
		var landing := _landing()
		if landing.is_finite():
			_unseat(landing)
			dispatch.emit("Поездка окончена.")
		elif coach.has_driver() and not coach.at_terminal:
			_alighting = false
			coach.request_service_stop(false)
			dispatch.emit("Здесь тесно для высадки. Попросите остановить дальше.")


func _at_step() -> bool:
	for side in [-1, 1]:
		var step := coach.to_global(Vector3(side * 1.05, 0.05, 1.16))
		if step.distance_squared_to(player.global_position) > 1.75 * 1.75:
			continue
		_floor.from = player.global_position + Vector3.UP * 0.9
		_floor.to = step + Vector3.UP * 0.9
		_floor.exclude = [coach.get_rid(), player.get_rid()]
		if player.get_world_3d().direct_space_state.intersect_ray(_floor).is_empty():
			return true
	return false


func _board() -> void:
	aboard = true
	coach.passenger_occupied = true
	_layer = player.collision_layer
	_mask = player.collision_mask
	player.leave_combat_context()
	player.equipment.set_suspended(&"transport", true)
	player.collision_layer = 0
	player.collision_mask = 0
	player.velocity = Vector3.ZERO
	player.set_physics_process(false)
	_standing_pose = player.character_visual.transform
	player.passenger_view = true
	_coach_rid = coach.get_rid()
	player.spring_arm.add_excluded_object(_coach_rid)
	_previous_heading = coach.global_rotation.y
	_sway = 0.0
	player.global_position = coach.to_global(SEAT - Vector3.UP)
	_place_passenger(0.0)
	player.reset_physics_interpolation()
	player.character_visual.reset_physics_interpolation()
	coach.request_service_stop(false)
	dispatch.emit("Извозчик тронулся. F1 — остановить экипаж.")


func _place_passenger(delta: float) -> void:
	player.character_visual.pose_carriage_passenger(_sway, delta)
	player.character_visual.global_transform = coach.global_transform.translated_local(SEAT)


func _landing() -> Vector3:
	var space := player.get_world_3d().direct_space_state
	_floor.exclude = [player.get_rid(), coach.get_rid()]
	_clearance.exclude = [player.get_rid()]
	_clearance.collision_mask = _mask | 8
	var capsule := player.get_node("CollisionShape3D") as CollisionShape3D
	for offset: Vector3 in [Vector3(-1.7, 0, 1.2), Vector3(1.7, 0, 1.2), Vector3(0, 0, 3.34),
			Vector3(-1.7, 0, 2.7), Vector3(1.7, 0, 2.7)]:
		var point := coach.to_global(offset)
		_floor.from = point + Vector3.UP * 0.55
		_floor.to = point - Vector3.UP * 0.32
		var ground := space.intersect_ray(_floor)
		if ground.is_empty() or ground.normal.y < 0.83:
			continue
		var landing: Vector3 = ground.position + Vector3.UP * 0.04
		_clearance.transform.origin = landing + capsule.position
		_floor.from = coach.to_global(SEAT)
		_floor.to = landing + Vector3.UP * 0.85
		if space.intersect_shape(_clearance, 1).is_empty() and space.intersect_ray(_floor).is_empty():
			return landing
	return Vector3.INF


func _unseat(at: Vector3) -> void:
	aboard = false
	_alighting = false
	player.passenger_view = false
	player.spring_arm.remove_excluded_object(_coach_rid)
	_coach_rid = RID()
	player.character_visual.transform = _standing_pose
	player.character_visual.leave_seat()
	player.collision_layer = _layer
	player.collision_mask = _mask
	player.respawn_at(at)
	player.set_physics_process(true)
	player.equipment.set_suspended(&"transport", false)
	_cancel()


func _cancel() -> void:
	if is_instance_valid(coach):
		coach.passenger_occupied = false
		coach.request_service_stop(false)
	coach = null
	set_physics_process(false)


func _died(_reason: StringName) -> void:
	if aboard:
		_unseat(player.global_position)
	else:
		_cancel()
