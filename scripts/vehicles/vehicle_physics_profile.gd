class_name VehiclePhysicsProfile
extends Resource
## SI units: kg, metres, newtons, watts. Gear ratios include final drive.

@export_group("Chassis")
@export var mass := 610.0
@export var wheelbase := 2.06
@export var track_width := 1.56
@export_range(0.1, 0.9) var front_weight := 0.43
@export var center_height := 0.72
@export var yaw_radius := 0.97
@export var durability := 1.0

@export_group("Engine")
@export var power_watts := 2500.0
@export var torque_nm := 34.0
@export var idle_rpm := 280.0
@export var redline_rpm := 760.0
@export var gear_ratios := PackedFloat32Array([10.8, 6.0])
@export var reverse_ratio := 11.0
@export var drive_radius := 0.56
@export var top_speed_kmh := 25.0
## Zero uses the original continuous degradation. Otherwise full output is retained to this condition.
@export_range(0.0, 1.0, 0.01) var full_performance_condition := 0.0

@export var throttle_response := 5.2
@export var tank_litres := 8.0

@export_group("Running gear")
@export var front_grip := 0.51
@export var rear_grip := 0.57
@export var corner_stiffness := 6.8
@export var brake_deceleration := 3.2
@export var rolling_resistance := 0.018
@export var drag_area := 0.88
@export var max_steer := 0.53
@export var steer_rate := 2.05
@export var spring_frequency := 12.0
@export var suspension_damping := 0.84


func performance_condition(condition: float) -> float:
	return clampf(condition / full_performance_condition, 0.0, 1.0) if full_performance_condition > 0.0 else condition
