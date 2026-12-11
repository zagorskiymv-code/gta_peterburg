extends RefCounted

const Record = preload("res://scripts/city/city_record.gd")
const DATA_KEY := "petersburg_walk"
const VISIT_RADIUS := 5.0
const STOPS := [
	{"id": "isaac_cathedral", "title": "Исаакиевский собор",
		"path": "Landmarks/SaintIsaacsCathedral", "approach": Vector3(0, 0, 30),
		"note": "Собор по проекту Огюста Монферрана освятили в 1858 году. С площади видны гранитные колонны портика и золочёный купол."},
	{"id": "winter_palace", "title": "Зимний дворец",
		"path": "Landmarks/WinterPalace", "approach": Vector3(0, 0, 15),
		"note": "Дворец построен по проекту Бартоломео Растрелли. Со стороны площади его барочный фасад легко узнать по длинному ряду колонн."},
	{"id": "alexander_column", "title": "Александровская колонна",
		"path": "Landmarks/PalaceSquare/AlexanderColumn", "approach": Vector3(0, 0, 5),
		"note": "Колонну открыли в 1834 году в память о победе над Наполеоном. Гранитный монолит венчает фигура ангела с крестом."},
]

var sites: Array[Dictionary] = []
var _record: Record


func configure(world: Node3D, record: Record) -> void:
	_record = record
	sites.clear()
	for stop: Dictionary in STOPS:
		var landmark := world.get_node_or_null(stop.path) as Node3D
		if landmark:
			var site := stop.duplicate()
			site["position"] = landmark.to_global(stop.approach)
			sites.append(site)


func available() -> bool:
	return sites.size() == STOPS.size()


func started() -> bool:
	return bool(_state().get("started", false))


func start() -> bool:
	if not available() or started():
		return false
	_record.data[DATA_KEY] = {"started": true, "visited": []}
	return true


func visited(id: String) -> bool:
	return _visits().has(id)


func visited_count() -> int:
	var count := 0
	var visits := _visits()
	for site in sites:
		if visits.has(site.id):
			count += 1
	return count


func check_visit(position: Vector3) -> Dictionary:
	if not available() or not started():
		return {}
	var visits := _visits()
	for site in sites:
		if visits.has(site.id):
			continue
		var offset: Vector3 = position - site.position
		if absf(offset.y) <= 3.0 and Vector2(offset.x, offset.z).length_squared() <= VISIT_RADIUS * VISIT_RADIUS:
			visits.append(site.id)
			_record.data[DATA_KEY] = {"started": true, "visited": visits}
			return site
	return {}


func map_stops() -> Array[Dictionary]:
	var pins: Array[Dictionary] = []
	if not available() or not started():
		return pins
	var visits := _visits()
	for index in sites.size():
		var site := sites[index]
		pins.append({"position": site.position, "visited": visits.has(site.id), "number": index + 1})
	return pins


func _state() -> Dictionary:
	if not _record:
		return {}
	var state: Variant = _record.data.get(DATA_KEY, {})
	return state if state is Dictionary else {}


func _visits() -> Array:
	var visits: Variant = _state().get("visited", [])
	return visits if visits is Array else []
