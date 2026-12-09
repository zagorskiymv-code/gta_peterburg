extends Resource

enum Goal { HOME, WORK, MEAL, WALK, PATROL, SHELTER }

@export var profession: String
@export var faction: String
# Dawn, morning, midday, afternoon, evening and late night.
@export var goals: PackedInt32Array
@export var rainy_walk := false


func goal_at(minute: int, shift: int, raining: bool) -> int:
	var hour := posmod(minute + shift, 1440)
	var slot := 5
	for index in 5:
		if hour >= [300, 480, 720, 900, 1140][index] and hour < [480, 720, 900, 1140, 1380][index]:
			slot = index
			break
	var goal := goals[slot]
	if raining and not rainy_walk and goal == Goal.WALK:
		return Goal.SHELTER
	return goal
