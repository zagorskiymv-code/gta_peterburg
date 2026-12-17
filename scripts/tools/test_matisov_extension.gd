extends SceneTree

## The edge at Pryazhka was a granite parapet before the expansion.
## Exercise the same stock controller, collision mask and bridge used in play.
var errors := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, label: String) -> void:
	if not ok:
		errors += 1
		printerr("FAIL ", label)

func _run() -> void:
	change_scene_to_file("res://scenes/world/petersburg_district.tscn")
	await scene_changed
	for tick in 8:
		await physics_frame
	var hero := current_scene.get_node("PlayerSpawn/Player") as CharacterBody3D
	var city := current_scene.get_node("Capital1899")
	var hud := current_scene.get_node("DistrictHUD")
	var book: Dictionary = city.map_directory()
	for title in ["Банный мост","Матисов переулок","Заводская улица","Перевозная улица","набережная реки Пряжки"]:
		_check(book.has(title), "Missing map entry: "+title)
		if book.has(title):
			var pin: Vector2 = book[title]
			_check(hud._area_at(Vector3(pin.x,0,pin.y))==title,"Wrong HUD: "+title)
	var space := hero.get_world_3d().direct_space_state
	var omit: Array[RID] = [hero.get_rid()]
	for npc in get_nodes_in_group(&"street_citizens"):
		omit.append(npc.get_rid())
	for i in 61:
		var deck := Vector3(-389.-i*.5,0,-326.2)
		for edge in [-1,0,1]:
			var p := deck+Vector3.BACK*2.35*float(edge)
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p+Vector3.UP,p-Vector3.UP,1,omit))
			_check(not hit.is_empty() and absf(hit.position.y)<.22,"Missing bridge deck at "+str(p))
	# Off the deck and away from the dry banks the channel must remain open.
	for z in [-319.,-333.]:
		var p := Vector3(-403,0,z)
		var river := space.intersect_ray(PhysicsRayQueryParameters3D.create(p+Vector3.UP,p-Vector3.UP,1,omit))
		_check(river.is_empty() or river.position.y<-.3,"Bridge or land incorrectly caps Pryazhka at "+str(p))
	hero.respawn_at(Vector3(-389,.17,-326.2))
	for tick in 16:
		await physics_frame
	await _cross(hero, PI*.5, true)
	await _cross(hero, -PI*.5, false)
	print("MATISOV: geographic side names, 183 Jolt deck rays, 2 river probes, stock controller in both directions; failures: ",errors)
	quit(int(errors>0))

func _cross(hero: CharacterBody3D, yaw: float, west: bool) -> void:
	hero.camera_yaw = yaw
	var start := hero.global_position
	Input.action_press(&"move_forward")
	Input.action_press(&"sprint")
	for tick in 450:
		await physics_frame
	Input.action_release(&"sprint")
	Input.action_release(&"move_forward")
	for tick in 12:
		await physics_frame
	var end := hero.global_position
	_check((end.x < -416. if west else end.x > -391.) and hero.is_on_floor()
			and absf(end.y)<.2 and absf(end.z-start.z)<.3, "Incomplete crossing: %s -> %s"%[start,end])
	print("Banny crossing: ",start," -> ",end)
