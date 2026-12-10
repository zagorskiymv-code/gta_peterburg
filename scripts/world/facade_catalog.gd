@tool
extends Resource

const Profile = preload("res://scripts/world/facade_profile.gd")

@export var residential: Array[Profile]
@export var commercial: Array[Profile]
@export var civic: Profile
@export var warehouse: Profile
