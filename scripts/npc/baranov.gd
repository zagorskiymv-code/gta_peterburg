extends CharacterBody3D

const Wardrobe = preload("res://scripts/npc/citizen_wardrobe.gd")
const Visual = preload("res://scripts/player/historical_character_visual.gd")

@onready var visual: Visual = $CharacterVisual


func _ready() -> void:
	Wardrobe.new().dress(visual, Wardrobe.Outfit.MERCHANT, Wardrobe.Hat.BOWLER,
			Color("#292629"), Color("#825434"), Color("#383137"))
	visual.scale = Vector3(1.18, 1.02, 1.13)
	var torso := visual.upper_body.get_node("CoatTorso") as MeshInstance3D
	torso.scale *= Vector3(1.08, 1.0, 1.08)
	var tails := visual.body.get_node("CoatSkirts") as MeshInstance3D
	tails.scale *= Vector3(0.79, 1.0, 0.64)
	var vest := visual.upper_body.get_node("Waistcoat") as MeshInstance3D
	vest.position.z -= 0.025
	vest.scale.x *= 1.09
	for index in 4:
		var button: MeshInstance3D = visual.upper_body.get_node("WaistcoatButton%d" % index)
		button.position.z -= .028
	for arm in visual.arms:
		arm.position.x *= 1.12
	visual.configure_portrait(10, Color("#b37e66"), Color("#4c3429"))
	visual.enable_skeletal_visual()
	preload("res://scripts/npc/story_presence.gd").new().attach(self, visual)
