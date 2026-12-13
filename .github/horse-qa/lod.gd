extends SceneTree
const Agent = preload("res://scripts/systems/traffic_agent.gd")
const Car = preload("res://scripts/vehicles/traffic_victoria.gd")
const Carriage = preload("res://scripts/vehicles/horse_carriage.gd")
const Frames = preload("res://scripts/ui/frame_metrics.gd")
const Preferences = preload("res://scripts/ui/game_preferences.gd")
var world: Node3D
var fleet: Node3D
var camera: Camera3D
var agents: Array[Node3D] = []
var rendered := false


func _initialize() -> void:
	_run.call_deferred()
func _run() -> void:
	seed(1660)
	_setup()
	var coach = agents[6].get_child(agents[6].get_child_count()-1)
	for i in 60:
		await physics_frame
	var peak := 0.0
	var failures := 0
	for dz in [9.0, 52.0, 102.0, 8.0]:
		var n := 0
		var samples := []
		for i in 96:
			camera.global_position=agents[6].global_position+Vector3(1.4,1.6,dz)
			camera.look_at(agents[6].global_position+Vector3.UP)
			var start := Time.get_ticks_usec()
			await physics_frame
			samples.append(Time.get_ticks_usec() - start)
			n += int(coach._visual_time == 0.0)
			for agent in agents.slice(6):
				var c = agent.get_child(agent.get_child_count()-1)
				for side in 2:
					var grip:Vector3 = c._coachman.visual.rein_grip(side).global_position
					var bit:Vector3 = c._horse.bit_attachment(side).global_position
					peak = maxf(peak,grip.distance_to(c._reins[side].to_global(Vector3.BACK*.5)))
					peak = maxf(peak,bit.distance_to(c._reins[side].to_global(Vector3.FORWARD*.5)))
					peak = maxf(peak,c._horse.shaft_attachment(side).global_position.distance_to(c._shafts[side].to_global(Vector3.FORWARD*.5)))
		samples.sort()
		var expected := 96 if dz < 38 else (48 if dz<70 else 24)
		if n != expected or peak>0.0002: failures+=1
		print("FLEET LOD ",dz,"m ticks=",n," expected=",expected," peak_mm=",peak*1000.0," median_us=",samples[48]," p95_us=",samples[91])
	print("FLEET INVENTORY ",JSON.stringify(_inventory()))
	world.queue_free()
	agents.clear()
	for i in 60:
		await physics_frame
		OS.delay_msec(10)
	print("FLEET CHECK failures=",failures)
	quit(int(failures>0))
func _setup() -> void:
	world = Node3D.new()
	world.name = "TransportBench"
	root.add_child(world)
	current_scene = world
	camera = Camera3D.new()
	world.add_child(camera)
	camera.current = true
	camera.fov = 68.0
	var sky := WorldEnvironment.new()
	sky.environment = Environment.new()
	sky.environment.background_mode = Environment.BG_COLOR
	sky.environment.background_color = Color("64717b")
	sky.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	sky.environment.ambient_light_color = Color.WHITE
	sky.environment.ambient_light_energy = 0.45
	world.add_child(sky)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -32, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 65.0
	world.add_child(sun)
	var floor_body := StaticBody3D.new()
	floor_body.name = "NevskyRoad"
	var ground := BoxMesh.new()
	ground.size = Vector3(95, 0.2, 550)
	var floor_mesh := MeshInstance3D.new()
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("67645f")
	floor_mesh.material_override = material
	floor_mesh.mesh = ground
	floor_body.add_child(floor_mesh)
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = ground.size
	floor_body.add_child(shape)
	floor_body.position.y = -0.10
	world.add_child(floor_body)
	fleet = Node3D.new()
	fleet.name = "Fleet"
	world.add_child(fleet)
	for i in 10:
		var lane := Path3D.new()
		lane.name = "Lane%d" % i
		lane.curve = Curve3D.new()
		var x := float(i % 5 - 2) * 4.0
		lane.curve.add_point(Vector3(x, 0.02, 75.0))
		lane.curve.add_point(Vector3(x, 0.02, -190.0))
		world.add_child(lane)
		var a := Agent.new()
		a.name = "Transport%02d" % i
		fleet.add_child(a)
		var car := i < 6
		a.setup(lane, Agent.Profile.AUTOMOBILE if car else Agent.Profile.CARRIAGE, 75.0 if i < 5 else 62.0, false)
		# Normal road-agent logic, sensors, visual callbacks and drivers run unmodified.
		var choices: Array[Path3D] = [lane]
		a.enable_roaming(choices, 0.9 + float(i % 4) * 0.025)
		if car:
			var model := Car.new()
			model.paint_index = i % 5
			model.costume_index = i
			a.add_child(model)
		else:
			var coach := Carriage.new()
			coach.livery = i - 6
			a.add_child(coach)
		agents.append(a)
	_pose_camera(true)

func _pose_camera(visible_fleet: bool) -> void:
	var center := Vector3.ZERO
	for a in agents:
		center += a.global_position
	center = center / agents.size() + Vector3.UP
	var offset := Vector3(9, 8, 24)
	camera.global_position = center + offset
	camera.look_at(center if visible_fleet else center + offset * 2.0)

func _inventory() -> Dictionary:
	var counts := {"mesh_instances": 0, "mesh_surfaces": 0, "caster_surfaces": 0, "unique_meshes": 0, "unique_materials": 0}
	var meshes := {}
	var materials := {}
	for node in fleet.find_children("*", "GeometryInstance3D", true, false):
		if not node.is_visible_in_tree():
			continue
		var m: Mesh
		if node is MeshInstance3D:
			m = node.mesh
		elif node is MultiMeshInstance3D and node.multimesh != null:
			m = node.multimesh.mesh
		if m == null:
			continue
		counts.mesh_instances += 1
		meshes[m] = true
		for surface in m.get_surface_count():
			counts.mesh_surfaces += 1
			counts.caster_surfaces += int(node.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
			var mat: Material = node.get_active_material(surface) if node is MeshInstance3D else node.material_override
			if mat == null:
				mat = m.surface_get_material(surface)
			if mat != null:
				materials[mat] = true
	counts.unique_meshes = meshes.size()
	counts.unique_materials = materials.size()
	return counts

