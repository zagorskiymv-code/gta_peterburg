extends Node3D

const GameAudio = preload("res://scripts/audio/audio_manager.gd")

const Model = preload("res://scripts/vehicles/victoria_model.gd")
const Wardrobe = preload("res://scripts/npc/citizen_wardrobe.gd")
const Citizen = preload("res://scripts/npc/citizen_npc.gd")
const DRIVER := preload("res://scenes/npc/citizen_npc.tscn")
const TrafficAgent = preload("res://scripts/systems/traffic_agent.gd")

var paint_index := 0
var costume_index := 0

var _model: Model
var _driver: Citizen
var _previous: Vector3
var _heading := 0.0
var _steer := 0.0
var _deck_visual := false
var _corrections := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var _visual_time := 0.0
var _visual_travel := 0.0
@onready var _agent := get_parent() as TrafficAgent


func _ready() -> void:
	_model = Model.new()
	_model.has_headlight_beams = false
	_model.name = "VictoriaModel"
	add_child(_model)
	_model.set_paint(paint_index)

	_driver = DRIVER.instantiate()
	_driver.name = "NPCDriver"
	var outfits := [Wardrobe.Outfit.CLERK, Wardrobe.Outfit.MERCHANT, Wardrobe.Outfit.WORKER,
			Wardrobe.Outfit.ELDER, Wardrobe.Outfit.CLERK, Wardrobe.Outfit.MERCHANT]
	_driver.outfit = outfits[costume_index % outfits.size()]
	add_child(_driver)
	_driver.seat_in(get_parent() as PhysicsBody3D, Model.DRIVER_SEAT)
	for mesh: MeshInstance3D in _driver.visual.find_children("*", "MeshInstance3D", true, false):
		if mesh.name not in [&"CoatShoulders", &"CoatTorso", &"Skull", &"BowlerCrown", &"CapCrown"]:
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	_previous = global_position
	_heading = global_rotation.y


func driver() -> Citizen:
	return _driver


func release_driver(ground_parent: Node3D, site: Vector3, danger: Vector3) -> void:
	_driver.exit_vehicle(ground_parent, site, danger)
	_driver = null


func _physics_process(delta: float) -> void:
	var distance := _previous.distance_to(global_position)
	var heading := global_rotation.y
	var yaw := angle_difference(_heading, heading)
	var target := atan((Model.REAR_AXLE - Model.FRONT_AXLE) * yaw / distance) if distance > 0.002 else 0.0
	_steer = lerpf(_steer, clampf(target, -0.57, 0.57), 1.0 - exp(-delta * 8.0))
	_visual_time += delta
	_visual_travel += distance
	if not is_instance_valid(_agent) or _agent.visual_update_due(true) \
			or (is_instance_valid(_driver) and _driver.visual.is_damage_reacting()):
		_model.animate_running_gear(_visual_travel, _steer)
		_align_bridge_tyres()
		if is_instance_valid(_driver) and not _driver.health.is_dead():
			_driver.visual.pose_seated(_steer, _visual_time)
		_visual_time = 0.0
		_visual_travel = 0.0
	_model.set_brake_lights(is_instance_valid(_agent) and _agent.braking)

	var speed := minf(distance / maxf(delta, 0.001), 12.0)
	if GameAudio.instance.audible(global_position, 55.0):
		GameAudio.instance.set_loop(&"wheel", self, minf(speed * 0.016, 0.12), 0.75 + speed * 0.064)
		var running := float(is_instance_valid(_driver) and not _driver.health.is_dead())
		var blend := smoothstep(1.2, 6.0, speed)
		var pulses := lerpf(7.0, 11.0, blend) + maxf(0, speed - 6.0) * 0.37
		GameAudio.instance.set_loop(&"victoria_idle", self, sqrt(1.0 - blend) * 0.095 * running, pulses / 7.0)
		GameAudio.instance.set_loop(&"victoria_low", self, sqrt(blend) * 0.165 * running, pulses / 11.0)
	_previous = global_position
	_heading = heading


func _align_bridge_tyres() -> void:
	if not is_instance_valid(_agent): return
	var section := _agent.bridge_section(_agent.global_transform)
	if section == TrafficAgent.Deck.STREET and not _deck_visual: return
	var inverse_up := global_basis.transposed() * Vector3.UP
	var shift := 0.0
	for i in 4:
		if section != TrafficAgent.Deck.STREET:
			var axle := _model.front_axle() if i < 2 else _model.rear_axle()
			var rest := Vector3(Model.TRACK * (-1 if i % 2 == 0 else 1), _model._radii[i], axle)
			var hub := to_global(rest)
			var deck := _agent.tyre_surface(section, hub.x)
			var n := Vector3(-deck.y, 1, 0).normalized()
			var axle_projection := n.dot(_model._pivots[i].global_basis.x.normalized())
			var tangent_radius := _model._radii[i] * sqrt(maxf(0, 1 - axle_projection * axle_projection))
			_corrections[i] = deck.x + tangent_radius / n.y - hub.y
		else:
			_corrections[i] = 0.0
		shift += _corrections[i] * 0.25
	# The roaming hull keeps its conservative lane clearance; only draw parts
	# and the seated occupant settle. The CPU budget/cadence is unchanged off bridges.
	_model.position = inverse_up * shift
	if is_instance_valid(_driver):
		_driver.position = Model.DRIVER_SEAT + _model.position
	for i in 4:
		var axle := _model.front_axle() if i < 2 else _model.rear_axle()
		_model._pivots[i].position = Vector3(Model.TRACK * (-1 if i % 2 == 0 else 1), _model._radii[i], axle) \
				+ inverse_up * (_corrections[i] - shift)
	_deck_visual = section != TrafficAgent.Deck.STREET
