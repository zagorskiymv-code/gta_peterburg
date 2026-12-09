extends RefCounted

const Record = preload("res://scripts/city/city_record.gd")
const Profile = preload("res://scripts/city/citizen_profile.gd")
const FACTIONS := ["residents", "trade", "workers", "society", "law", "underworld"]

var record: Record


func standing(faction: String) -> int:
	return int(record.data.get("reputation", {}).get(faction, 0))


func memory(profile: Profile) -> int:
	return int(record.data.get("memories", {}).get(profile.id, {}).get("trust", 0))


func remember(profile: Profile, act: String, change: int, minute: int) -> void:
	var memories: Dictionary = record.data.get_or_add("memories", {})
	memories[profile.id] = {"trust": clampi(memory(profile) + change, -20, 20), "act": act, "minute": minute}


func spread(profile: Profile, change: int, at: int) -> void:
	var queue: Array = record.data.get_or_add("rumors", [])
	if queue.size() < 32:
		queue.append({"faction": profile.occupation.faction, "change": change, "at": at})


func advance(minute: int) -> void:
	var queue: Array = record.data.get_or_add("rumors", [])
	var reputation: Dictionary = record.data.get_or_add("reputation", {})
	for index in range(queue.size() - 1, -1, -1):
		var rumor: Dictionary = queue[index]
		if int(rumor.at) > minute:
			continue
		var faction: String = rumor.faction
		reputation[faction] = clampi(standing(faction) + int(rumor.change), -50, 50)
		queue.remove_at(index)
