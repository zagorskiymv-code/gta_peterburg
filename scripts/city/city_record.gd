extends RefCounted

const Wallet = preload("res://scripts/systems/wallet.gd")
const SECTION := "living_petersburg_v1"

var path := Wallet.SAVE_PATH
var data: Dictionary = {}
var readable := true


func load_state() -> void:
	var file := ConfigFile.new()
	var result := file.load(path)
	readable = result == OK or result == ERR_FILE_NOT_FOUND
	var value: Variant = file.get_value(SECTION, "state", {})
	if value is Dictionary:
		data = value


## Re-read the shared file before each transaction so city saves preserve campaign writes.
func commit(change: Callable = Callable()) -> bool:
	if not readable:
		return false
	var file := ConfigFile.new()
	var error := file.load(path)
	if error != OK and error != ERR_FILE_NOT_FOUND:
		return false
	if change.is_valid() and not change.call(file):
		return false
	file.set_value(SECTION, "state", data)
	return Wallet.save(file, path) == OK


func funds() -> int:
	var file := ConfigFile.new()
	file.load(path)
	return Wallet.kopecks(file)


static func start_new_city(path: String = Wallet.SAVE_PATH) -> Error:
	var file := ConfigFile.new()
	var result := file.load(path)
	if result == ERR_FILE_NOT_FOUND:
		return OK
	if result != OK:
		return result
	if not file.has_section(SECTION):
		return OK
	var old: Variant = file.get_value(SECTION, "state", {})
	var previous_day := int(old.get("clock", 0)) / 1440 if old is Dictionary else 0
	# Keep transaction receipts and campaign progress. Use the next date for new work orders.
	file.set_value(SECTION, "state", {"start_day": previous_day + 1})
	return Wallet.save(file, path)
