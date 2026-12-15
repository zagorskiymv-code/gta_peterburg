extends SceneTree

## godot --headless --path . --fixed-fps 30 --script res://scripts/tools/test_living_nevsky.gd
func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	Engine.physics_ticks_per_second = 30
	change_scene_to_file("res://scenes/world/petersburg_district.tscn")
	await scene_changed
	for tick in 15:
		await physics_frame
	var player := current_scene.get_node("PlayerSpawn/Player") as CharacterBody3D
	var sim := current_scene.get_node("CitySimulation")
	var walkers := get_nodes_in_group(&"capital_residents")
	var counts := []
	for hour in [14,2,14]:
		sim.now = hour*60
		sim._update_roster()
		counts.append(walkers.filter(func(n): return n.visible).size())
	print("Central residents day/night/day ",counts)
	if counts[0] < walkers.size()*.9 or counts[1] >= counts[0]*.4 or counts[1] < 1 or counts[2] < counts[0]*.9:
		quit(1)
		return
	var route: Array = current_scene.get_node("Capital1899").survey.rays[0]
	player.respawn_at(Vector3(route[0][0],.25,route[0][1]))
	for tick in 6:
		await physics_frame
	Input.action_press("move_forward")
	for p in route.slice(1):
		var goal := Vector3(p[0],0,p[1])
		var budget := int((goal.distance_to(player.global_position)+10)*30)
		while budget>0:
			var delta := (goal-player.global_position).slide(Vector3.UP)
			if delta.length()<.28:
				break
			player.camera_yaw = atan2(-delta.x,-delta.z)
			player._update_camera_pivot()
			await physics_frame
			budget -= 1
			if player.global_position.y < -.35 or budget == 0:
				printerr("Blocked on Nevsky ",player.global_position," towards ",goal)
				Input.action_release("move_forward")
				quit(1)
				return
		print("Reached ",player.global_position)
	Input.action_release("move_forward")
	quit(0)
