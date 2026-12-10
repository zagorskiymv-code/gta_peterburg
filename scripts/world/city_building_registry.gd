extends Node

const Record = preload("res://scripts/world/city_building_record.gd")
const GROUP := &"registered_city_buildings"

var _records: Dictionary[StringName, Record] = {}


func configure(world: Node3D) -> void:
	_records.clear()
	for node in get_tree().get_nodes_in_group(GROUP):
		if not world.is_ancestor_of(node):
			continue
		var record := node.get_meta(&"city_building") as Record
		if _records.has(record.id):
			push_error("Duplicate building identifier: %s" % record.id)
			continue
		_records[record.id] = record


func find_building(id: StringName) -> Record:
	return _records.get(id)


func building_ids() -> Array[StringName]:
	var ids := _records.keys()
	ids.sort()
	return ids
