extends RefCounted

const Record = preload("res://scripts/city/city_record.gd")
const PRINT_MINUTE := 360
var record: Record


func note(title: String, result: String, minute: int, public_notice: bool, area := "") -> void:
	var history: Array = record.data.get_or_add("history", [])
	history.append({"title": title, "result": result, "minute": minute, "public": public_notice, "area": area})
	if history.size() > 96:
		history.pop_front()


func print_due(now: int) -> bool:
	var issue_day := (now - PRINT_MINUTE) / 1440
	if now < PRINT_MINUTE:
		return false
	var issues: Array = record.data.get_or_add("issues", [])
	if not issues.is_empty() and int(issues.back().day) >= issue_day:
		return false
	var cutoff := issue_day * 1440 + PRINT_MINUTE
	var columns: Array = []
	for article: Dictionary in record.data.get("history", []):
		if article.public and int(article.minute) >= cutoff - 1440 and int(article.minute) < cutoff:
			columns.append(article.duplicate())
	if columns.size() > 8:
		columns = columns.slice(columns.size() - 8)
	issues.append({"day": issue_day, "articles": columns})
	if issues.size() > 14:
		issues.pop_front()
	return true


func latest() -> Dictionary:
	var issues: Array = record.data.get("issues", [])
	return {} if issues.is_empty() else issues.back()


func edition(day: int) -> Dictionary:
	for issue: Dictionary in record.data.get("issues", []):
		if int(issue.day) == day:
			return issue
	return {}


func owned_editions() -> Array:
	return record.data.get("owned_editions", [])
