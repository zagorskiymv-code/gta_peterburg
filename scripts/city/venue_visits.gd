extends RefCounted

const Interiors = preload("res://scripts/world/district_interiors.gd")
const Graph = preload("res://scripts/city/pedestrian_graph.gd")
const Roster = preload("res://scripts/city/citizen_roster.gd")

var guest: Roster.Citizen
var _venue: Interiors.Portal
var _route := PackedVector3Array()
var _step := 0
var _until := 0
var _next_attempt := 0
var _inside := false


func update(now: int, player: Node3D, interiors: Interiors, graph: Graph,
		citizens: Array[Roster.Citizen], profiles: Dictionary) -> void:
	if is_instance_valid(guest):
		_advance(now, interiors)
		return
	if now < _next_attempt:
		return
	_next_attempt = now + 5
	var hour := posmod(now, 1440) / 60
	var kind := Interiors.CivicRoom.Kind.TAVERN if hour >= 12 and hour < 15 else Interiors.CivicRoom.Kind.SHOP
	if hour >= 21 or hour < 9:
		return
	var door := interiors.venue_door(kind)
	var point := door.marker.global_position
	if not interiors.is_venue_open(door) and player.global_position.distance_squared_to(point) > 1600.0:
		return
	var space := player.get_world_3d().direct_space_state
	for npc in citizens:
ф		if not npc.can_visit_city_venue() or npc.global_position.distance_squared_to(point) > 625.0:
			continue
		var profile: Roster.Profile = profiles[npc]
		var goal := profile.goal
		if goal != Roster.Schedule.Goal.WALK and goal != Roster.Schedule.Goal.MEAL:
			continue
		var route := graph.route(npc.global_position, point, space)
		if route.is_empty():
			continue
		guest = npc
		_venue = door
		_step = 0
		_route = route
		_until = now + 18
		_inside = false
		return


func _advance(now: int, interiors: Interiors) -> void:
	if _inside:
		var open := interiors.is_venue_open(_venue)
		if guest.visible != open:
			guest.visible = open
			guest.process_mode = Node.PROCESS_MODE_INHERIT if open else Node.PROCESS_MODE_DISABLED
		if guest.health.is_dead():
			guest.visible = true
			guest.process_mode = Node.PROCESS_MODE_INHERIT
			guest = null
		elif now >= _until and interiors.end_visit(_venue, guest):
			_finish(now)
		return
	if now >= _until or guest.health.is_dead() or guest.is_fleeing() or (guest.combat and guest.combat.is_active()):
		_finish(now)
		return
	var door := _venue.marker.global_position
	if guest.global_position.distance_squared_to(door) < 1.65:
		interiors.begin_visit(_venue, guest)
		_inside = true
		_until = now + 24
		return
	while _step < _route.size() and guest.global_position.distance_squared_to(_route[_step]) < 1.35:
		_step += 1
	guest.set_city_pursuit(_route[_step] if _step < _route.size() else door, 1.32)


func _finish(now: int) -> void:
	guest.clear_city_pursuit()
	guest = null
	_next_attempt = now + 12
