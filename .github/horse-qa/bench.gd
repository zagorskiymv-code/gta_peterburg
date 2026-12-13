extends SceneTree
# Headless CPU timings only. Real production commands and local mounted measurements run separately.
const Actor := preload("res://scenes/npc/citizen_npc.tscn")
const Wardrobe = preload("res://scripts/npc/citizen_wardrobe.gd")
const Rig = preload("res://scripts/player/hero_rig.gd")
const Horse = preload("res://scripts/vehicles/horse_visual.gd")
const POSES := 360

func _initialize() -> void:
	_run.call_deferred()

func _hash_context() -> HashingContext:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	return ctx




func _pose(actor: Node3D, ctx: HashingContext = null) -> void:
	var visual: Node3D = actor.visual
	var rig := visual.get_node("HumanoidSkeleton") as Rig
	for i in POSES:
		var speed := 1.28 if i < 120 else (4.05 if i < 240 else 0.0)
		visual.animate(1.0 / 60, Vector3.FORWARD * speed / 60.0, Vector3.ZERO,
				i < 180 or i > 209, Vector3.UP, 0., speed > 2., actor.stride_scale)
		if ctx:
			for bone in rig.get_bone_count():
				ctx.update(var_to_bytes(rig.get_bone_pose(bone)))


func _tailor() -> Dictionary:
	var times := []
	var cycles := []
	var sync := []
	var ctx := _hash_context()
	for trial in 5:
		# Force cold assembly, keeping the same immutable templates after warmup.
		Rig._tailored_shells.clear()
		var actors: Array[Node3D] = []
		var start := Time.get_ticks_usec()
		for outfit in Wardrobe.PRESETS:
			var actor := Actor.instantiate()
			actor.name = "Fitting%d" % outfit
			actor.outfit = outfit
			actor.variation_seed = 31 + outfit
			root.add_child(actor)
			actor.set_physics_process(false)
			actors.append(actor)
		times.append(Time.get_ticks_usec() - start)
		var rig := actors[0].visual.get_node("HumanoidSkeleton") as Rig
		start = Time.get_ticks_usec()
		for iteration in 4000:
			rig.sync_pose()
		sync.append(Time.get_ticks_usec() - start)
		start = Time.get_ticks_usec()
		for actor in actors:
			_pose(actor, ctx if trial == 0 else null)
		if trial:
			cycles.append(Time.get_ticks_usec() - start)
		for actor in actors:
			actor.free()
	return {"outfits": Wardrobe.PRESETS.size(), "cold_shells_us": times, "sync_4000_us": sync,
		"animate_us": cycles, "frames_per_outfit": POSES, "poses_sha256": ctx.finish().hex_encode()}




func _run():
	await physics_frame
	seed(1899)
	var t := _tailor()
	var triangles := 0
	var surfaces := 0
	var vertices := 0
	for mesh in Rig._tailored_shells.values():
		for surface in mesh.get_surface_count():
			surfaces += 1
			vertices += mesh.surface_get_array_len(surface)
			triangles += mesh.surface_get_array_index_len(surface) / 3
	t["surfaces"] = surfaces
	t["vertices"] = vertices
	t["triangles"] = triangles
	var actors: Array[Node3D] = []
	for i in 4:
		var h:=Horse.new()
		h.harnessed = true
		h.coat_index = i
		root.add_child(h)
		actors.append(h)
	var samples := []
	for rep in 6:
		var start := Time.get_ticks_usec()
		for frame in 240:
			var travel := 0.0 if frame < 30 else (1.4 if frame < 90 else (4.6 if frame < 170 else 14.8))
			for horse in actors:
				horse.animate_gait(1.0/60.0, travel/60.0, travel>7.0, false, 0.0, travel>2.0 and travel<7.0)
		if rep > 0:
			samples.append(Time.get_ticks_usec() - start)
	t["horse_us_per_960"] = samples
	for horse in actors:
		horse.free()
	for i in 60:
		await physics_frame
		OS.delay_msec(10)
	print("EQUINE COMPONENTS ",JSON.stringify(t))
	quit(0)
