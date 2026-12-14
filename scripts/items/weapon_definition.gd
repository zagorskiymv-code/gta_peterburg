extends Resource

enum Slot { FISTS, PISTOL, RIFLE, KNIFE, RAPIER, SWORD, EPEE }
const Strike = preload("res://scripts/combat/melee_attack.gd")

@export var id: StringName
@export var display_name: String
@export var slot: Slot = Slot.PISTOL
@export var icon: Texture2D
@export var model: PackedScene
## Relative to the right-hand bone. Each authored model supplies its grip offset.
@export var grip := Transform3D.IDENTITY

@export_group("Attack")
@export var damage := 0
@export var range_m := 0.0
@export var attack_interval := 0.0
@export var ammo_capacity := 0
@export var reserve_limit := 0
@export var reload_time := 0.0
@export var recoil := 0.0
@export var shot_sound: AudioStream
@export var reload_sound: AudioStream
@export var strikes: Array[Strike] = []


func is_firearm() -> bool:
	return ammo_capacity > 0


func is_duel_blade() -> bool:
	return slot >= Slot.RAPIER
