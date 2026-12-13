extends "res://scripts/tools/capture_human_realism.gd"

func _lineup() -> void:
	stage = load(LINEUP).instantiate() as Node3D
	root.add_child(stage)
	current_scene = stage
	cam = stage.get_node("Camera")
	stage.get_node("Instructions").hide()
	var light := stage.get_node("Lighting")
	light.set("day_duration", 1.0e12)
	light.call("restore_city_time", 780)
	light.set("weather", 0)
	light.call("_update_lighting")
	light.set_process(false)
	light.get_node("DirectionalLight3D").light_energy = 0.59
	stage.get_node("PortraitFill").light_energy = 0.45
	stage.get_node("Stage").material_override.albedo_color = Color(0.25, 0.25, 0.25)
	var lineup := stage.get_node("Lineup")
	var coach := load("res://scenes/npc/citizen_npc.tscn").instantiate() as Node3D
	coach.name = "Coachman"
	coach.set("outfit", Wardrobe.Outfit.COACHMAN)
	coach.position = Vector3(0.0,0.0,-3.9)
	stage.add_child(coach)
	coach.set_physics_process(false)
	await _frame(5)
	var subjects := lineup.get_children()
	subjects.append(coach)
	for actor:Node3D in subjects:
		var base := actor.global_position
		for other:Node3D in subjects: other.visible = actor == other
		for side:String in ["front","rear","detail"]:
			if side=="detail" and not str(actor.name) in ["LadyInCape","Overcoat","Worker","LadyInDress","Merchant","Clerk"]: continue
			var detail := side=="detail"
			var aim := base + Vector3.UP*(1.19 if detail else 0.99)
			var angle := 0.42 if side!="rear" else 2.61
			var dist := 1.87 if detail else 3.12
			_look(aim + Vector3(sin(angle)*dist, 0.24, -cos(angle)*dist), aim, 28.0 if detail else 38.5)
			await _frame(3)
			_snap(str(actor.name)+"_"+side,actor)
	stage.queue_free()
	await _frame(2)

func _player() -> void:
	await _frame(1)
