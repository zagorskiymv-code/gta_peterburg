extends SceneTree

const SAMPLE_FRAMES := 720


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	change_scene_to_file("res://scenes/world/petersburg_district.tscn")
	await scene_changed
	var player: CharacterBody3D = current_scene.get_node("PlayerSpawn/Player")
	var clock: Node = current_scene.get_node("Lighting")
	player.set_physics_process(false)
	var sites: Array[Vector3] = [Vector3(9.3, 0.1, -64), Vector3(21, 0.1, -228), Vector3(-47, 0.1, -223)]
	for index in 60:
		await process_frame
	var started := Time.get_ticks_usec()
	for frame in SAMPLE_FRAMES:
		if frame % 240 == 0:
			player.global_position = sites[frame / 240]
		if frame % 60 == 0:
			clock.call("_set_hour", clock.hour + 1.0 / 60.0)
		await process_frame
	print("CITY BENCHMARK · %d frames · %.3f ms/frame · %d objects" % [
		SAMPLE_FRAMES, (Time.get_ticks_usec() - started) / (1000.0 * SAMPLE_FRAMES),
		Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])
	quit()
