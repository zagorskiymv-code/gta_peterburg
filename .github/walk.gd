extends SceneTree

var hero
var walkers: Array = []
var seen := {}
var watch
var launch := "f5"
var graphic := false
var samples := 0
var hero_peak := 0.0
var offsets := {}
var phase_delta := {}
var paces := {}
var subjects := []
var probe_cam: Camera3D

func _initialize() -> void:
	seed(714070)
	_run.call_deferred()

func _input_key(k: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func _pose(actor, key: String) -> Dictionary:
	var v = actor.get_node("CharacterVisual")
	var s: Skeleton3D = v._hero_rig
	if not s:
		return {"missing":key}
	var feet := []
	var error := 0.0
	for i in 2:
		var t := s.get_bone_global_pose(s.find_bone(["LeftFoot","RightFoot"][i]))
		feet.append(t.origin)
		var bone_world := s.global_transform * t
		error = maxf(error, bone_world.origin.distance_to(v.ankles[i].global_position))
	var spread: float = feet[0].z - feet[1].z
	var hip := s.get_bone_global_pose(s.find_bone("Hips")).origin
	var neck := s.get_bone_global_pose(s.find_bone("Neck")).origin
	return {"id":key, "body":str(actor.global_position), "facing":snappedf(v.global_rotation.y, .001),
			"floor":actor.is_on_floor(), "phase":snappedf(v.phase,.001), "pose":v.pose,
			"ankles":str(feet), "spread":snappedf(spread,.001), "rig_error":snappedf(error,.0001),
			"hips":str(hip), "neck":str(neck), "mesh":s.get_node("TailoredCostume").is_visible_in_tree()}

func _update_npcs() -> void:
	for p in walkers:
		var v = p.get_node("CharacterVisual")
		var id: String = str(p.get_path())
		if seen.has(id):
			var a: Array = seen[id]
			var d: float = (a[0] - p.global_position).slide(Vector3.UP).length()
			if d > 0.003 and d < .08 and p.is_on_floor():
				paces[id] = paces.get(id,0.)+d
				phase_delta[id] = phase_delta.get(id,0.)+absf(wrapf(v.phase-a[1],-.5,.5))
		seen[id] = [p.global_position,v.phase]
		if v._hero_rig:
			var rig: Skeleton3D = v._hero_rig
			var t := rig.global_transform * rig.get_bone_global_pose(rig.find_bone("LeftFoot"))
			var err := t.origin.distance_to(v.ankles[0].global_position)
			if err > .001:
				offsets[id] = maxf(err,offsets.get(id,0.))

func _snap(label: String) -> void:
	if not graphic:
		return
	await RenderingServer.frame_post_draw
	var photo := root.get_texture().get_image()
	if photo.get_width() > 800:
		photo.resize(800, 450)
	print("SHOT ",label," ",Marshalls.raw_to_base64(photo.save_jpg_to_buffer(.84)))

func _run() -> void:
	graphic = DisplayServer.get_name() != "headless"
	if OS.get_cmdline_user_args().size() > 0:
		launch = OS.get_cmdline_user_args()[0]
	var scene: String = ProjectSettings.get_setting("application/run/main_scene")
	if launch != "f5":
		scene = "res://scenes/world/" + launch + ".tscn"
	print("BEGIN ", scene," ",Engine.get_version_info().string, " ", Engine.physics_ticks_per_second," ",ProjectSettings.get_setting("physics/3d/physics_engine"))
	change_scene_to_file(scene)
	await scene_changed
	hero = current_scene.get_node("PlayerSpawn/Player")
	watch = current_scene.get_node("DistrictCitizenPopulation/Nevsky/AvenueWalker01")
	for p in current_scene.find_children("*","CharacterBody3D",true,false):
		if p.has_method("seat_in"):
			walkers.append(p)
	for i in 12: await physics_frame
	print("SPAWN ", launch," ",hero.global_position, " ",paused," NPC=",walkers.size()," Camera=",root.get_camera_3d().get_path())
	if paused:
		_input_key(KEY_SPACE,true)
		await physics_frame
		_input_key(KEY_SPACE,false)
	for i in 8: await physics_frame
	await _snap("spawn")
	var steps := [KEY_W,KEY_A,KEY_S,KEY_D]
	for k in steps:
		var start: Vector3 = hero.global_position
		var initial: float = hero.character_visual.phase
		var lag := -1
		_input_key(k,true)
		for tick in range(1,61):
			await physics_frame
			if lag < 0 and (hero.global_position-start).slide(Vector3.UP).length() > .0005: lag = tick
			_update_npcs()
			if tick in [1,4,12,24,36,48,60]:
				var pose := _pose(hero,"hero")
				hero_peak = maxf(hero_peak, absf(pose.get("spread",0.)))
				print("POSE ",OS.get_keycode_string(k),":",tick," ",JSON.stringify(pose))
			if (k == KEY_W and tick in [12,28,44,60]) or (k != KEY_W and tick in [12,48]):
				await _snap(OS.get_keycode_string(k)+str(tick))
		_input_key(k,false)
		print("TRAVEL ",OS.get_keycode_string(k)," lag=",lag," ticks, delta=",hero.global_position-start," phase=",initial," -> ",hero.character_visual.phase)
		for i in 17: await physics_frame
	var count := 0
	var frozen := []
	for id in paces:
		if paces[id] > .40:
			count += 1
			if phase_delta[id] < .05: frozen.append(id)
	print("CROWD ", count, " moving, frozen=", frozen, " bone offsets=",offsets)
	if launch == "f5":
		hero.respawn_at(watch.global_position + Vector3(-1.2, .05, 1.3))
		for i in 15: await physics_frame
		probe_cam = Camera3D.new()
		current_scene.add_child(probe_cam)
		probe_cam.make_current()
		for i in range(1,73):
			await physics_frame
			probe_cam.global_position = watch.global_position + Vector3(-1.9,1.05,-1.35)
			probe_cam.look_at(watch.global_position + Vector3.UP*.9)
			if i in [1,13,25,37,49,61]:
				print("NPC ",i, " ",JSON.stringify(_pose(watch,"AvenueWalker01")))
				await _snap("npc"+str(i))
		var driver
		for p in walkers:
			if p.name == "NPCDriver" and p.is_visible_in_tree():
				driver = p
				break
		var soldier = current_scene.get_node("CitizenTrial/Soldier")
		for p in [soldier,driver]:
			if not is_instance_valid(p): continue
			hero.respawn_at(p.global_position + Vector3(-3.0,.1,1.3))
			for i in 8: await physics_frame
			probe_cam.global_position = p.global_transform * Vector3(1.9,1.1,-1.6)
			probe_cam.look_at(p.global_position + Vector3.UP*.9)
			print("STILL ",JSON.stringify(_pose(p,str(p.name))))
			await _snap(str(p.name))
	print("END ", launch, " peak=",hero_peak," paused=",paused," tick=",Engine.get_physics_frames())
	quit()

