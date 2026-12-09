extends Node

signal health_changed(current: int, maximum: int)
signal damage_taken(amount: int, reason: StringName, source: Node, direction: Vector3)
signal died(reason: StringName, source: Node, direction: Vector3)

const MAX_HEALTH := 10

var _current_health := MAX_HEALTH
var _reporting_death := false


func get_current_health() -> int:
	return _current_health


func get_max_health() -> int:
	return MAX_HEALTH


func is_dead() -> bool:
	return _current_health == 0


func accepts_damage() -> bool:
	return not is_dead()


## Returns true only when positive damage was applied to a living character.
func apply_damage(amount: int, reason: StringName = &"damage", source: Node = null,
		direction: Vector3 = Vector3.ZERO) -> bool:
	if amount <= 0 or not accepts_damage():
		return false
	var accepted := mini(amount, _current_health)
	_current_health -= accepted
	var lethal := is_dead()
	_reporting_death = lethal
	health_changed.emit(_current_health, MAX_HEALTH)
	damage_taken.emit(accepted, reason, source, direction)
	if lethal:
		died.emit(reason, source, direction)
		_reporting_death = false
	return true


## Heals a living character and returns the number of HP restored.
func heal(amount: int) -> int:
	if amount <= 0 or is_dead():
		return 0
	var restored := mini(amount, MAX_HEALTH - _current_health)
	if restored > 0:
		_current_health += restored
		health_changed.emit(_current_health, MAX_HEALTH)
	return restored


## Also restores a depleted component. The character's respawn flow owns revival.
func restore_full() -> void:
	if _reporting_death or _current_health == MAX_HEALTH:
		return
	_current_health = MAX_HEALTH
	health_changed.emit(_current_health, MAX_HEALTH)
