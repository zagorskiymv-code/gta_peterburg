extends SceneTree
const Preferences = preload("res://scripts/ui/game_preferences.gd")
const East = preload("res://scripts/world/east_birmingham.gd")
const Island = preload("res://scripts/world/capital1899/island_residential.gd")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var packed := load("res://scenes/world/petersburg_district.tscn") as PackedScene
	var prefs := Preferences.new()
	prefs.use_preset(3)
	var errors := 0
	for iteration in 3:
		seed(1899)
		var refs: Array[WeakRef]=[]
		var world:=packed.instantiate()
		world.set_meta(&"performance_preferences",prefs)
		root.add_child(world)
		current_scene=world
		for node in world.get_children():
			if node is East:
				refs.append(weakref(node.shapes.box))
				refs.append(weakref(node.shapes.box.get_meta(&"_static_depth_mesh")))
				if node.shapes.has(Island.ROOF):
					for key in [Island.ROOF,Island.SURROUND,Island.FLAT_SURROUND,Island.LINTEL]:
						refs.append(weakref(node.shapes[key]))
						refs.append(weakref(node.shapes[key].shadow_mesh))
		for i in 12:
			await physics_frame
		current_scene=null
		world.queue_free()
		for i in 16:
			OS.delay_msec(10)
			await process_frame
		var retained:=0
		for w in refs:
			if w.get_ref() != null:
				retained+=1
		print("ULTRA_REENTRY ",iteration," retained meshes=",retained,"/",refs.size()," heap=",OS.get_static_memory_usage()," objects=",Performance.get_monitor(Performance.OBJECT_COUNT)," resources=",Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT))
		if retained>0 or refs.size()!=16:
			errors+=1
	packed = null
	prefs = null
	for i in 120:
		# Audio mixing runs in wall time. Let pending footfall buffers drain.
		OS.delay_msec(10)
		await process_frame
	quit(1 if errors>0 else 0)
