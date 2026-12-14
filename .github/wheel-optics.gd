extends SceneTree
const Model = preload("res://scripts/vehicles/victoria_model.gd")
const G = preload("res://scripts/world/district_geometry.gd")
var camera := Camera3D.new()
var rate := int(OS.get_environment("HZ"))
var mode := OS.get_environment("VARIANT")
var out := OS.get_environment("WHEEL_OUT")
var errors := 0
var total := 0
var flips := 0

func _initialize() -> void:
	_run.call_deferred()

func _run():
	root.add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 1.75
	camera.make_current()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#afafb0")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.ambient_light_energy = 0.7
	root.world_3d.environment = env
	var sun := DirectionalLight3D.new()
	root.add_child(sun)
	sun.light_energy = 1.0
	for kind in ["Victoria", "Racer", "Traffic"]:
		for side in [1,-1]:
			var speed: float = 5.3 if kind == "Traffic" else ((50.0 if kind == "Racer" else 25.0) / 3.6)
			sun.rotation_degrees = Vector3(-40, 55 * side, 0)
			await _case(kind, speed, side)
			if kind != "Traffic" and mode != "valve":
				await _case(kind, -1.8, side)
	print("OPTICAL_RESULT %s %d Hz %d pairs, %d backward, %d errors" % [mode,rate,total,flips,errors])
	quit(int(total != (96 if mode == "valve" else 160) or errors > 0 or (mode == "candidate" and flips != 0) or (mode != "candidate" and flips == 0)))

func _case(kind:String,speed:float, side:int):
	var car := Model.new()
	car.racing = kind == "Racer"
	root.add_child(car)
	var wheels := [1,3] if side > 0 else [0,2]
	if mode == "valve": # plausible once-per-turn brass valve; not a pattern change
		for i in wheels:
			var marker := G.box(car._axles[i], "Valve", Vector3(0.015 * side,car._radii[i] - 0.103,0),Vector3(0.016,0.061,0.022), car._brass)
			marker.transform = Transform3D(Basis(Vector3.RIGHT,PI/12.0),Vector3.ZERO)*marker.transform
	var focus := Vector3(0,0.72,0)
	camera.global_position = focus+Vector3.RIGHT*side*6
	camera.look_at(focus)
	var counts := [0,0]
	var angles := [0.0,0.0]
	var first := [Vector2.ZERO,Vector2.ZERO]
	var motion := [Vector2.ZERO,Vector2.ZERO]
	var test := "%s-%s%d-%s-%d-%s" % [mode,kind,rate,"right" if side > 0 else "left",side,"forwards" if speed > 0 else "reverse"]
	for frame in 10:
		await process_frame
		if frame > 0:
			for tick in int(round(60.0 / rate)):
				if kind == "Traffic":
					car.animate_running_gear(speed / 60.0, 0.0)
				else:
					car.animate_wheels(PackedFloat32Array([speed,speed,speed,speed]),0.0,0.0,1.0/60)
		if DisplayServer.get_name() == "headless":
			continue
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		if image.save_png(out.path_join("%s-%d.png" % [test,frame])) != OK:
			errors += 1
		for j in 2:
			var i: int = wheels[j]
			var scale := image.get_height() / camera.size
			var relative: Vector3 = car._axles[i].global_position - focus
			var center := Vector2(image.get_size()) * 0.5 + Vector2(-side * relative.z, -relative.y) * scale
			var phase := _spectrum(image, center, car._radii[i]*scale)
			# A fixed body, wheel arch, or scenery has its own stationary 12th
			# harmonic. Difference *pixels* in time (equivalently their linear
			# moments) to measure the phase of moving detail alone.
			var delta:Vector2 = phase - first[j]
			if frame >= 2:
				var previous:Vector2 = motion[j]
				var step := rad_to_deg(previous.angle_to(delta)) / 12.0 * side * signf(speed)
				angles[j] += step
				if step <= 0:
					flips += 1
					counts[j] += 1
				total += 1
			motion[j] = delta
			first[j] = phase
	print("OPTICAL %s front/rear apparent: %.2f / %.2f deg; wrong: %s / 8" % [test,angles[0]/8,angles[1]/8,str(counts)])
	car.free()

# Angular Fourier component over the annulus in actual rendered pixels.
func _spectrum(image:Image,center:Vector2,radius:float)->Vector2:
	var moment := Vector2.ZERO
	for j in 720:
		var a := TAU * j / 720
		var ray := Vector2.from_angle(a) * radius
		var strength := 0.0
		for n in 20:
			var pixel := Vector2i(center + ray*(0.36+0.027*n))
			strength += image.get_pixelv(pixel).get_luminance()
		moment += Vector2.from_angle(a*12.0) * strength
	if moment.length() < 1.0:
		errors += 1
	return moment
