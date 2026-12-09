extends Resource

## Animation samples use a normalized timeline shared by the authored strike clips.
@export var clip_index := 0
@export_enum("Left", "Right") var hand := 0
@export_range(0.01, 2.0, 0.01, "suffix:s") var windup := 0.10
@export_range(0.01, 2.0, 0.01, "suffix:s") var hit_open := 0.16
@export_range(0.01, 2.0, 0.01, "suffix:s") var hit_close := 0.25
@export_range(0.0, 2.0, 0.01, "suffix:s") var chain_open := 0.24
@export_range(0.0, 2.0, 0.01, "suffix:s") var chain_close := 0.38
@export_range(0.01, 2.0, 0.01, "suffix:s") var recovery := 0.22
@export_range(0.2, 1.5, 0.01, "suffix:m") var reach := 0.98
@export_range(0.0, 1.0, 0.01) var reaction_strength := 0.32


func duration() -> float:
	return hit_close + recovery


func clip_time(seconds: float) -> float:
	if seconds < windup:
		return remap(seconds, 0.0, windup, 0.0, 0.24)
	if seconds < hit_open:
		return remap(seconds, windup, hit_open, 0.24, 0.42)
	if seconds < hit_close:
		return remap(seconds, hit_open, hit_close, 0.42, 0.58)
	return remap(seconds, hit_close, duration(), 0.58, 1.0)
