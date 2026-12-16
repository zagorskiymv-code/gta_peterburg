extends "res://scripts/world/capital1899/capital.gd"

const Architecture = preload("res://scripts/world/capital1899/historic_architecture.gd")
const Sculpture = preload("res://scripts/world/landmark_sculpture.gd")
var fortress := false


func _ready() -> void:
	_prepare_palette()
	shapes.statue = Sculpture.new().roof_figure()
	shapes.angel = Sculpture.new().angel()
	var architect := Architecture.new(self)
	var pose: Array
	var target: Vector3
	if fortress:
		architect.prepare_shapes()
		architect._peter_and_paul()
		pose = survey.fort_houses[0]
		target = Vector3(1577.9,0,-1032.5)
		rotation.y = -.235-pose[4]
		scale = Vector3.ONE*2.48
	else:
		architect.build(false)
		pose = survey.kazan
		target = Vector3(811.73,0,638.47)
		rotation.y = -.97-pose[2]
		scale = Vector3.ONE*2.7
	position = target-basis*Vector3(pose[0],0,pose[1])
	_flush()
	for group in get_children():
		if group is MultiMeshInstance3D:
			group.visibility_range_end *= 3
