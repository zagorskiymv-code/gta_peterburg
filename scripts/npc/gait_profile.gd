extends RefCounted

## Unitless multipliers around the authored itinerary and wardrobe. The stride
## is the length of a full cycle. Its frequency is always derived from travel.
enum Kind { STROLL, BUSINESS, TIRED, ELDERLY, PARADE, LABOUR, DRESS, OVERCOAT, URGENT }

#                pace, cycle, stance, lean°, arms, hip, response, L/R bias bound
const PROFILES := [
	[1.00, 1.00, 1.00,  0.3, 0.95, 1.00, 0.98, 0.020],
	[1.05, 1.03, 0.96,  1.5, 1.05, 0.93, 1.10, 0.015],
	[0.96, 0.93, 1.06,  3.8, 0.76, 1.08, 0.91, 0.034],
	[0.96, 0.91, 1.09,  4.5, 0.80, 0.87, 0.86, 0.030],
	[1.01, 1.04, 0.98, -0.9, 1.12, 0.85, 1.11, 0.006],
	[0.99, 0.98, 1.12,  2.1, 0.89, 1.08, 0.94, 0.028],
	[0.99, 0.96, 0.92, -0.3, 0.75, 0.94, 0.95, 0.012],
	[0.98, 0.97, 1.05,  1.2, 0.81, 0.91, 0.92, 0.018],
	[1.09, 1.04, 0.96,  3.3, 1.12, 1.04, 1.19, 0.022],
]

var kind: Kind
var pace: float
var stride: float
var width: float
var lean: float
var arm_swing: float
var pelvis: float
var response: float
var asymmetry: float
var phase_offset: float


func _init(style: Kind, identity: int) -> void:
	kind = style
	var data: Array = PROFILES[kind]
	var variation := RandomNumberGenerator.new()
	variation.seed = hash("gait/%d" % identity)
	pace = data[0] * variation.randf_range(0.985, 1.015)
	stride = data[1] * variation.randf_range(0.98, 1.02)
	width = data[2] * variation.randf_range(0.98, 1.02)
	lean = deg_to_rad(data[3] + variation.randf_range(-0.4, 0.4))
	arm_swing = data[4] * variation.randf_range(0.96, 1.04)
	pelvis = data[5] * variation.randf_range(0.97, 1.03)
	response = data[6] * variation.randf_range(0.97, 1.03)
	asymmetry = data[7] * variation.randf_range(-1.0, 1.0)
	phase_offset = variation.randf()
