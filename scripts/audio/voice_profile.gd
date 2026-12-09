extends Resource
## Optional casting resource. Keys identify a gameplay event in the lines dictionary.

@export var performer: String
@export var role: String
@export var lines: Dictionary[StringName, AudioStream]
@export_range(2.0, 40.0) var distance := 16.0
@export_range(1.0, 60.0) var cooldown := 14.0
