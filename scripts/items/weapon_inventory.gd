extends Node

signal contents_changed
signal ammo_changed

const Definition = preload("res://scripts/items/weapon_definition.gd")

@export var catalog: Array[Definition] = [
	preload("res://resources/weapons/pistol.tres"),
	preload("res://resources/weapons/rifle.tres"),
	preload("res://resources/weapons/knife.tres"),
	preload("res://resources/weapons/rapier.tres"),
	preload("res://resources/weapons/sword.tres"),
	preload("res://resources/weapons/epee.tres"),
]

var _owned := PackedStringArray()
var _ammo: Dictionary = {}


func grant(id: StringName) -> bool:
	if _owned.has(String(id)) or _find(id) == null:
		return false
	_owned.append(String(id))
	var definition := _find(id)
	if definition.is_firearm():
		_ammo[String(id)] = Vector2i(definition.ammo_capacity, ammo_for(definition).y)
	contents_changed.emit()
	return true


func remove(id: StringName) -> bool:
	var index := _owned.find(String(id))
	if index < 0:
		return false
	_owned.remove_at(index)
	contents_changed.emit()
	return true


func weapon_in(slot: int) -> Definition:
	for id in _owned:
		var definition := _find(StringName(id))
		if definition != null and definition.slot == slot:
			return definition
	return null


func ammo_for(definition: Definition) -> Vector2i:
	return _ammo.get(String(definition.id), Vector2i.ZERO)


func add_reserve(id: StringName, amount: int) -> bool:
	var definition := _find(id)
	if amount <= 0 or definition == null or not definition.is_firearm():
		return false
	var current := ammo_for(definition)
	var added := mini(amount, definition.reserve_limit - current.y)
	if added <= 0:
		return false
	_ammo[String(id)] = Vector2i(current.x, current.y + added)
	ammo_changed.emit()
	return true


func spend_round(definition: Definition) -> bool:
	var count := ammo_for(definition)
	if count.x <= 0:
		return false
	_ammo[String(definition.id)] = Vector2i(count.x - 1, count.y)
	ammo_changed.emit()
	return true


func reload_rounds(definition: Definition, amount: int) -> int:
	var count := ammo_for(definition)
	var moved := mini(amount, mini(count.y, definition.ammo_capacity - count.x))
	if moved > 0:
		_ammo[String(definition.id)] = Vector2i(count.x + moved, count.y - moved)
		ammo_changed.emit()
	return moved


func ammo_snapshot() -> Dictionary:
	return _ammo.duplicate()


func restore_ammo(value: Variant) -> void:
	_ammo.clear()
	for definition in catalog:
		if not definition.is_firearm():
			continue
		var id := String(definition.id)
		var saved: Variant = value.get(id, null) if value is Dictionary else null
		if saved is Vector2i:
			_ammo[id] = Vector2i(clampi(saved.x, 0, definition.ammo_capacity), clampi(saved.y, 0, definition.reserve_limit))
		elif _owned.has(id):
			_ammo[id] = Vector2i(definition.ammo_capacity, 0)
	ammo_changed.emit()


func owned_ids() -> PackedStringArray:
	return _owned.duplicate()


## Retain unknown IDs in a supported save schema so temporarily missing
## content survives a read/write cycle. Only registered items can equip.
func restore_ids(value: Variant) -> void:
	_owned.clear()
	if value is PackedStringArray or value is Array:
		for id in value:
			if (id is String or id is StringName) and not String(id).is_empty() and not _owned.has(String(id)):
				_owned.append(String(id))
	contents_changed.emit()


func _find(id: StringName) -> Definition:
	for definition in catalog:
		if definition != null and definition.id == id and definition.slot != Definition.Slot.FISTS:
			return definition
	return null
