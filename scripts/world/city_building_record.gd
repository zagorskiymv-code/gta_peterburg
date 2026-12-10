@tool
extends Resource

@export var id: StringName
@export var title: String
@export var district: StringName
@export var historical_status: StringName = &"reconstruction"
@export var construction_year := 0
@export var architectural_style: StringName
@export var purpose: StringName
@export var floors: int
@export var dimensions: Vector3
@export var footprint: PackedVector2Array
@export var finishes: PackedStringArray
@export var wear: float
@export var frontage_transform: Transform3D
@export var main_entrance := Vector3.ZERO
@export var entrance_outward := Vector3.BACK
@export var has_main_entrance := false
