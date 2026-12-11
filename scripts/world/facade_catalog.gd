@tool
extends Resource

const Profile = preload("res://scripts/world/facade_profile.gd")

@export var residential: Array[Profile]
@export var commercial: Array[Profile]
@export var civic: Profile
@export var warehouse: Profile


## Extended catalogue uses the same deterministic lot identity as the six legacy
## profiles. Unconverted and protected buildings never request a composition.
func composition_for(id: StringName, context: Dictionary) -> Dictionary:
	return preload("res://scripts/world/facade_composition.gd").select(id, context)
