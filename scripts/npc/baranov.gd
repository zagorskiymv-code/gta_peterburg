extends CharacterBody3D

const Wardrobe = preload("res://scripts/npc/citizen_wardrobe.gd")
const Visual = preload("res://scripts/player/historical_character_visual.gd")

@onready var visual: Visual = $CharacterVisual


func _ready() -> void:
	Wardrobe.new().dress(visual, Wardrobe.Outfit.MERCHANT, Wardrobe.Hat.BOWLER,
			Color("#292629"), Color("#825434"), Color("#383137"))
	visual.scale = Vector3(1.18, 1.02, 1.13)
	# Keep the merchant's bespoke breadth, but fit every layer together.
	# A fixed forward offset used to float his vest in front of the lapels.
	var grading := Vector3(1.08, 1., 1.08)
	for part in visual.upper_body.get_children():
		if part is MeshInstance3D:
			part.position *= grading
			part.basis = part.basis.scaled(grading)
	var tails := visual.body.get_node("CoatSkirts") as MeshInstance3D
	tails.scale *= Vector3(.98, 1., .64)
	for arm in visual.arms:
		arm.position.x *= 1.12
	visual.configure_portrait(10, Color("#b37e66"), Color("#4c3429"))
	visual.enable_skeletal_visual()
	preload("res://scripts/npc/story_presence.gd").new().attach(self, visual)
