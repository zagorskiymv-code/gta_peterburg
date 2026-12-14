extends SceneTree
const Car = preload("res://scripts/vehicles/benz_victoria.gd")
const Agent = preload("res://scripts/systems/traffic_agent.gd")
const Traffic = preload("res://scripts/vehicles/traffic_victoria.gd")
const G = preload("res://scripts/world/district_geometry.gd")
const TYPES := [preload("res://scenes/vehicles/benz_victoria.tscn"),preload("res://scenes/vehicles/racer_1899.tscn")]
var camera := Camera3D.new()
var rate := int(OS.get_environment("HZ"))
var mode := OS.get_environment("VARIANT")
var out := OS.get_environment("WHEEL_OUT")
var errors := 0
var count := 0

func _initialize() -> void:
	_run.call_deferred()

func _run():
	root.add_child(camera)
	camera.fov = 38.0
	camera.make_current()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#a6c7d5")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.ambient_light_energy = 0.78
	root.world_3d.environment = env
	var sun := DirectionalLight3D.new()
	root.add_child(sun)
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	var track := Node3D.new()
	root.add_child(track)
	G.box(track,"Road",Vector3.DOWN*.25,Vector3(300,.5,300),G.solid_material(Color("#737177")),true)
	var lane := Path3D.new()
	lane.curve = Curve3D.new()
	lane.curve.add_point(Vector3.ZERO)
	lane.curve.add_point(Vector3.FORWARD*130)
	track.add_child(lane)
	for kind in [0,1,2]:
		for side in [1,-1]:
			var lead
			var model
			var kmh:float
			sun.rotation_degrees = Vector3(-40,55*side,0)
			if kind <= 1:
				var car := TYPES[kind].instantiate() as Car
				track.add_child(car)
				lead = car
				model = car.model
				car.reset_drive(Transform3D(Basis.IDENTITY,Vector3.UP*.035))
				for tick in 10:
					await physics_frame
				car.set_drive_input(1.0,0.0,false)
				car.dynamics.planar_velocity=Vector3.FORWARD*car.top_speed_kmh/3.6
			else:
				var agent := Agent.new()
				track.add_child(agent)
				agent.setup(lane,Agent.Profile.AUTOMOBILE,8.0)
				var traffic := Traffic.new()
				agent.add_child(traffic)
				lead = agent
				model = traffic._model
				agent.speed=5.3
			for tick in 24:
				await physics_frame
			var test := "%s-%s-%d-%s" % [mode,["Victoria","Racer","Traffic"][kind],rate,"right" if side>0 else "left"]
			var data:= []
			for frame in 10:
				await process_frame
				kmh = lead.road_speed_kmh if kind<2 else lead.speed*3.6
				if kmh < [24.0,48.0,18.0][kind]:
					errors += 1
				camera.global_position = lead.to_global(Vector3(4.6*side,1.85,2.35))
				camera.look_at(lead.to_global(Vector3(0,0.85,0)))
				var hubs: Array = []
				for i in ([1,3] if side>0 else [0,2]):
					var center: Vector3 = model._axles[i].global_position
					var p: Vector3 = camera.to_local(center)
					var x: Vector3 = camera.global_basis.transposed()*Vector3.RIGHT
					var y: Vector3 = camera.global_basis.transposed()*Vector3.UP
					var z: Vector3 = camera.global_basis.transposed()*Vector3.BACK
					hubs.append([[p.x,p.y,p.z],[x.x,x.y,x.z],[y.x,y.y,y.z],[z.x,z.y,z.z],model._radii[i]])
				data.append([kmh,hubs])
				if DisplayServer.get_name() == "headless":
					continue
				await RenderingServer.frame_post_draw
				var image := root.get_texture().get_image()
				if image.save_png(out.path_join("%s-%d.png" % [test,frame])) != OK: errors += 1
				count += 1
			var file:=FileAccess.open(out.path_join(test+".json"),FileAccess.WRITE)
			file.store_string(JSON.stringify(data))
			file.close()
			print("TRACKED ",test," km/h ",kmh," position ",lead.global_position)
			lead.free()
	track.free()
	root.get_node("AudioManager").free()
	for f in 5:
		OS.delay_msec(60)
		await process_frame
	print("OPTICAL_RESULT %s %d Hz %d full perspective frames errors=%d"% [mode,rate,count,errors])
	quit(int(count!=60 or errors>0))
