extends RefCounted

const Citizen = preload("res://scripts/npc/citizen_npc.gd")
const Profile = preload("res://scripts/city/citizen_profile.gd")
const Schedule = preload("res://scripts/city/citizen_schedule.gd")
const Outfit = preload("res://scripts/npc/citizen_wardrobe.gd").Outfit
const JOBS := {
	Outfit.CLERK: preload("res://resources/city/clerk.tres"),
	Outfit.MERCHANT: preload("res://resources/city/merchant.tres"),
	Outfit.WORKER: preload("res://resources/city/worker.tres"),
	Outfit.VENDOR: preload("res://resources/city/vendor.tres"),
	Outfit.PATROLMAN: preload("res://resources/city/officer.tres"),
	Outfit.SENTRY: preload("res://resources/city/soldier.tres"),
	Outfit.ELDER: preload("res://resources/city/wealthy.tres"),
}
const SIDEWALK_JOBS := [
	preload("res://resources/city/newsboy.tres"), preload("res://resources/city/janitor.tres"),
	preload("res://resources/city/lamplighter.tres"), preload("res://resources/city/driver.tres"),
	preload("res://resources/city/beggar.tres"), preload("res://resources/city/dealer.tres"),
]
const GIVEN := ["Алексей", "Иван", "Пётр", "Фёдор", "Николай", "Семён", "Григорий"]
const GIVEN_F := ["Анна", "Вера", "Елизавета", "Мария", "Софья", "Полина", "Варвара"]
const FAMILY := ["Соколов", "Оболенский", "Кузнецов", "Беляев", "Морозов", "Волков", "Зайцев", "Громов", "Рябов", "Павлов", "Орлов"]


static func enroll(npc: Citizen, population: Node3D) -> Profile:
	var profile := Profile.new()
	profile.id = "%s/%s" % [population.name, population.get_path_to(npc)]
	var seed := absi(hash(profile.id))
	var feminine := npc.outfit in [Outfit.TOWNSWOMAN, Outfit.LADY_IN_DRESS, Outfit.LADY_IN_CAPE]
	var family: String = FAMILY[(seed / 7) % FAMILY.size()]
	if feminine:
		family = family.trim_suffix("ий") + "ая" if family.ends_with("ий") else family + "а"
	profile.full_name = "%s %s" % [(GIVEN_F if feminine else GIVEN)[seed % 7], family]
	profile.temperament = ["сдержанный", "общительный", "вспыльчивый"][seed % 3]
	profile.stagger = seed % 41 - 20
	profile.occupation = JOBS.get(npc.outfit, preload("res://resources/city/resident.tres"))
	if npc.citizen_type == Citizen.CitizenType.NOBLE:
		profile.occupation = preload("res://resources/city/wealthy.tres")
	if String(npc.name).begins_with("AvenueWalker"):
		var index := String(npc.name).right(2).to_int()
		if index <= SIDEWALK_JOBS.size():
			profile.occupation = SIDEWALK_JOBS[index - 1]
	if npc.occupation_override:
		profile.occupation = npc.occupation_override
	profile.home = npc.city_route_point(0)
	profile.workplace = npc.city_route_point(npc.city_route_size() - 1)
	return profile


static func update(npc: Citizen, profile: Profile, minute: int, raining: bool, fog: bool) -> void:
	profile.goal = profile.occupation.goal_at(minute, profile.stagger, raining)
	var count := npc.city_route_size()
	var target := 0
	match profile.goal:
		Schedule.Goal.WORK:
			target = -1 if npc.working_round else count - 1
		Schedule.Goal.MEAL:
			target = count / 2
		Schedule.Goal.PATROL, Schedule.Goal.WALK:
			target = -1
	profile.destination = npc.city_route_point(target)
	profile.anxiety = move_toward(profile.anxiety, 0.0, 0.025)
	npc.set_city_goal(target, 1.24 if raining else 1.0, 1.6 if fog else 2.35)
