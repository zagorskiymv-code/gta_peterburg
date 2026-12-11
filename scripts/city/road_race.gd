extends Node3D

const Agent = preload("res://scripts/systems/traffic_agent.gd")
const Traffic = preload("res://scripts/systems/district_traffic.gd")
const Victoria = preload("res://scripts/vehicles/traffic_victoria.gd")
const SECTOR := 22.0
const SECTORS := 5
const ENTRY_RADIUS := 13.0
const CHECKPOINT_RADIUS := 5.2

signal resolved(won: bool, withdrawn: bool)

var lane: Path3D
var opponent: Agent
var vehicle: Node3D
var marker: Label3D
var checkpoint := 0
var _remaining := 0.0


func configure(traffic: Traffic) -> void:
	lane = traffic.lanes[&"NevskyToBridge"]
	marker = Label3D.new()
	marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	marker.pixel_size = 0.009
	marker.font_size = 27
	add_child(marker)
	marker.hide()
	set_physics_process(false)


func point(distance: float) -> Vector3:
	return lane.to_global(lane.curve.sample_baked(distance))


func at_start(candidate: Node3D) -> bool:
	return is_instance_valid(candidate) and candidate.global_position.distance_squared_to(point(0)) < ENTRY_RADIUS * ENTRY_RADIUS


func start(candidate: Node3D) -> bool:
	if opponent or not at_start(candidate) or lane.curve.get_baked_length() < SECTOR * SECTORS + 4.0:
		return false
	var start_query := PhysicsShapeQueryParameters3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(2.2, 1.4, 4.6)
	start_query.shape = shape
	start_query.transform.origin = point(2.0) + Vector3.UP * 0.79
	start_query.collision_mask = 2 | 4 | 8
	if not get_world_3d().direct_space_state.intersect_shape(start_query, 1).is_empty():
		return false
	vehicle = candidate
	opponent = Agent.new()
	add_child(opponent)
	opponent.setup(lane, Agent.Profile.AUTOMOBILE, 2.0)
	var model := Victoria.new()
	model.name = "TrafficVictoria"
	model.paint_index = 3
	opponent.add_child(model)
	checkpoint = 1
	_remaining = 75.0
	_move_marker()
	set_physics_process(true)
	return true


func _move_marker() -> void:
	marker.text = "Финиш" if checkpoint == SECTORS else "Контрольная точка %d/%d" % [checkpoint, SECTORS]
	marker.global_position = point(checkpoint * SECTOR) + Vector3.UP * 2.2
	marker.show()


func _physics_process(delta: float) -> void:
	_remaining -= delta
	if not is_instance_valid(vehicle) or _remaining <= 0.0:
		stop(false, true)
		return
	if vehicle.global_position.distance_squared_to(point(checkpoint * SECTOR)) < CHECKPOINT_RADIUS * CHECKPOINT_RADIUS:
		if checkpoint == SECTORS:
			stop(opponent.progress < SECTOR * SECTORS, false)
			return
		checkpoint += 1
		_move_marker()
	if opponent.progress >= SECTOR * SECTORS:
		stop(false, false)


func stop(won: bool, withdrawn: bool) -> void:
	if not is_instance_valid(opponent):
		return
	opponent.queue_free()
	opponent = null
	vehicle = null
	marker.hide()
	set_physics_process(false)
	resolved.emit(won, withdrawn)
