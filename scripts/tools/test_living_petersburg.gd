extends SceneTree

const City = preload("res://scripts/city/city_simulation.gd")
const Wallet = preload("res://scripts/systems/wallet.gd")
const Witnesses = preload("res://scripts/city/witness_system.gd")
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	change_scene_to_file("res://scenes/tools/city_simulation_lab.tscn")
	await scene_changed
	var city := current_scene.get_node("CitySimulation") as City
	if not city:
		_expect(false, "Integrated city simulation")
		quit(1)
		return
	city.panel.close()
	city.record.path = OS.get_temp_dir().path_join("living_petersburg_test_%d.cfg" % OS.get_process_id())
	city.record.data.clear()
	city.events.recent = city.record.data.get_or_add("event_cooldowns", {})
	for step in 48:
		await physics_frame
	var clerk := current_scene.get_node("PalaceEastQuarter/PalaceEastResidents/BindersClerk")
	var legacy:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://scripts/tools/fixtures/ap4_legacy_resident_ids.json"))
	_expect(legacy.ids.size()==91 and city.citizens.size()==93 and city.citizens.has(clerk), "All 91 original scheduled identities plus two courtyard tradespeople")
	_expect(city.pathways.graph.get_point_count() > 120, "Pedestrian graph uses authored paths")
	var ids := {}
	for profile: City.Profile in city.profiles.values():
		_expect(not ids.has(profile.id), "Unique identity " + profile.id)
		ids[profile.id] = true
	for saved_id:String in legacy.ids:_expect(ids.has(saved_id),"Original saved resident identity still resolves: "+saved_id)
	for name_text:String in ["NevaYardCarrier","ArtisansErrand"]:
		_expect(ids.has("DistrictCitizenPopulation/CourtyardLanes/"+name_text),"Additional named stable identity: "+name_text)
	var profile: City.Profile = city.profiles.values()[0]
	var schedule := preload("res://resources/city/wealthy.tres")
	_expect(schedule.goal_at(130, 0, false) == City.Roster.Schedule.Goal.HOME, "Night home")
	_expect(schedule.goal_at(500, 0, true) == City.Roster.Schedule.Goal.SHELTER, "Rain shelter")
	_expect(schedule.goal_at(500, 0, false) == City.Roster.Schedule.Goal.WALK, "Dry promenade")
	var from := city.now
	city.events.next_attempt = from + 1441
	for minute in 1440:
		city.clock.advance_city_time(1)
	_expect(city.now == from + 1440, "One complete day through minute_changed")
	_expect(city.newspaper.latest().day == city.clock.day_index or
			city.newspaper.latest().day == city.clock.day_index - 1, "Morning issue")

	var active_nodes := current_scene.get_child_count(true)
	var player := city.player
	var initial := player.global_position
	player.global_position = Vector3(9.4, 0.1, -64.0)
	city.events.next_attempt = city.now
	city.events.advance(city.now, player, city.citizens, false, false)
	_expect(city.events.active != null, "Autonomous incident starts without player interaction")
	if city.events.active:
		city.events.finish(false)
	player.global_position = initial
	var carriages := current_scene.get_node("DistrictTraffic/CarriageFleet").get_children()
	carriages[0].global_position = Vector3(2.2, 0.06, -45.0)
	carriages[1].global_position = Vector3(2.2, 0.06, -50.0)
	for definition in city.events.definitions:
		var started := false
		for attempt in 30:
			started = city.events.start(definition, city.now, player, city.citizens, true)
			if started:
				break
		_expect(started, "Incident starts · " + definition.title)
		if started:
			_expect(is_instance_valid(city.events.marker) and city.events.phase == 1, "Physical incident marker")
			city.events.advance(city.now + definition.duration / 2, player, city.citizens, false, false)
			_expect(city.events.phase == 2, "Incident escalation stage")
			city.events.advance(city.now + definition.duration, player, city.citizens, false, false)
			_expect(not city.events.active, "Incident resolves")
			for attempt in 30:
				if city.events.start(definition, city.now, player, city.citizens, true):
					break
			_expect(city.events.active != null, "Incident can be repeated in lab")
			if city.events.active:
				city.events.finish(true)
				var history: Array = city.record.data.get("history", [])
				_expect(history.back().result == definition.aid, "Assisted outcome differs")
	await process_frame
	await process_frame
	_expect(city.events.get_child_count() == 0 and current_scene.get_child_count(true) == active_nodes,
			"Incident nodes released")
	_expect(not carriages[0]._stop_requested and not carriages[1]._stop_requested, "Traffic resumes")

	city.law.clear()
	player.global_position = Vector3(850, 12, 850)
	city._incident_id = -100
	city.report_discharge(player)
	_expect(city.law.state() == City.Law.State.PEACE, "Unseen offence creates no wanted state")
	var witness: City.Citizen
	for npc in city.citizens:
		if npc.name == "NevskyClerk":
			witness = npc
			break
	player.global_position = witness.global_position + Vector3(0, 0, 1.6)
	var found := Witnesses.collect(city.citizens, player, null, false, false)
	_expect(found.has(witness), "Nearby citizen sees player")
	city._incident_id = -100
	city.report_discharge(player)
	_expect(city.law.state() == City.Law.State.SUSPICION, "Witness report raises suspicion")
	city.law.advance(city.now + 3, player, city.patrols, 22.0)
	_expect(city.law.state() in [City.Law.State.PURSUIT, City.Law.State.SEARCH], "Delayed patrol response")
	city.law.clear()
	city.reputation.remember(profile, "помощь", 5, city.now)
	city.reputation.spread(profile, 3, city.now + 10)
	city.reputation.advance(city.now + 9)
	_expect(city.reputation.memory(profile) >= 5 and city.reputation.standing(profile.occupation.faction) == 0,
			"Memory is immediate and reputation spreads later")
	city.reputation.advance(city.now + 10)
	_expect(city.reputation.standing(profile.occupation.faction) == 3, "Faction reputation")

	city.record.commit(func(file: ConfigFile) -> bool:
		file.set_value("story_fixture", "stage", 4)
		return Wallet.apply_kopecks(file, 100))
	var shop := city.economy.SHOPS[0]
	_expect(not city.economy.buy(shop, 120, 0), "Shop enforces opening hours")
	_expect(city.economy.buy(shop, 600, 0) and city.record.funds() == 93, "Shop debits kopecks")
	var news := city.economy.SHOPS[1]
	var edition := int(city.newspaper.latest().day)
	_expect(city.economy.buy(news, 600, 0, city.now / 1440, edition)
			and not city.economy.buy(news, 600, 0, city.now / 1440, edition),
			"Newspaper purchase adds an edition and charges once")
	_expect(city.newspaper.owned_editions().has(edition), "Edition is in the player's collection")
	var job: Dictionary = city.economy.JOBS[0]
	_expect(city.economy.accept(job, city.now) and city.economy.complete(job), "Job payout")
	_expect(city.record.funds() == 102 and not city.economy.accept(job, city.now), "Job receipt prevents replay")
	city.newspaper.note("Открытый пожар", "Газетчик видел пожар.", city.now, true)
	city.newspaper.note("Тайное дело", "Никто не видел.", city.now, false)
	var next_print := (city.now / 1440 + 1) * 1440 + 360
	city.record.data.erase("issues")
	city.newspaper.print_due(next_print)
	var stories: Array = city.newspaper.latest().articles
	_expect(stories.any(func(a: Dictionary) -> bool: return a.title == "Открытый пожар"), "Public article")
	_expect(not stories.any(func(a: Dictionary) -> bool: return a.title == "Тайное дело"), "Private incident excluded")
	city._save()
	var reload := City.Record.new()
	reload.path = city.record.path
	reload.load_state()
	_expect(reload.data == city.record.data, "City state survives load")
	var file := ConfigFile.new()
	file.load(reload.path)
	_expect(file.get_value("story_fixture", "stage", 0) == 4, "Shared save preserves other sections")
	city.law.clear()
	_expect(City.Record.start_new_city(reload.path) == OK, "Starting new city keeps old shared save readable")
	reload.load_state()
	_expect(not reload.data.has("history") and reload.funds() == 102, "New city starts a new chronicle and keeps wallet")
	DirAccess.remove_absolute(reload.path)
	print("LIVING PETERSBURG: %d failures" % failures)
	quit(int(failures != 0))


func _expect(condition: bool, message: String) -> void:
	if not condition:
		printerr(message)
		failures += 1
