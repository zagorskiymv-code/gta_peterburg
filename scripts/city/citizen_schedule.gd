extends Resource

enum Goal { HOME, WORK, MEAL, WALK, PATROL, SHELTER }

@export var profession: String
@export var faction: String
# Dawn, morning, midday, afternoon, evening and late night.
@export var goals: PackedInt32Array
@export var rainy_walk := false


func goal_at(minute: int, shift: int, raining: bool) -> int:
	# Preserve the exact half-open timetable, including shifts through midnight.
	# No arrays to construct or intervals to rescan at each roster notification.
	var local := posmod(minute + shift, 1440)
	var slot: int
	if local < 720:
		slot = 5 if local < 300 else (0 if local < 480 else 1)
	elif local < 1140:
		slot = 2 if local < 900 else 3
	else:
		slot = 4 if local < 1380 else 5
	var goal := goals[slot]
	if raining and not rainy_walk and goal == Goal.WALK:
		return Goal.SHELTER
	return goal
