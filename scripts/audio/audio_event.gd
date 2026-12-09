extends Resource

@export var variants: Array[AudioStream] = []
@export var category: StringName = &"World"
@export var volume_db := -16.0
@export var gain_variation_db := 1.8
@export var pitch_variation := 0.07
@export var max_distance := 35.0
@export var unit_size := 2.0
@export var attenuation := AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
@export var priority := 10
@export var max_voices := 4
@export var cooldown := 0.0
@export var looping := false
