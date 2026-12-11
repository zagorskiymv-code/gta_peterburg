extends RefCounted

const Record = preload("res://scripts/city/city_record.gd")
const Wallet = preload("res://scripts/systems/wallet.gd")
const Shop = preload("res://scripts/city/shop_definition.gd")
const SHOPS := [
	preload("res://resources/city/shop_grocery.tres"), preload("res://resources/city/shop_news.tres"),
	preload("res://resources/city/shop_tavern.tres"), preload("res://resources/city/shop_stable.tres"),
	preload("res://resources/city/shop_garage.tres"), preload("res://resources/city/shop_hire.tres"),
]
const JOBS := [
	{"id": "letter", "title": "Доставить письмо", "start": "NevskyClerk", "finish": "SingerClerk", "pay": 12, "transport": ""},
	{"id": "cargo", "title": "Перевезти груз", "start": "WarehouseWorker", "finish": "WarehouseClerk", "pay": 28, "transport": "car", "cargo": true},
	{"id": "cab", "title": "Подать экипаж", "start": "SouthSideClerk", "finish": "SouthSideElder", "pay": 22, "transport": "horse"},
	{"id": "stall", "title": "Доставить припасы к прилавку", "start": "MarketVendor", "finish": "WestStallKeeper", "pay": 14, "transport": ""},
	{"id": "cloth", "title": "Доставить ящики с сукном", "start": "NevskyClerk", "finish": "MarketVendor", "pay": 32, "transport": "car", "cargo": true},
	{"id": "account_book", "title": "Передать книгу счетов", "start": "QuayClerk", "finish": "WarehouseClerk", "pay": 19, "transport": ""},
	{"id": "lost", "title": "Разыскать пропажу", "start": "QuayClerk", "finish": "InnerQuayWalker", "pay": 17, "transport": ""},
	{"id": "auto_race", "title": "Автомобильный заезд на время", "start": "NevskyClerk", "finish": "NevskyGentleman", "pay": 35, "transport": "car", "limit": 58},
	{"id": "cycle_race", "title": "Велосипедный заезд на время", "start": "SouthSideClerk", "finish": "SouthSideElder", "pay": 25, "transport": "cycle", "limit": 43},
]

var record: Record


func price(shop: Shop, standing: int) -> int:
	return maxi(1, roundi(shop.price * (1.0 - clampf(standing * 0.006, -0.25, 0.25))))


func buy(shop: Shop, minute: int, standing: int, day := 0, edition := -1) -> bool:
	if minute < shop.opens * 60 or minute >= shop.closes * 60 or standing < -32:
		return false
	var editions: Array = record.data.get_or_add("owned_editions", [])
	if shop.id == "news":
		if edition < 0 or editions.has(edition):
			return false
		editions.append(edition)
	var sales: Dictionary = record.data.get_or_add("purchases", {})
	var previous := int(sales.get(shop.id, 0))
	var rentals: Dictionary = record.data.get_or_add("rentals", {})
	var expiry := int(rentals.get(shop.id, 0))
	if shop.id in ["stable", "hire"]:
		rentals[shop.id] = day * 1440 + shop.closes * 60
	sales[shop.id] = previous + 1
	if record.commit(func(file: ConfigFile) -> bool: return Wallet.apply_kopecks(file, -price(shop, standing))):
		return true
	if shop.id == "news":
		editions.pop_back()
	sales[shop.id] = previous
	rentals[shop.id] = expiry
	return false


func active_job() -> Dictionary:
	return record.data.get("job", {})


func receipt(job: Dictionary, day: int) -> String:
	return "%s/%d" % [job.id, day]


func available(job: Dictionary, day: int) -> bool:
	return not record.data.get("completed_jobs", []).has(receipt(job, day))


func accept(job: Dictionary, now: int) -> bool:
	if not active_job().is_empty() or not available(job, now / 1440):
		return false
	record.data["job"] = {"id": job.id, "accepted": now, "ready": false}
	if job.get("cargo", false):
		record.data["job"]["cargo_version"] = 1
	if record.commit():
		return true
	record.data.erase("job")
	return false


func complete(job: Dictionary) -> bool:
	var previous := active_job()
	var key := receipt(job, int(previous.accepted) / 1440)
	var completed: Array = record.data.get_or_add("completed_jobs", [])
	completed.append(key)
	record.data.erase("job")
	if record.commit(func(file: ConfigFile) -> bool: return Wallet.credit_kopecks_once(file, key, job.pay)):
		while completed.size() > 64:
			completed.pop_front()
		return true
	completed.pop_back()
	record.data["job"] = previous
	return false
