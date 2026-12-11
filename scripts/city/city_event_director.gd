extends Node3D

signal resolved(title: String, result: String, public_notice: bool, participant: Node3D, assisted: bool)

const Definition = preload("res://scripts/city/city_event_definition.gd")
const Kind = Definition.Kind
const Citizen = preload("res://scripts/npc/citizen_npc.gd")
const Agent = preload("res://scripts/systems/traffic_agent.gd")
const Animal = preload("res://scripts/npc/district_animal.gd")
const Geometry = preload("res://scripts/world/district_geometry.gd")
const Audio = preload("res://scripts/audio/audio_manager.gd")
const MAX_DISTANCE := 53.0
const START_DISTANCE := 14.0
const INTERACTION_DISTANCE := 4.0
const COOLDOWN := 115

var definitions: Array[Definition] = []
var next_attempt := 0
var active: Definition
var marker: Node3D
var actor: Citizen
var partner: Citizen
var responders: Array[Citizen] = []
var plume: CPUParticles3D
var vehicles: Array[Agent] = []
var deadline := 0
var escalation := 0
var observed := false
var last_position := Vector3.ZERO
var phase := 0
var recent: Dictionary = {}
var rng := RandomNumberGenerator.new()


func _ready() -> void:
	for index in Kind.size():
		definitions.append(load("res://resources/city/event_%02d.tres" % index))
	rng.randomize()


func advance(now: int, player: Node3D, roster: Array[Citizen], raining: bool, night: bool) -> void:
	if active:
		if not is_instance_valid(marker) or now >= deadline:
			finish(false)
		else:
			if is_instance_valid(actor) and actor.health.is_dead():
				finish(false)
				return
			if not observed:
				observed = _bystander(marker.global_position, roster)
			if now >= escalation and phase == 1:
				phase = 2
				_escalate(roster)
				_cue()
		return
	if now < next_attempt:
		return
	next_attempt = now + 8
	var order := definitions.duplicate()
	order.shuffle()
	for definition: Definition in order:
		if recent.get(definition.kind, -COOLDOWN) + COOLDOWN > now:
			continue
		if not night and definition.kind == Kind.LAMP_OUT:
			continue
		if (raining or night) and definition.kind in [Kind.MUSICIAN, Kind.MERCHANT]:
			continue
		if start(definition, now, player, roster):
			next_attempt = now + definition.duration + rng.randi_range(17, 30)
			break


func start(definition: Definition, now: int, player: Node3D, roster: Array[Citizen], forced := false) -> bool:
	if active or not definition:
		return false
	var point := Vector3.INF
	var origin := player.global_position
	if definition.kind in [Kind.BREAKDOWN, Kind.COLLISION, Kind.HORSE, Kind.FIRE]:
		var expected := "TrafficVictoria" if definition.kind == Kind.BREAKDOWN else "HorseCarriage"
		for item in get_tree().get_nodes_in_group(Agent.ROAD_GROUP):
			var car := item as Agent
			if not car or not car.has_node(expected) or car._driver_lost or car._stop_requested or car.passenger_occupied:
				continue
			if not _in_range(origin, car.global_position, forced):
				continue
			if vehicles.is_empty():
				point = car.global_position
				vehicles.append(car)
			elif definition.kind == Kind.COLLISION and point.distance_to(car.global_position) < 11.0:
				vehicles.append(car)
				break
		if vehicles.is_empty() or (definition.kind == Kind.COLLISION and vehicles.size() < 2):
			vehicles.clear()
			return false
	else:
		var eligible: Array[Citizen] = []
		for npc in roster:
			if _eligible(npc) and _in_range(origin, npc.global_position, forced):
				eligible.append(npc)
		if eligible.is_empty():
			return false
		actor = eligible[rng.randi_range(0, eligible.size() - 1)]
		point = actor.global_position
		for npc in roster:
			if npc != actor and _eligible(npc) and npc.global_position.distance_to(point) < 13.0:
				partner = npc
				break
		if definition.kind == Kind.CHASE:
			for npc in roster:
				if is_instance_valid(npc) and npc.outfit == Citizen.Wardrobe.Outfit.PATROLMAN 						and not npc.health.is_dead() and npc.global_position.distance_squared_to(point) < 400.0:
					partner = npc
					break
		if not partner and definition.kind in [Kind.QUARREL, Kind.THEFT, Kind.CHASE]:
			actor = null
			return false
	active = definition
	recent[definition.kind] = now
	deadline = now + definition.duration
	escalation = now + definition.duration / 2
	phase = 1
	marker = Node3D.new()
	marker.name = "Incident"
	add_child(marker)
	marker.global_position = point
	if not vehicles.is_empty():
		marker.reparent(vehicles[0], true)
	for car in vehicles:
		if definition.kind == Kind.HORSE:
			car.city_incident_speed = 1.65
		else:
			car.request_service_stop(true)
	if actor:
		actor.perform_city_gesture(minf(8.0, definition.duration * 0.4), definition.kind in [Kind.QUARREL, Kind.MUSICIAN, Kind.LETTER, Kind.BREAD_BASKET, Kind.LAMP_OUT])
	if partner:
		if definition.kind == Kind.THEFT:
			partner.hear_gunshot(point)
		elif definition.kind == Kind.CHASE:
			actor.hear_gunshot(partner.global_position)
			partner.set_city_pursuit(actor.global_position)
		else:
			partner.perform_city_gesture(minf(6.0, definition.duration * 0.4), definition.kind == Kind.QUARREL)
	_add_props()
	observed = _bystander(point, roster)
	_cue()
	return true


func nearby(player: Node3D) -> bool:
	if not active or not is_instance_valid(marker):
		return false
	if player.global_position.distance_to(marker.global_position) > INTERACTION_DISTANCE:
		return false
	var exclusions: Array[RID] = []
	for vehicle in vehicles:
		if is_instance_valid(vehicle):
			exclusions.append(vehicle.get_rid())
	var ray := PhysicsRayQueryParameters3D.create(player.global_position + Vector3.UP,
			marker.global_position + Vector3.UP, 1, exclusions)
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func finish(assisted: bool) -> void:
	if not active:
		return
	var definition := active
	if is_instance_valid(marker):
		last_position = marker.global_position
	active = null
	var result_index := rng.randi_range(0, 1)
	if definition.kind == Kind.FIRE:
		result_index = 1
		for responder in responders:
			if is_instance_valid(responder) and responder.global_position.distance_squared_to(last_position) < 36.0:
				result_index = 0
	if definition.kind == Kind.CHASE and is_instance_valid(actor) and is_instance_valid(partner):
		result_index = int(actor.global_position.distance_squared_to(partner.global_position) > 9.0)
	var outcome := definition.aid if assisted else definition.resolutions[result_index]
	for car in vehicles:
		if is_instance_valid(car):
			car.request_service_stop(false)
			car.city_incident_speed = 1.0
	vehicles.clear()
	if is_instance_valid(marker):
		marker.queue_free()
	marker = null
	for responder in responders:
		if is_instance_valid(responder):
			responder.clear_city_pursuit()
	responders.clear()
	if is_instance_valid(partner) and definition.kind == Kind.CHASE:
		partner.clear_city_pursuit()
	plume = null
	resolved.emit(definition.title, outcome, definition.public_notice and observed, actor, assisted)
	actor = null
	partner = null
	phase = 0


func _escalate(roster: Array[Citizen]) -> void:
	match active.kind:
		Kind.HORSE:
			for car in vehicles:
				if is_instance_valid(car):
					car.city_incident_speed = 1.0
					car.request_service_stop(true)
		Kind.CHASE:
			if is_instance_valid(actor) and is_instance_valid(partner):
				partner.set_city_pursuit(actor.global_position)
		Kind.FIRE:
			for npc in roster:
				if not _eligible(npc) or npc.global_position.distance_squared_to(marker.global_position) > 256.0:
					continue
				var offset := (npc.global_position - marker.global_position).slide(Vector3.UP).normalized() * 3.6
				npc.set_city_pursuit(marker.global_position + offset)
				responders.append(npc)
				if responders.size() >= 2:
					break
			if not responders.is_empty() and is_instance_valid(plume):
				plume.amount = 18
		Kind.MUSICIAN, Kind.QUARREL:
			if is_instance_valid(actor):
				actor.perform_city_gesture(4.0, true)


func _eligible(npc: Citizen) -> bool:
	return is_instance_valid(npc) and npc.visible and npc.can_process() and not npc.city_at_home \
			and not npc.health.is_dead() and not npc.is_fleeing() \
			and npc.citizen_type != Citizen.CitizenType.SOLDIER and npc.is_on_floor()


func _in_range(origin: Vector3, point: Vector3, forced: bool) -> bool:
	if forced:
		return true
	var distance := origin.distance_squared_to(point)
	return distance >= START_DISTANCE * START_DISTANCE and distance <= MAX_DISTANCE * MAX_DISTANCE \
			and absf(origin.y - point.y) < 3.0


func _bystander(point: Vector3, roster: Array[Citizen]) -> bool:
	for npc in roster:
		if npc == actor or npc == partner or not _eligible(npc) or npc.global_position.distance_squared_to(point) > 256.0:
			continue
		var ray := PhysicsRayQueryParameters3D.create(npc.global_position + Vector3.UP * 1.4, point + Vector3.UP * 1.3, 1)
		if get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
			return true
	return false


func _add_props() -> void:
	match active.kind:
		Kind.PURSE, Kind.LETTER, Kind.MERCHANT, Kind.MUSICIAN:
			var size := Vector3(0.18, 0.08, 0.11)
			var color := Color("75452e")
			var position := Vector3(0.35, 0.05, 0.15)
			match active.kind:
				Kind.LETTER:
					color = Color("e6d6aa")
					position = Vector3(0, 1.02, -0.31)
				Kind.MERCHANT:
					size = Vector3(0.50, 0.43, 0.35)
					position.y = 0.22
				Kind.MUSICIAN:
					size = Vector3(0.47, 0.26, 0.16)
					position = Vector3(0, 1.12, -0.38)

			if is_instance_valid(actor):
				marker.rotation.y = actor.rotation.y
			Geometry.box(marker, "IncidentProp", position, size, Geometry.solid_material(color), false)
		Kind.BREAD_BASKET:
			var wicker := preload("res://scripts/world/district_surfaces.gd")
			var basket := CylinderMesh.new()
			basket.top_radius = 0.21
			basket.bottom_radius = 0.15
			basket.height = 0.14
			basket.radial_segments = 12
			Geometry.mesh_part(marker, "WickerBasket", Vector3(0.42, 0.09, 0.28), basket,
					wicker.make(Color("#957047"), wicker.Finish.WOOD))
			var loaf := SphereMesh.new()
			loaf.radius = 0.068
			loaf.height = 0.23
			loaf.radial_segments = 10
			loaf.rings = 5
			var crust := Geometry.solid_material(Color("#a35c2e"))
			for at in [Vector3(0.37, 0.17, 0.28), Vector3(0.59, 0.06, 0.02), Vector3(0.21, 0.062, 0.52)]:
				Geometry.mesh_part(marker, "BreadLoaf", at, loaf, crust).rotation_degrees.z = 82.0
		Kind.LAMP_OUT:
			var brass := Geometry.solid_material(Color("#70603f"))
			var glass := Geometry.solid_material(Color("#66635c"))
			var at := Vector3(0.35, 0.07, 0.20)
			Geometry.box(marker, "LanternFoot", at, Vector3(0.16, 0.045, 0.16), brass)
			Geometry.box(marker, "LanternGlass", at + Vector3.UP * 0.10, Vector3(0.12, 0.17, 0.12), glass)
			Geometry.box(marker, "LanternCap", at + Vector3.UP * 0.21, Vector3(0.17, 0.05, 0.17), brass)
			for x in [-0.063, 0.063]:
				for z in [-0.063, 0.063]:
					Geometry.box(marker, "LanternStile", at + Vector3(x, 0.105, z), Vector3(0.018, 0.19, 0.018), brass)
		Kind.DOG:
			var dog := Animal.new()
			dog.configure(marker.global_position + Vector3(0.55, 0, 0.55), false,
					Color("8c6042"), Color("e7d0ac"), 2.4, 1899)
			marker.add_child(dog)
			dog.top_level = true
			dog.global_position = marker.global_position + Vector3(0.55, 0, 0.55)
		Kind.FIRE, Kind.BREAKDOWN:
			plume = CPUParticles3D.new()
			plume.position = Vector3(0, 1.25, 1.7)
			plume.amount = 32
			plume.lifetime = 1.65
			plume.direction = Vector3.UP
			plume.gravity = Vector3.UP * 0.55
			plume.initial_velocity_min = 0.25
			plume.initial_velocity_max = 0.8
			plume.scale_amount_min = 0.55
			plume.scale_amount_max = 1.35
			var mesh := SphereMesh.new()
			mesh.radius = 0.14
			mesh.height = 0.28
			mesh.material = Geometry.solid_material(Color("e78b33") if active.kind == Kind.FIRE else Color("787572"))
			plume.mesh = mesh
			marker.add_child(plume)


func _cue() -> void:
	if not is_instance_valid(marker):
		return
	var sound := &"scuff"
	match active.kind:
		Kind.BREAKDOWN, Kind.COLLISION, Kind.MERCHANT:
			sound = &"action"
		Kind.CHASE, Kind.FIRE:
			sound = &"city_whistle"
		Kind.HORSE:
			sound = &"bell"
		Kind.MUSICIAN:
			sound = &"street_fiddle"
	Audio.instance.play_event(sound, marker, marker.global_position + Vector3.UP, -4.0, &"World")
	if is_instance_valid(actor):
		Audio.instance.speak(actor.voice_profile, &"traffic" if phase == 1 else &"greeting", actor)


func _exit_tree() -> void:
	for car in vehicles:
		if is_instance_valid(car):
			car.request_service_stop(false)
			car.city_incident_speed = 1.0
	if is_instance_valid(marker) and marker.get_parent() != self:
		marker.queue_free()
