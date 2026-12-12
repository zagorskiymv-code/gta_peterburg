extends SceneTree

# Run the actual city with a clean save, a defined initial location and one W key press.
# The middle shot observes the same walk from the roadway; no transforms are
# authored for the actors, actor routes and locomotion remain live.
var player: CharacterBody3D
var observer: Camera3D
var spans := {}
var starts := {}
var walkers := {}
var selected : Array[Node3D] = []
var collision_hits := {}

func _initialize() -> void:
	run.call_deferred()

func w(down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = KEY_W
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func observe_pose(n: Node3D) -> void:
	var sk: Skeleton3D = n.get_node("CharacterVisual")._hero_rig
	var d := sk.get_bone_global_pose(sk.find_bone("LeftFoot")).origin.z - sk.get_bone_global_pose(sk.find_bone("RightFoot")).origin.z
	var extrema: Vector2 = spans.get(n, Vector2(INF, -INF))
	spans[n] = Vector2(minf(extrema.x, d), maxf(extrema.y, d))
	var distance := n.global_position.distance_to(starts[n])
	if spans[n].x < -.1 and spans[n].y > .1 and distance > 2:
		walkers[n.name] = maxf(walkers.get(n.name, 0.0), distance)

func shoot(i: int) -> void:
	var t := clampf((i - 165.0) / 189.0, 0.0, 1.0)
	var sweep := smoothstep(0.0, 1.0, t)
	var center := player.global_position + Vector3(0.70, .96, .36)
	var offset := Vector3(2.16 + 1.62 * sweep, .48 - .26 * sweep, -3.66 + 1.96 * sweep)
	observer.global_position = center + offset
	observer.look_at(center)
	if i == 165:
		observer.make_current()
		current_scene.get_node("DistrictHUD").hide()
	var q := PhysicsRayQueryParameters3D.create(observer.global_position,player.global_position + Vector3.UP,1)
	var hit := player.get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		var id := String((hit.collider as Node).name)
		collision_hits[id] = collision_hits.get(id,0)+1

func run() -> void:
	seed(1899)
	var world: Node3D = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	world.set_meta(&"performance_benchmark", true)
	world.get_node("PlayerSpawn").position = Vector3(-10.042, .17, -52.0)
	# Only civil time uses elapsed wall-clock seconds in this project. A slow
	# software capture must not turn daylight into night during one short walk.
	world.get_node("Lighting").start_hour = 13.0
	world.get_node("Lighting").day_duration = 1.0e12
	root.add_child(world)
	current_scene = world
	player = world.get_node("PlayerSpawn/Player")
	var npcs := get_nodes_in_group(&"street_citizens")
	var game_cam: Camera3D = player.get_game_camera()
	observer = Camera3D.new()
	observer.fov = 42.0
	world.add_child(observer)
	var start := player.global_position
	selected.append(player)
	for n: Node3D in npcs:
		if n.name in [&"NevskyShopper", &"AvenueWalker13", &"AvenueWalker12", &"AvenueWalker14", &"NorthCourtNewsboy"]:
			selected.append(n)
	for n: Node3D in selected:
		starts[n] = n.global_position
	print("START: ",player.global_position," citizens=",npcs.size()," camera=",game_cam.get_path()," size=",root.size," physics=",Engine.physics_ticks_per_second, " master=", AudioServer.get_bus_name(0))
	for i in 570:
		await process_frame
		if i == 30: w(true)
		if i == 540: w(false)
		if i >= 165 and i < 354: shoot(i)
		if i == 354:
			game_cam.make_current()
			world.get_node("DistrictHUD").show()
		for n: Node3D in selected:
			observe_pose(n)
		if i % 30 == 0:
			print("FRAME ",i," hero=",player.global_position," camera=",root.get_camera_3d().global_position, " walks=", walkers)
	var pass_gate := collision_hits.is_empty() and npcs.size() >= 96 and start.z - player.global_position.z > 20.0 and walkers.size() >= 3 and walkers.has(&"Player")
	print("OBSERVER RAY ", collision_hits)
	print("END: hero=",player.global_position," walks=",walkers," feet=",spans)
	print("NEVSKY WALK RESULT: ", "OK" if pass_gate else "FAILED")
	quit(0 if pass_gate else 1)
