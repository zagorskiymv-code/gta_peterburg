extends RefCounted

const SAVE_PATH := "user://missions.cfg"


static func balance(file: ConfigFile) -> int:
	return int(file.get_value("wallet", "rubles", 0))


static func credit_once(file: ConfigFile, receipt: String, amount: int) -> int:
	if amount <= 0 or file.has_section_key("wallet_receipts", receipt):
		return 0
	file.set_value("wallet_receipts", receipt, amount)
	file.set_value("wallet", "rubles", balance(file) + amount)
	return amount


static func save(file: ConfigFile, path: String) -> Error:
	var temporary := path + ".tmp"
	var error := file.save(temporary)
	if error != OK:
		return error
	return DirAccess.rename_absolute(temporary, path)


static func kopecks(file: ConfigFile) -> int:
	return balance(file) * 100 + int(file.get_value("wallet", "kopecks", 0))


static func apply_kopecks(file: ConfigFile, change: int) -> bool:
	var total := kopecks(file) + change
	if total < 0:
		return false
	file.set_value("wallet", "rubles", total / 100)
	file.set_value("wallet", "kopecks", total % 100)
	return true


static func credit_kopecks_once(file: ConfigFile, receipt: String, amount: int) -> bool:
	if amount <= 0 or file.has_section_key("city_receipts", receipt):
		return false
	if not apply_kopecks(file, amount):
		return false
	file.set_value("city_receipts", receipt, amount)
	return true
