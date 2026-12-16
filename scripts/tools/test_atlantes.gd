extends SceneTree
## godot --headless --fixed-fps 60 --script scripts/tools/test_atlantes.gd
## With a display, also exercise the mouse-captured player jab animation.

const Detector := preload("res://scripts/combat/melee_hit_detector.gd")
var failures := 0

func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, description: String) -> void:
	if not ok:
		failures += 1
		push_error(description)


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _run() -> void:
	seed(1899)
	change_scene_to_file("res://scenes/world/petersburg_district.tscn")
	await scene_changed
	var save_path := OS.get_temp_dir().path_join("atlantes-test-%d.cfg" % OS.get_process_id())
	current_scene.get_node("MissionManager").save_path = save_path
	var player := current_scene.get_node("PlayerSpawn/Player") as CharacterBody3D
	var event := current_scene.get_node("Landmarks/NewHermitage/AtlantesEvent")
	# The museum was relocated with the surveyed capital. Keep the
	# approach, aim and assertions in its original authored local frame.
	var museum := event.get_parent() as Node3D
	var forward := -museum.global_basis.z.normalized()
	var approach_yaw := atan2(-forward.x, -forward.z)
	player.equipment.restore_from(ConfigFile.new())
	player.respawn_at(museum.to_global(Vector3(0.95, 0.09, 15.3)))
	player.camera_yaw = approach_yaw
	player.camera_pitch = 0.09
	player._update_camera_pivot()
	Input.action_press("move_forward")
	await _frames(90)
	Input.action_release("move_forward")
	_check(player.global_position.y > 0.2 and event.elapsed == 0, "Walk up without triggering the event")
	var guard: CharacterBody3D = event.guards[5]
	guard.get_node("Health").apply_damage(1, &"unarmed", event.guards[0])
	_check(event.elapsed == 0 and event.statues.visible, "Ignore non-player damage")
	if DisplayServer.get_name() == "headless":
		# Headless cannot capture the mouse. Sweep the jab through the lower leg.
		var detector := Detector.new()
		var fist := player.global_position + museum.global_basis * Vector3(0.08, 1.31, -0.45)
		var target := detector.find_target(player, forward, 0.98, fist, fist + forward * 0.25)
		_check(target == guard.get_node("Health"), "Player can reach the granite leg")
		if target:
			target.apply_damage(1, &"unarmed", player)
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		player.melee.request_attack(forward)
	await _frames(28)
	_check(event.elapsed > 0 and not event.statues.visible, "Jab starts the awakening")
	var camera: Camera3D = player.get_game_camera()
	var shaking := false
	for i in 106:
		await physics_frame
		shaking = shaking or absf(camera.v_offset) > 0.01
	_check(shaking and event.impacted and event.roof.position.y < -3, "Roof impacts and shakes the view")
	for actor in event.guards:
		_check(actor.landed and actor.rig != null and actor.rig.visible, "All ten skinned guards jump down")
	player.respawn_at(Vector3(0, 0.05, 0))
	await _frames(120)
	_check(event.statues.visible and event.roof.transform == Transform3D.IDENTITY and
			is_zero_approx(camera.v_offset) and is_zero_approx(camera.h_offset), "Escape restores the scene")
	player.health.restore_full()
	player.respawn_at(museum.to_global(Vector3(0.95, 0.09, 20.0)))
	player.camera_yaw = 0
	player.camera_pitch = 0.09
	player.inventory.grant(player.inventory.catalog[0].id)
	player.equipment.select_slot(1)
	await _frames(32)
	player.firearm.request_shot()
	player.firearm.orient_and_fire(player, camera, forward, player.character_visual.weapon_grip_transform().origin)
	await _frames(20)
	_check(event.elapsed > 0, "Shot reactivates the encounter")
	await _frames(140)
	_check(event.impacted and not event.slab.disabled, "Fallen canopy has a collision body")
	_check(museum.to_local(guard.global_position).z > 18.0, "Front row runs toward player")
	await _frames(92)
	_check(player.health.get_current_health() < 10, "A close punch damages the player")
	for i in [4, 9]:
		_check(event.guards[i].position.z > 15, "Flankers clear the fallen roof")
	if FileAccess.file_exists(save_path):
		DirAccess.remove_absolute(save_path)
	print("ATLANTES: ", failures, " failures")
	quit(int(failures > 0))
