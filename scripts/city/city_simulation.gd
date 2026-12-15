extends Node

const PLAYER = preload("res://scripts/player/player_controller.gd")
const VenueVisits = preload("res://scripts/city/venue_visits.gd")
const RoadRace = preload("res://scripts/city/road_race.gd")
const Wallet = preload("res://scripts/systems/wallet.gd")
const CarriageService = preload("res://scripts/city/carriage_service.gd")
const Interiors = preload("res://scripts/world/district_interiors.gd")
const CivicRoom = Interiors.CivicRoom
const Roster = preload("res://scripts/city/citizen_roster.gd")
const Citizen = Roster.Citizen
const Profile = Roster.Profile
const Record = preload("res://scripts/city/city_record.gd")
const Reputation = preload("res://scripts/city/reputation_system.gd")
const PedestrianGraph = preload("res://scripts/city/pedestrian_graph.gd")
const Witnesses = preload("res://scripts/city/witness_system.gd")
const Law = preload("res://scripts/city/law_enforcement.gd")
const Economy = preload("res://scripts/city/city_economy.gd")
const Newspaper = preload("res://scripts/city/newspaper_system.gd")
const PetersburgWalk = preload("res://scripts/city/petersburg_walk.gd")
const Events = preload("res://scripts/city/city_event_director.gd")
const CityPanel = preload("res://scripts/city/city_panel.gd")
const Atmosphere = preload("res://scripts/world/district_atmosphere.gd")
const Audio = preload("res://scripts/audio/audio_manager.gd")
const Dialogue = preload("res://resources/city/dialogue.tres")

var record := Record.new()
var reputation := Reputation.new()
var law := Law.new()
var economy := Economy.new()
var newspaper := Newspaper.new()
var walk := PetersburgWalk.new()
var events := Events.new()
var panel := CityPanel.new()
var citizens: Array[Citizen] = []
var patrols: Array[Citizen] = []
var profiles: Dictionary[Citizen, Profile] = {}
var clock: Atmosphere
var player: PLAYER
var world: Node3D
var interiors: Interiors
var cab: CarriageService
var race: RoadRace
var visits := VenueVisits.new()
var _posts: Dictionary[String, Vector3] = {}
var hud: CanvasLayer
var driving: Node
var riding: Node
var pathways := PedestrianGraph.new()
var now := 0
var _last_save := 0
# Keep additional walkers out of mission assignments and scripted patrol rosters.
var _capital_profiles: Dictionary = {}
var _minute_cost := 0
var _minute_peak := 0
var _weather := -1
var _last_activity := -1
var _prompt_elapsed := 0.0
var _target: Citizen
var _page := ""
var _paper_day := -1
var _incident_id := -100
var _cargo: Node3D
var _job_marker: Label3D
var _path_display: MeshInstance3D
var _parcel: MeshInstance3D
var _last_action_time: Dictionary = {}
var _job_vehicle: Node3D
var _last_funds := -1
var _wallet_elapsed := 1.0
var _job_last_position := Vector3.ZERO
var _lab_only := false
var _missions_enabled := true
var _apprehension := 0.0
var _escort_separation := 0.0
var _race_day := 0
var _story_chase: Node


func configure(city: Node3D, explorer: PLAYER, display: CanvasLayer, car: Node, saddle: Node) -> void:
	world = city
	_story_chase = city.get_node_or_null("ConstableChase")
	player = explorer
	hud = display
	driving = car
	riding = saddle
	clock = city.get_node("Lighting")
	_lab_only = city.get_meta(&"city_lab", false)
	_missions_enabled = city.play_opening or _lab_only
	if _lab_only:
		record.path = "user://city_lab.cfg"
	if city.has_meta(&"performance_benchmark"):
		record.readable = false
	else:
		record.load_state()
	if record.data.has("weather"):
		clock.weather = clampi(int(record.data["weather"]), 0, Atmosphere.Weather.size() - 1) as Atmosphere.Weather
	reputation.record = record
	law.record = record
	economy.record = record
	newspaper.record = record
	walk.configure(world, record)
	var saved := int(record.data.get("clock", -1))
	if saved >= 0:
		clock.restore_city_time(saved)
	else:
		clock.day_index = int(record.data.get("start_day", 0))
	now = clock.day_index * 1440 + clock.minute_of_day()
	_last_save = now
	events.next_attempt = maxi(now + 12, int(record.data.get("next_event", now + 22)))
	events.recent = record.data.get_or_add("event_cooldowns", {})
	add_child(events)
	add_child(panel)
	for node in get_tree().get_nodes_in_group(&"street_citizens"):
		if not world.is_ancestor_of(node) or not node is Citizen:
			continue
		if node.is_in_group(&"capital_residents"):
			_capital_profiles[node] = Roster.enroll(node, node.get_parent())
			node.tree_exiting.connect(func(): _capital_profiles.erase(node), CONNECT_ONE_SHOT)
			continue
		var population := _population(node)
		if not population:
			continue
		var profile := Roster.enroll(node, population)
		citizens.append(node)
		profiles[node as Citizen] = profile
		_posts[String(node.name)] = profile.workplace
		if profile.occupation == Roster.JOBS[Roster.Outfit.PATROLMAN]:
			patrols.append(node)
		node.city_assault.connect(_assault)
	interiors = city.get_node("DistrictInteriors")
	cab = CarriageService.new()
	add_child(cab)
	var traffic := city.get_node("DistrictTraffic") as CarriageService.Traffic
	cab.configure(player, traffic, record)
	race = RoadRace.new()
	add_child(race)
	race.configure(traffic)
	race.resolved.connect(_race_resolved)
	player.equipment.set_suspended(&"custody", law.escorting())
	cab.dispatch.connect(func(message: String) -> void: _notice("Извозчик", message))
	_weather = clock.weather
	_update_roster()
	clock.minute_changed.connect(_minute_changed)
	events.resolved.connect(_incident_resolved)
	law.changed.connect(_law_changed)
	law.settled.connect(_law_settled)
	driving.vehicle_taken.connect(func() -> void: _assault(null, player, &"vehicle_theft"))
	player.died.connect(_player_died)
	newspaper.print_due(now)
	_job_marker = Label3D.new()
	_job_marker.pixel_size = 0.009
	_job_marker.font_size = 27
	_job_marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	world.add_child(_job_marker)
	_job_marker.hide()
	_parcel = MeshInstance3D.new()
	var parcel_mesh := BoxMesh.new()
	parcel_mesh.size = Vector3(0.18, 0.075, 0.13)
	parcel_mesh.material = preload("res://scripts/world/district_geometry.gd").solid_material(Color("6b4631"))
	_parcel.mesh = parcel_mesh
	world.add_child(_parcel)
	_parcel.hide()
	if _lab_only:
		_open_lab()
	_build_pathways.call_deferred()


func _build_pathways() -> void:
	var moving_bodies: Array[RID] = []
	for vehicle in get_tree().get_nodes_in_group(CarriageService.Agent.ROAD_GROUP):
		if vehicle is PhysicsBody3D and world.is_ancestor_of(vehicle):
			moving_bodies.append(vehicle.get_rid())
	pathways.build(citizens, world.get_world_3d().direct_space_state, _civic_approaches(), moving_bodies)
	if world.has_meta(&"ap4_street_survey"):
		var survey: Dictionary = world.get_meta(&"ap4_street_survey")
		var space := world.get_world_3d().direct_space_state
		pathways.attach_courts(survey.court_uses,survey.entrances,space)
		var itineraries := preload("res://scripts/city/courtyard_itineraries.gd").connect_residents(citizens,profiles,pathways,survey,space)
		world.set_meta(&"ap4_resident_itineraries",itineraries)
		for npc in citizens:
			if profiles[npc].work_court != &"": _posts[String(npc.name)] = profiles[npc].workplace
		_update_roster()
	law.pathways = pathways


func _civic_approaches() -> PackedVector3Array:
	# Connect the reconstructed western frontage to the existing sidewalk routes.
	var points := PackedVector3Array([
		Vector3(-7, 0, -32), Vector3(-7, 0, -29), Vector3(-7, 0, -26), Vector3(-7, 0, -23),
		Vector3(-4, 0, -20), Vector3(-4, 0, -14), Vector3(-4, 0, -8), Vector3(-4, 0, -2), Vector3(-4, 0, 4),
		Vector3(-10, 0, -29), Vector3(-13, 0, -26),
		Vector3(-4, 0, 19), Vector3(-4, 0, 16), Vector3(-4, 0, 7),
		Vector3(-4, 0, 28), Vector3(-7, 0, 28), Vector3(-10, 0, 25),
		Vector3(2, 0, 28), Vector3(5, 0, 28),
	])
	for z in range(10, 35, 3):
		points.append(Vector3(-1, 0, z))
	for kind in [CivicRoom.Kind.TAVERN, CivicRoom.Kind.SHOP, CivicRoom.Kind.STATION]:
		var door := interiors.venue_door(kind).marker.global_position
		if kind == CivicRoom.Kind.STATION:
			# The old final diagonal (-10,25) touches a masonry corner. Join
			# the actual south-facing landing along its unobstructed apron.
			points.append(Vector3(-7,0,28).lerp(door,.5))
		points.append(door)
	return points


func _population(npc: Node) -> Node3D:
	var parent := npc.get_parent()
	while parent != null and parent != world:
		if parent.name in [&"DistrictCitizenPopulation", &"PalaceSquarePopulation", &"EastBankQuarter", &"PalaceEastResidents"]:
			return parent
		parent = parent.get_parent()
	return null


func _minute_changed(minute: int) -> void:
	var begin := Time.get_ticks_usec()
	var previous := now
	now = clock.day_index * 1440 + minute
	record.data["clock"] = now
	_update_roster()
	reputation.advance(now)
	var printed := newspaper.print_due(now)
	var jumped := now - previous > 12
	var scripted_pursuit := _story_pursuit_active()
	if jumped:
		if events.active:
			events.finish(false)
		events.next_attempt = now + 12
	elif _missions_enabled and not scripted_pursuit:
		events.advance(now, player, citizens, _weather == Atmosphere.Weather.RAIN, _night())
	if not scripted_pursuit:
		law.advance(now, player, patrols, 8.0 if _weather == Atmosphere.Weather.FOG else 22.0)
	if not jumped and now % 7 == 0:
		_street_activity()
	if printed or jumped or now - _last_save >= 30:
		_save()
	_minute_cost = Time.get_ticks_usec() - begin
	_minute_peak = maxi(_minute_peak, _minute_cost)


func _street_activity() -> void:
	var minute := posmod(now, 1440)
	for npc in citizens:
		if not is_instance_valid(npc) or npc.city_at_home or npc.health.is_dead() or not npc.is_on_floor() 				or npc.global_position.distance_squared_to(player.global_position) > 324.0:
			continue
		var profile: Profile = profiles[npc]
		var occupation := profile.occupation
		if occupation == preload("res://resources/city/janitor.tres") and profile.goal == Roster.Schedule.Goal.WORK:
			npc.perform_city_gesture(2.6, false)
			Audio.instance.play_event(&"street_broom", npc, npc.global_position, -4.0, &"World")
			break
		if occupation == preload("res://resources/city/newsboy.tres") and profile.goal == Roster.Schedule.Goal.WORK:
			npc.perform_city_gesture(2.5, true)
			Audio.instance.speak(preload("res://resources/audio/voices/vendor.tres"), &"greeting", npc)
			Audio.instance.play_event(&"paper", npc, npc.global_position + Vector3.UP, -6.0, &"World")
			break
	if minute % 60 < 7 and _last_activity != now / 60:
		_last_activity = now / 60
		for shop in Economy.SHOPS:
			if minute / 60 not in [shop.opens, shop.closes]:
				continue
			var point := _at_post(shop.keeper)
			if point.distance_squared_to(player.global_position) < 225.0:
				Audio.instance.play_event(&"creak", world, point + Vector3.UP, -8.0, &"World")
				break


func _update_roster() -> void:
	var minute := posmod(now, 1440)
	for walker: Citizen in _capital_profiles:
		var start := 330 + posmod(walker.variation_seed*17,145)
		var finish := 1200 + posmod(walker.variation_seed*23,210)
		var resting := (minute < start or minute >= finish) and walker.variation_seed%8 != 0
		if resting:
			walker.set_city_goal(0,1.0,2.1)
		else:
			Roster.update(walker,_capital_profiles[walker],minute,_weather == Atmosphere.Weather.RAIN,_weather == Atmosphere.Weather.FOG)
		walker.update_city_presence(resting)
	for npc in citizens:
		if is_instance_valid(npc):
			var profile: Profile = profiles[npc]
			Roster.update(npc, profile, minute, _weather == Atmosphere.Weather.RAIN, _weather == Atmosphere.Weather.FOG)
			npc.update_city_presence(_night() and profile.goal == Roster.Schedule.Goal.HOME)


func _process(delta: float) -> void:
	if not is_instance_valid(player) or not is_instance_valid(clock):
		return
	_prompt_elapsed += delta
	_wallet_elapsed += delta
	if _prompt_elapsed < 0.24:
		return
	_update_apprehension(_prompt_elapsed)
	_update_escort(_prompt_elapsed)
	_prompt_elapsed = 0.0
	if _weather != clock.weather:
		_weather = clock.weather
		_update_roster()
	_target = _near_citizen(3.2)
	var prompt := ""
	if law.escorting():
		prompt = "Обыск и протокол · F1" if interiors.at_station() else "Следуйте за городовым до участка"
	elif race.opponent or _race_available():
		prompt = "Состязание экипажей с мотором · F1"
	elif is_instance_valid(cab.coach) or cab.candidate():
		prompt = "Извозчик · F1"
	elif interiors.civic_kind() == CivicRoom.Kind.TAVERN:
		prompt = "Заказать обед · F1"
	elif interiors.civic_kind() == CivicRoom.Kind.SHOP:
		prompt = "За прилавком · F1"
	elif events.nearby(player):
		prompt = "%s · F1" % events.active.title
	elif _target:
		prompt = "%s · F1" % profiles[_target].full_name
	elif law.state() >= Law.State.CHECK:
		prompt = "%s · F1" % Law.TITLES[law.state()]
	panel.hint.text = prompt
	visits.update(now, player, interiors, pathways, citizens, profiles)
	if race.opponent and _transport() != race.vehicle:
		race.stop(false, true)
	_update_job()
	_update_walk()
	_refresh_rental_access()
	if _wallet_elapsed >= 1.0:
		_wallet_elapsed = 0.0
		var funds := record.funds()
		if funds != _last_funds:
			_wallet_changed(funds)


func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo or get_tree().paused:
		return
	if event.physical_keycode in [KEY_F1, KEY_F2, KEY_F9]:
		if player.is_dead and event.physical_keycode != KEY_F9:
			return
		get_viewport().set_input_as_handled()
		var next := {KEY_F1: "street", KEY_F2: "paper", KEY_F9: "lab"}
		if panel.frame.visible and _page == next[event.physical_keycode]:
			panel.close()
			return
		_page = next[event.physical_keycode]
		match event.physical_keycode:
			KEY_F1: _open_street()
			KEY_F2: _open_paper()
			KEY_F9: _open_lab()
	elif panel.frame.visible and event.physical_keycode >= KEY_1 and event.physical_keycode <= KEY_9:
		get_viewport().set_input_as_handled()
		var index: int = event.physical_keycode - KEY_1
		if index < panel.buttons.size():
			panel.buttons[index].pressed.emit()


func _near_citizen(distance: float) -> Citizen:
	var winner: Citizen
	for npc in citizens:
		if not is_instance_valid(npc) or npc.city_at_home or npc.health.is_dead() or npc.is_fleeing():
			continue
		var gap := player.global_position.distance_to(npc.global_position)
		if gap < distance and Witnesses.sees(player, npc, distance, -player.global_basis.z):
			distance = gap
			winner = npc
	return winner


func _open_street() -> void:
	_target = _near_citizen(3.2)
	var npc := _target
	var profile: Profile = profiles.get(npc)
	panel.begin(profile.full_name if profile else "На улице")
	panel.line(_money(record.funds()))
	if law.escorting() and interiors.at_station():
		_open_custody()
		return
	if is_instance_valid(cab.coach):
		panel.button("Попросить остановить" if cab.aboard else "Отменить вызов", func() -> void:
			cab.request_exit()
			panel.close())
		if cab.aboard:
			panel.button("Закрыть", panel.close)
			return
	if race.opponent:
		panel.button("Сойти с дистанции", func() -> void:
			race.stop(false, true)
			panel.close())
	elif _race_available():
		panel.button("Вызвать соперника на заезд по Невскому", func() -> void:
			if _race_available() and race.start(_transport()):
				_race_day = now / 1440
				_notice("Заезд по Невскому", "Отметьтесь во всех пяти пунктах и опередите соперника. Приз — 35 коп.")
			else:
				_notice("Заезд по Невскому", "Освободите первую полосу для соперника и оставайтесь у старта.")
			panel.close())
	var carriage := cab.candidate()
	if carriage and not law.escorting():
		panel.button("Окликнуть извозчика · %d коп." % CarriageService.FARE, func() -> void:
			cab.hail(carriage)
			panel.close())
	if law.state() >= Law.State.CHECK and not law.escorting():
		panel.button("Дать объяснение городовому", func() -> void:
			_surrender()
			panel.close())
	if events.nearby(player):
		panel.button(events.active.action, func() -> void:
			if events.nearby(player):
				events.finish(true)
			panel.close())
	if profile:
		panel.line("%s · %s" % [profile.occupation.profession, profile.temperament])
		for index in Dialogue.actions.size():
			panel.button(Dialogue.actions[index], _talk.bind(npc, index))
	for shop in Economy.SHOPS:
		if _near_shop(shop):
			var standing := reputation.standing("trade")
			panel.line("%s · %02d:00–%02d:00" % [shop.title, shop.opens, shop.closes])
			panel.button("%s · %d коп." % [shop.item, economy.price(shop, standing)], _buy.bind(shop))
	if _missions_enabled:
		for job: Dictionary in Economy.JOBS:
			if economy.active_job().is_empty() and _near_post(job.start) and economy.available(job, now / 1440) \
					and reputation.standing("residents") >= -20:
				panel.button("%s · %d коп." % [job.title, job.pay], _accept_job.bind(job))
		_add_cargo_actions()
		if not economy.active_job().is_empty():
			panel.button("Отказаться от поручения", func() -> void:
				record.data.erase("job")
				_save()
				panel.close())
	if panel.buttons.is_empty():
		panel.line("Подойдите к прохожему, лавке или месту происшествия.")
	panel.button("Закрыть", panel.close)


func _story_pursuit_active() -> bool:
	return is_instance_valid(_story_chase) and _story_chase.is_story_pursuit_active()


func _update_apprehension(elapsed: float) -> void:
	if law.escorting() or law.state() < Law.State.PURSUIT or _story_pursuit_active() or player.is_dead \
			or not player.is_physics_processing() or player.interior_location != "" or not law.can_detain(player, 1.65):
		_apprehension = 0.0
		return
	_apprehension += elapsed
	if _apprehension >= 1.2:
		_apprehension = 0.0
		_surrender()


func _surrender() -> void:
	_notice("Городовой", law.surrender(player))
	player.equipment.set_suspended(&"custody", law.escorting())
	if law.escorting():
		_escort_separation = 0.0
		cab.request_exit()
		player.leave_combat_context()


func _update_escort(elapsed: float) -> void:
	if not law.escorting() or interiors.at_station():
		_escort_separation = 0.0
		return
	if is_instance_valid(law.officer) and law.officer.global_position.distance_squared_to(player.global_position) > 324.0:
		_escort_separation += elapsed
	else:
		_escort_separation = 0.0
	if _escort_separation >= 5.0 and law.break_escort(player, now):
		_escort_separation = 0.0
		player.equipment.set_suspended(&"custody", false)
		reputation.spread(profiles[law.officer], -3, now + 9)
		newspaper.note("Из журнала полицейского участка", "Задержанный отстал от конвоя и скрылся.", now, true)
		_save()
	elif player.interior_location == "":
		law.guide_to_station(player, interiors.station_entrance(), patrols)


func _open_custody() -> void:
	panel.begin("Полицейский участок")
	var search: String = record.data["law"].get("search", "")
	if search.is_empty():
		panel.button("Пройти личный обыск", func() -> void:
			if not interiors.at_station() or not law.escorting():
				panel.close()
				return
			var items := PackedStringArray()
			for slot in [PLAYER.Definition.Slot.PISTOL, PLAYER.Definition.Slot.RIFLE, PLAYER.Definition.Slot.KNIFE]:
				var item = player.inventory.weapon_in(slot)
				if item:
					items.append(item.display_name)
			_notice("Полицейский участок", law.search_player(", ".join(items)))
			_open_custody())
	else:
		panel.line(search)
		panel.button("Получить решение по протоколу", func() -> void:
			if interiors.at_station() and law.escorting():
				_notice("Полицейский участок", law.finish_custody())
				_wallet_changed(record.funds())
			panel.close())
	panel.button("Закрыть", panel.close)


func _talk(npc: Citizen, action: int) -> void:
	if not is_instance_valid(npc) or npc.health.is_dead() or not Witnesses.sees(player, npc, 3.5, -player.global_basis.z):
		panel.close()
		return
	var profile: Profile = profiles[npc]
	var trust := reputation.memory(profile) + reputation.standing(profile.occupation.faction)
	trust -= roundi(profile.anxiety * 5.0)
	var rumor := ""
	for article: Dictionary in record.data.get("history", []):
		if article.public and now - int(article.minute) >= (12 if article.get("area", "") ==
				hud._area_at(npc.global_position) else 60):
			rumor = article.result
	var reply := Dialogue.reply(action, trust >= -5, posmod(now, 1440) / 60,
			profile.temperament, hud._area_at(npc.global_position), rumor)
	if action in [5, 6] and now - int(_last_action_time.get(profile.id, -60)) >= 15:
		var change := -4 if action == 6 else (2 if trust < 0 else 0)
		if change:
			_last_action_time[profile.id] = now
			reputation.remember(profile, Dialogue.actions[action], change, now)
			profile.anxiety = minf(1.0, profile.anxiety + 0.5) if action == 6 else maxf(0.0, profile.anxiety - 0.2)
			if action == 6:
				_assault(npc, player, &"threat")
			_save()
	npc.perform_city_gesture(4.0, action != 6, player.global_position)
	Audio.instance.speak(npc.voice_profile, &"greeting" if action != 6 else &"traffic", npc)
	_notice(profile.full_name, reply)
	panel.close()


func _update_walk() -> void:
	if not _missions_enabled:
		return
	if player.is_dead or not player.interior_location.is_empty():
		return
	var site := walk.check_visit(player.global_position)
	if site.is_empty():
		return
	_save()
	_notice("Петербургский вестник", "Открыта заметка: %s · F2" % site.title)
	if panel.frame.visible and _page == "paper" and _paper_day < 0:
		_open_paper()


func _start_walk() -> void:
	if walk.start():
		_save()
	_open_paper()


func _paper_walk() -> void:
	if not _missions_enabled or not walk.available():
		return
	panel.line("Прогулка по Петербургу", 24)
	if not walk.started():
		panel.line("Необязательный маршрут по трём достопримечательностям. У каждой откроется заметка в «Вестнике».", 16)
		panel.button("Начать прогулку", _start_walk)
		return
	var count := walk.visited_count()
	panel.line("Посещено: %d из %d%s" % [
		count, walk.sites.size(), " · Прогулка завершена" if count == walk.sites.size() else ""], 18)
	panel.line("Номера остановок: Esc → Карта. Посещайте их в любом порядке.", 16)
	for index in walk.sites.size():
		var site := walk.sites[index]
		panel.line("%d. %s%s" % [index + 1, site.title, " · Посещено" if walk.visited(site.id) else ""], 19)
		if walk.visited(site.id):
			panel.line(site.note, 16)


func _open_paper(day := -1) -> void:
	_paper_day = day
	panel.begin("Петербургский вестник")
	var latest := newspaper.latest() if day < 0 else newspaper.edition(day)
	if latest.is_empty():
		panel.line("Свежий выпуск появится в шесть часов утра.")
	else:
		panel.line("Утреннее издание · № %d · 1899" % (int(latest.day) + 1))
	if day < 0:
		_paper_walk()
	var columns := panel.columns()
	panel.line("Городская хроника", 24, columns[0])
	columns[0].add_child(preload("res://scripts/city/newspaper_engraving.gd").new())
	var articles: Array = latest.get("articles", [])
	if articles.is_empty():
		panel.line("К сроку набора сообщений о заметных происшествиях не поступило.", 17, columns[0])
	for article: Dictionary in articles:
		panel.line(article.title, 20, columns[0])
		panel.line(article.result, 16, columns[0])
	panel.line("Объявления", 24, columns[1])
	if _missions_enabled:
		panel.line("Заезд с соперником · 35 коп.\nПодъезжайте на автомобиле к началу Невского маршрута.", 16, columns[1])
		for job: Dictionary in Economy.JOBS:
			if economy.available(job, now / 1440):
				var contact := _at_post(job.start)
				panel.line("%s · %d коп.\n%s" % [job.title, job.pay, hud._area_at(contact)], 16, columns[1])
	for purchased in newspaper.owned_editions().slice(-5):
		if int(latest.get("day", -1)) != int(purchased) and not newspaper.edition(int(purchased)).is_empty():
			panel.button("Из собрания · выпуск № %d" % (int(purchased) + 1), _open_paper.bind(int(purchased)))
	if day >= 0:
		panel.button("К свежему выпуску", _open_paper)
	panel.button("Свернуть газету", panel.close)


func _open_lab() -> void:
	panel.begin("City Simulation Lab")
	panel.line("Жителей %d · патрулей %d · обновление %d мкс · пик %d мкс" % [
		citizens.size(), patrols.size(), _minute_cost, _minute_peak])
	panel.line("Узлов пешеходных путей: %d" % pathways.graph.get_point_count())
	panel.line("Свидетелей рядом: %d · %s" % [Witnesses.collect(citizens, player, null,
			_weather == Atmosphere.Weather.FOG, _night()).size(), Law.TITLES[law.state()]])
	panel.button("Время + 1 час", func() -> void:
		clock.advance_city_time(60)
		_open_lab())
	panel.button("Показать / скрыть пешеходные связи", _toggle_path_display)
	panel.button("Сменить погоду", func() -> void:
		clock._next_weather(true)
		_open_lab())
	panel.button("Проверить донесение", func() -> void:
		_assault(null, player, &"threat")
		_open_lab())
	panel.button("Слух о помощи жителям", func() -> void:
		var groups: Dictionary = record.data.get_or_add("reputation", {})
		groups["residents"] = mini(50, reputation.standing("residents") + 5)
		_save()
		_open_lab())
	panel.button("Время × 12 / обычное", func() -> void:
		clock.day_duration = 120.0 if clock.day_duration > 120.0 else 1440.0)
	for definition in events.definitions:
		panel.button(definition.title, func() -> void:
			if events.active:
				events.finish(false)
			var started := events.start(definition, now, player, citizens, true)
			_notice(definition.title, "Запущено" if started else "Нет подходящих участников поблизости")
			panel.close())
	if is_instance_valid(_target):
		var profile: Profile = profiles[_target]
		panel.line("%s · цель %d · %s" % [profile.full_name, profile.goal, profile.destination])
		for index in _target.city_route_size():
			panel.line(str(_target.city_route_point(index)), 14)
	panel.button("Закрыть", panel.close)


func _toggle_path_display() -> void:
	if not is_instance_valid(_path_display):
		_path_display = MeshInstance3D.new()
		_path_display.mesh = pathways.debug_mesh()
		var tint := StandardMaterial3D.new()
		tint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		tint.albedo_color = Color("e6c45f")
		_path_display.material_override = tint
		_path_display.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		world.add_child(_path_display)
	else:
		_path_display.visible = not _path_display.visible


func _assault(victim: Node3D, source: Node3D, reason: StringName) -> void:
	if source != player or now - _incident_id < 2:
		return
	_incident_id = now
	var found := Witnesses.collect(citizens, source, victim, _weather == Atmosphere.Weather.FOG, _night())
	var profile: Profile = profiles.get(victim)
	if profile and reason != &"threat":
		reputation.remember(profile, "нападение", -8, now)
		profile.anxiety = 1.0
	if found.is_empty():
		if profile:
			_save()
		return
	var witness: Citizen = found[0]
	var observer: Profile = profiles[witness]
	reputation.remember(observer, "проступок", -3, now)
	reputation.spread(observer, -2, now + 18)
	law.report(witness, source.global_position, now, reason != &"threat")
	_save()


func report_discharge(source: Node3D) -> void:
	_assault(null, source, &"firearm")


func _incident_resolved(title: String, result: String, public_notice: bool, participant: Node3D, assisted: bool) -> void:
	var site := participant.global_position if is_instance_valid(participant) else events.last_position
	newspaper.note(title, result, now, public_notice, hud._area_at(site))
	if assisted:
		var profile: Profile = profiles.get(participant)
		if profile:
			reputation.remember(profile, "помощь", 6, now)
			if public_notice:
				reputation.spread(profile, 3, now + 15)
		_notice(title, result)
	_save()


func _law_changed(state: int) -> void:
	if state == Law.State.PEACE:
		player.equipment.set_suspended(&"custody", false)
		return
	_notice("Уличный надзор", Law.TITLES[state])
	if is_instance_valid(law.officer):
		Audio.instance.play_event(&"city_whistle", law.officer, law.officer.global_position + Vector3.UP, 0.0, &"World")


func _law_settled(detained: bool, fine: int) -> void:
	var result := "Задержанного отпустили после составления протокола." if detained else "Взыскано %d коп." % fine
	newspaper.note("Из журнала полицейского участка", result, now, true)
	if detained:
		clock.advance_city_time(20)
	_save()


func _player_died(_reason: StringName) -> void:
	race.stop(false, true)
	law.clear()
	panel.close()
	_save()


func _at_post(keeper: String) -> Vector3:
	return _posts.get(keeper, Vector3.INF)


func _near_shop(shop: Economy.Shop) -> bool:
	var place := interiors.civic_kind()
	return (shop.id == "tavern" and place == CivicRoom.Kind.TAVERN) \
			or (shop.id == "grocery" and place == CivicRoom.Kind.SHOP) or _near_post(shop.keeper)


func _near_post(keeper: String, radius := 3.4) -> bool:
	var point := _at_post(keeper)
	if not point.is_finite() or player.global_position.distance_to(point) > radius:
		return false
	var ray := PhysicsRayQueryParameters3D.create(player.global_position + Vector3.UP, point + Vector3.UP, 1)
	var transport := _transport()
	if transport is CollisionObject3D:
		ray.exclude = [transport.get_rid()]
	return world.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func _buy(shop: Economy.Shop) -> void:
	if not _near_shop(shop):
		panel.close()
		return
	var vehicle: Node3D = driving.current_vehicle()
	if shop.id in ["hire", "stable"] and not riding.has_city_rental(shop.id):
		_notice(shop.title, "Весь транспорт разобран.")
		return
	if shop.id in ["hire", "stable"] and _has_rental(shop.id):
		_notice(shop.title, "Ваш прокат оплачен до закрытия.")
		return
	if shop.id == "garage" and not is_instance_valid(vehicle):
		_notice(shop.title, "Подайте автомобиль к мастерской.")
		return
	var edition := int(newspaper.latest().get("day", -1))
	if shop.id == "news" and newspaper.owned_editions().has(edition):
		_open_paper(edition)
		return
	if not economy.buy(shop, posmod(now, 1440), reputation.standing("trade"), now / 1440, edition):
		_notice(shop.title, "Лавка закрыта, в кредите отказано или не хватает денег.")
		return
	match shop.id:
		"grocery", "tavern":
			player.get_node("Health").heal(2 if shop.id == "grocery" else 4)
		"garage":
			vehicle.service_vehicle(true, true)
		"news":
			_wallet_changed(record.funds())
			_open_paper()
			return
		"stable", "hire":
			_refresh_rental_access()
	_wallet_changed(record.funds())
	_notice(shop.title, "Получено · %s" % shop.item)
	panel.close()


func _has_rental(id: String) -> bool:
	return int(record.data.get("rentals", {}).get(id, 0)) > now


func _refresh_rental_access() -> void:
	riding.city_bicycle_rental = _has_rental("hire")
	riding.city_horse_rental = _has_rental("stable")


func _accept_job(job: Dictionary) -> void:
	if _near_post(job.start) and economy.accept(job, now):
		_job_vehicle = null
		if job.get("cargo", false):
			_notice("Поручение принято", "Подгоните автомобиль к отправителю и выберите погрузку через F1.")
		else:
			_notice("Поручение принято", "%s · %s" % [job.title, hud._area_at(_at_post(job.finish))])
	panel.close()


func _race_available() -> bool:
	var vehicle := driving.current_vehicle() as Node3D
	return _missions_enabled and not law.escorting() and race.at_start(vehicle) \
			and int(record.data.get("nevsky_race_day", -1)) != now / 1440


func _race_resolved(won: bool, withdrawn: bool) -> void:
	if withdrawn:
		_notice("Заезд по Невскому", "Заезд прерван.")
		return
	var result := "Соперник прошёл финиш первым."
	if won:
		var receipt := "nevsky_match/%d" % _race_day
		var previous := int(record.data.get("nevsky_race_day", -1))
		record.data["nevsky_race_day"] = _race_day
		if record.commit(func(file: ConfigFile) -> bool: return Wallet.credit_kopecks_once(file, receipt, 35)):
			result = "Вы выиграли состязание и получили 35 коп."
			_wallet_changed(record.funds())
		else:
			record.data["nevsky_race_day"] = previous
			result = "Вы выиграли состязание. Приз пока не удалось записать."
	newspaper.note("Заезд по Невскому", result, now, true, "Невский проспект")
	_notice("Заезд по Невскому", result)
	_save()


func _add_cargo_actions() -> void:
	var active := economy.active_job()
	for job: Dictionary in Economy.JOBS:
		if job.id != active.get("id") or not active.has("cargo_version"):
			continue
		var loaded := active.has("consignment")
		var place: String = job.finish if loaded else job.start
		if _near_post(place, 7.0):
			panel.button("Сдать груз получателю" if loaded else "Погрузить ящики", _act_on_cargo.bind(job))
		return


func _act_on_cargo(job: Dictionary) -> void:
	var active := economy.active_job()
	var vehicle := _transport()
	if active.get("id") != job.id or not is_instance_valid(vehicle) or _transport_kind(vehicle) != job.transport:
		_notice(job.title, "Подгоните автомобиль к месту погрузки или выдачи.")
		panel.close()
		return
	var loaded := active.has("consignment")
	if (vehicle as CharacterBody3D).velocity.length_squared() > 0.25:
		_notice(job.title, "Остановите автомобиль у места передачи груза.")
		panel.close()
		return
	var place: String = job.finish if loaded else job.start
	if not _near_post(place, 7.0):
		panel.close()
		return
	var identity := String(world.get_path_to(vehicle))
	if loaded:
		if active.consignment == identity and float(active.get("travelled", 0.0)) >= 12.0 and economy.complete(job):
			_wallet_changed(record.funds())
			_notice(job.title, "Груз принят. Получено %d коп." % job.pay)
		else:
			_notice(job.title, "Получателю нужен груз на автомобиле, в который его погрузили.")
	else:
		active.consignment = identity
		active.travelled = 0.0
		_job_vehicle = null
		if record.commit():
			_notice(job.title, "Ящики погружены. Доставьте груз по отметке.")
		else:
			active.erase("consignment")
			_notice(job.title, "Погрузку пока не удалось оформить.")
	panel.close()


func _refresh_cargo(active: Dictionary) -> void:
	var assigned := active.has("consignment")
	var vehicle := world.get_node_or_null(NodePath(active.consignment)) as Node3D if assigned else null
	if not is_instance_valid(vehicle):
		if assigned:
			active.erase("consignment")
			active.erase("travelled")
			_job_vehicle = null
			_save()
			_notice("Груз возвращён отправителю", "Подгоните автомобиль к месту погрузки.")
		if is_instance_valid(_cargo):
			_cargo.queue_free()
		_cargo = null
		return
	if is_instance_valid(_cargo) and _cargo.get_parent() == vehicle:
		return
	if is_instance_valid(_cargo):
		_cargo.queue_free()
	var geometry := preload("res://scripts/world/district_geometry.gd")
	_cargo = geometry.group(vehicle, "Consignment", Vector3(0, 0.91, 1.01))
	var boards := preload("res://scripts/world/district_surfaces.gd")
	var wood := boards.make(Color("#9c714a"), boards.Finish.WOOD)
	var rope := geometry.solid_material(Color("#b49a6c"))
	for x in [-0.24, 0.24]:
		geometry.box(_cargo, "Crate", Vector3(x, 0.18, 0), Vector3(0.45, 0.36, 0.48), wood)
		for z in [-0.16, 0.16]:
			geometry.box(_cargo, "Lashing", Vector3(x, 0.366, z), Vector3(0.46, 0.014, 0.038), rope)


func _update_job() -> void:
	if not _missions_enabled:
		return
	var active := economy.active_job()
	_refresh_cargo(active)
	_job_marker.hide()
	_parcel.hide()
	if active.is_empty():
		return
	for job: Dictionary in Economy.JOBS:
		if job.id != active.id:
			continue
		var limit := int(job.get("limit", 0))
		if limit > 0 and now - int(active.accepted) > limit:
			record.data.erase("job")
			_notice("Заезд окончен", "Отведённое время истекло.")
			_save()
			return
		var finding: bool = job.id == "lost" and not active.ready
		var loading: bool = active.has("cargo_version") and not active.has("consignment")
		var place: String = job.start if loading or (job.id == "lost" and not finding) else job.finish
		var destination := _at_post(place)
		if not destination.is_finite():
			return
		_job_marker.text = job.title
		_job_marker.global_position = destination + Vector3.UP * 1.9
		_job_marker.show()
		if finding:
			_parcel.global_position = destination + Vector3(0.22, 0.12, 0.2)
			_parcel.show()
			if _near_post(place, 1.3):
				active.ready = true
				_save()
				_notice(job.title, "Пропажа найдена. Верните её владельцу.")
			return
		if loading:
			return
		var vehicle := _transport()
		if job.transport != "":
			if not is_instance_valid(vehicle) or _transport_kind(vehicle) != job.transport:
				return
			if active.has("consignment") and String(world.get_path_to(vehicle)) != active.consignment:
				return
			var position := vehicle.global_position
			if _job_vehicle == vehicle:
				active["travelled"] = float(active.get("travelled", 0.0)) + minf(8.0, _job_last_position.distance_to(position))
			else:
				_job_vehicle = vehicle
			_job_last_position = position
			if float(active.get("travelled", 0.0)) < 12.0:
				return
		if active.has("cargo_version"):
			return
		if _near_post(place, 6.0 if job.transport != "" else 2.8) and economy.complete(job):
			_wallet_changed(record.funds())
			_notice(job.title, "Получено %d коп." % job.pay)
			if limit:
				var witnesses := Witnesses.collect(citizens, player, null, _weather == Atmosphere.Weather.FOG, _night())
				newspaper.note(job.title, "Участник финишировал за %d мин." % (now - int(active.accepted)),
						now, not witnesses.is_empty(), hud._area_at(destination))
				_save()
		return


func _transport() -> Node3D:
	var vehicle: Node3D = driving.current_vehicle()
	return vehicle if vehicle else riding.mounted_transport()


func _transport_kind(vehicle: Node3D) -> String:
	if vehicle == driving.current_vehicle():
		return "car"
	return "cycle" if vehicle.get("bicycle") else "horse"


func _night() -> bool:
	var minute := posmod(now, 1440)
	return minute < 300 or minute >= 1380


func _wallet_changed(funds: int) -> void:
	_last_funds = funds
	hud.set_city_wallet(_money(funds))


func _money(funds: int) -> String:
	return "%d руб. %02d коп." % [funds / 100, funds % 100]


func _notice(title: String, body: String) -> void:
	hud.post_message(title, body, 4.0)


func _save() -> void:
	record.data["clock"] = now
	record.data["weather"] = clock.weather
	record.data["next_event"] = events.next_attempt
	if record.commit():
		_last_save = now

func _exit_tree() -> void:
	if not citizens.is_empty() and (now != _last_save or not record.data.has("clock")):
		_save()
