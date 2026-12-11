extends RefCounted

signal changed(state: int)
signal settled(detained: bool, fine: int)

const Citizen = preload("res://scripts/npc/citizen_npc.gd")
const Pathways = preload("res://scripts/city/pedestrian_graph.gd")
const Witnesses = preload("res://scripts/city/witness_system.gd")
const Record = preload("res://scripts/city/city_record.gd")
const Wallet = preload("res://scripts/systems/wallet.gd")

enum State { PEACE, SUSPICION, CHECK, PURSUIT, SEARCH }
const TITLES := ["Спокойствие", "Подозрение", "Проверка городовым", "Розыск и преследование", "Усиленный розыск"]
var record: Record
var officer: Citizen
var pathways: Pathways
var _route_target := Vector3.INF
var _route := PackedVector3Array()
var _step := 0


func state() -> int:
	return int(record.data.get("law", {}).get("state", State.PEACE))


func report(witness: Citizen, point: Vector3, minute: int, serious: bool) -> void:
	if not is_instance_valid(witness) or escorting():
		return
	var current: Dictionary = record.data.get("law", {})
	if state() >= State.PURSUIT:
		if state() == State.PURSUIT:
			_transition(State.SEARCH, point, minute + 26, point, true)
		return
	if state() == State.SUSPICION and int(current.get("at", 0)) > minute:
		serious = serious or bool(current.get("serious", false))
	_transition(State.SUSPICION, point, minute + 2, witness.global_position, serious)


func advance(minute: int, player: Node3D, patrols: Array[Citizen], sight: float) -> void:
	if state() == State.PEACE or escorting():
		return
	var notice: Dictionary = record.data["law"]
	var point: Vector3 = notice.point
	var previous := officer
	officer = null
	var distance := 55.0
	for patrol in patrols:
		if not is_instance_valid(patrol) or patrol.health.is_dead():
			continue
		var gap := patrol.global_position.distance_to(point)
		if gap < distance:
			distance = gap
			officer = patrol
	if is_instance_valid(previous) and previous != officer:
		previous.clear_city_pursuit()
		_route_target = Vector3.INF
	var seen := is_instance_valid(officer) and Witnesses.sees(officer, player, sight, -officer.global_basis.z)
	if state() == State.SUSPICION and minute >= int(notice.at):
		_transition(State.PURSUIT if notice.serious else State.CHECK, point, minute + 14, notice.origin, notice.serious)
	elif state() >= State.CHECK and seen:
		notice.point = player.global_position
		notice.at = minute + (18 if state() == State.SEARCH else 10)
		if state() == State.CHECK and officer.global_position.distance_to(player.global_position) > 5.0:
			_transition(State.PURSUIT, notice.point, minute + 13, notice.origin, notice.serious)
	elif minute >= int(notice.at):
		if state() == State.PURSUIT:
			_transition(State.SEARCH, point, minute + 12, notice.origin, notice.serious)
		else:
			clear()
	if state() >= State.CHECK and is_instance_valid(officer):
		var target: Vector3 = record.data["law"].point
		if not seen and state() == State.SEARCH:
			var angle := float(minute % 8) * TAU / 8.0
			target += Vector3(cos(angle), 0.0, sin(angle)) * 5.0
		_follow(target, seen)


func _follow(target: Vector3, seen: bool, pace := 2.45) -> void:
	if pathways and (not _route_target.is_finite() or _route_target.distance_squared_to(target) > 16.0):
		_route_target = target
		_step = 0
		_route = pathways.route(officer.global_position, target, officer.get_world_3d().direct_space_state)
	while _step < _route.size() and officer.global_position.distance_squared_to(_route[_step]) < 1.5:
		_step += 1
	if _step < _route.size() and (not seen or officer.global_position.distance_squared_to(target) > 64.0):
		officer.set_city_pursuit(_route[_step], pace)
	else:
		officer.set_city_pursuit(target, pace)


func escorting() -> bool:
	return record.data.get("law", {}).get("escort", false)


func can_detain(player: Node3D, radius: float) -> bool:
	return is_instance_valid(officer) and not officer.health.is_dead() \
			and Witnesses.sees(officer, player, radius, -officer.global_basis.z)


func surrender(player: Node3D) -> String:
	if state() < State.CHECK or escorting() or not can_detain(player, 3.5):
		return "Для объяснения подойдите к городовому."
	var notice: Dictionary = record.data["law"]
	notice.escort = true
	if not record.commit():
		notice.erase("escort")
		return "Протокол пока не внесён."
	_route_target = Vector3.INF
	return "Вы задержаны. Следуйте за городовым до участка."


func guide_to_station(player: Node3D, station: Vector3, patrols: Array[Citizen]) -> void:
	if not is_instance_valid(officer) or officer.health.is_dead():
		var closest := INF
		officer = null
		for patrol in patrols:
			if is_instance_valid(patrol) and not patrol.health.is_dead():
				var distance := patrol.global_position.distance_squared_to(player.global_position)
				if distance < closest:
					closest = distance
					officer = patrol
		_route_target = Vector3.INF
	if not officer:
		return
	var distance := officer.global_position.distance_squared_to(player.global_position)
	if distance > 196.0:
		_follow(player.global_position, false)
	elif distance > 25.0:
		officer.set_city_pursuit(officer.global_position)
	else:
		_follow(station, false, 1.23)


func break_escort(player: Node3D, minute: int) -> bool:
	var notice: Dictionary = record.data["law"]
	var point := player.global_position
	record.data["law"] = {"state": State.SEARCH, "point": point, "at": minute + 26, "origin": notice.origin, "serious": true}
	if not record.commit():
		record.data["law"] = notice
		return false
	_route_target = Vector3.INF
	changed.emit(State.SEARCH)
	return true


func search_player(item_name: String) -> String:
	var notice: Dictionary = record.data["law"]
	var previous: Variant = notice.get("search", null)
	var result := "Обнаружено при вас: %s. Вещи внесены в протокол." % item_name if item_name != "" \
			else "При личном обыске оружия не обнаружено."
	notice.search = result
	if record.commit():
		return result
	if previous == null:
		notice.erase("search")
	else:
		notice.search = previous
	return "Запись обыска не удалось сохранить."


func finish_custody() -> String:
	var old: Dictionary = record.data["law"]
	if not old.has("search"):
		return "Сначала дождитесь личного обыска."
	var fine := 40 if old.serious else 15
	record.data.erase("law")
	var charged := record.funds() >= fine
	var saved := record.commit(func(file: ConfigFile) -> bool: return Wallet.apply_kopecks(file, -fine)) if charged else record.commit()
	if not saved:
		record.data["law"] = old
		return "Протокол пока не внесён."
	_release()
	changed.emit(State.PEACE)
	settled.emit(not charged, fine if charged else 0)
	return "Взыскано %d коп. Вы свободны." % fine if charged else "После составления протокола вы свободны."


func clear() -> void:
	record.data.erase("law")
	_release()
	changed.emit(State.PEACE)


func _release() -> void:
	if is_instance_valid(officer):
		officer.clear_city_pursuit()
	officer = null
	_route_target = Vector3.INF
	_route.clear()


func _transition(next: int, point: Vector3, expires: int, origin: Vector3, serious: bool) -> void:
	var previous := state()
	record.data["law"] = {"state": next, "point": point, "at": expires, "origin": origin, "serious": serious}
	if next != previous:
		changed.emit(next)
