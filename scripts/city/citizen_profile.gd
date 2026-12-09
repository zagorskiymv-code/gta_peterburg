extends Resource

const Schedule = preload("res://scripts/city/citizen_schedule.gd")

@export var id: String
@export var full_name: String
@export var occupation: Schedule
@export var temperament: String
@export var stagger: int
var goal := Schedule.Goal.WALK
var destination := Vector3.ZERO
var home := Vector3.ZERO
var workplace := Vector3.ZERO
var anxiety := 0.0
