extends Resource

const Attack = preload("res://scripts/combat/melee_attack.gd")

@export var strikes: Array[Attack] = []
@export_range(0.5, 2.0, 0.05, "suffix:m") var fight_distance := 1.40
@export_range(0.5, 1.5, 0.05, "suffix:m") var approach_stop := 1.10
@export_range(1.0, 15.0, 0.1, "suffix:m") var chase_radius := 6.0
@export_range(0.1, 5.0, 0.05, "suffix:s") var lost_sight_time := 2.0
@export_range(0.1, 5.0, 0.05, "suffix:s") var blocked_time := 1.6
@export_range(0.2, 3.5, 0.05, "suffix:m/s") var approach_speed := 2.2
@export_range(0.2, 2.0, 0.05, "suffix:m/s") var guard_speed := 0.95
@export_range(0.0, 1.0, 0.01, "suffix:s") var alert_time := 0.32
@export_range(0.1, 2.0, 0.05, "suffix:s") var recovery_delay := 0.55
