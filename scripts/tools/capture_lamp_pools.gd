extends SceneTree
## Pair the *same* script on the reference and candidate:
## godot --resolution 960x540 --fixed-fps 60 --audio-driver Dummy \
##   --script res://scripts/tools/capture_lamp_pools.gd -- --out=/absolute/path
## For a regression gate on the candidate add --check. A headless --probe only
## checks scene, fixture and pool selection; it cannot pass the optical gate.
##
## The control retains the flames and emissive glass. Only direct lights and
## ground projection are hidden, so a larger billboard cannot pass this test.
const Atmosphere = preload("res://scripts/world/district_atmosphere.gd")
const Preferences = preload("res://scripts/ui/game_preferences.gd")
const NIGHT := 23 * 60
const NEVSKY := "NevskyProspekt/Avenue/GasLamp8/Glazing"
const PALACE := "Landmarks/SquareDetails/GasLamp5/Glazing"
const BRIDGE := "NevskyProspekt/NevaBridge/GasLamp/Glazing"
const EAST := "EastBankQuarter/GasLamp/Glazing"
const NEAR := Vector3(0, 4, -75)
const FAR := Vector3(0, 9, -23)
var city: Node3D
var camera: Camera3D
var hero: CharacterBody3D
var lighting: Atmosphere
var views: Array[Dictionary] = []
var folder := ""
var check := false
var rendered := false
var failures := 0
var pixel_scale := Vector2.ONE

func _initialize() -> void:
	_run.call_deferred()

func _require(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	for arg in args:
		if arg.begins_with("--out="):
			folder = arg.trim_prefix("--out=")
	check = args.has("--check")
	rendered = DisplayServer.get_name() != "headless"
	if not rendered and (check or not args.has("--probe")):
		push_error("A real rendering display is required; --probe only verifies setup.")
		quit(2)
		return
	if not folder.is_absolute_path() or DirAccess.make_dir_recursive_absolute(folder) != OK:
		push_error("Pass --out=/absolute/path")
		quit(2)
		return
	seed(1899)
	var prefs := Preferences.new()
	prefs.vsync = false
	city = (load(ProjectSettings.get_setting("application/run/world_scene")) as PackedScene).instantiate()
	city.set_meta(&"performance_benchmark", true)
	city.set_meta(&"performance_preferences", prefs)
	root.add_child(city)
	current_scene = city
	prefs.apply_graphics(root)
	lighting = city.get_node("Lighting") as Atmosphere
	hero = city.get_node("PlayerSpawn/Player") as CharacterBody3D
	camera = Camera3D.new()
	city.add_child(camera)
	camera.make_current()
	camera.fov = 53
	for layer in city.find_children("*", "CanvasLayer", true, false):
		layer.hide()
	hero.hide()
	hero.set_physics_process(false)
	lighting.set_process(false)
	# Settle the real city's physics before freezing moving actors. Do not
	# disable the district: doing so also removes its bodies from Jolt.
	for tick in 4:
		await physics_frame
	paused = true
	await _view("nevsky-near", NEVSKY, NEAR)
	await _view("nevsky-far", NEVSKY, FAR)
	await _view("nevsky-far-hero-under", NEVSKY, FAR, NIGHT, false, true)
	await _view("nevsky-wet", NEVSKY, FAR, NIGHT, true)
	await _view("nevsky-twilight", NEVSKY, FAR, 17 * 60 + 30)
	await _view("nevsky-day", NEVSKY, FAR, 12 * 60)
	await _view("palace-near", PALACE, Vector3(53, 4, -211))
	await _view("palace-far", PALACE, Vector3(-5, 10, -213))
	await _view("palace-wet", PALACE, Vector3(-5, 10, -213), NIGHT, true)
	await _view("bridge", BRIDGE, Vector3(-128, 44, -192))
	await _view("east-94m", EAST, Vector3(198, 13, -27))
	await _view("wall-mount", "Buildings/SouthMerchantHouse/DoorDetails/LampGlass", Vector3(2, 3.9, 44))
	await _view("street-eye", NEVSKY, Vector3(1, 2.2, -26))
	# The six-light budget runs out before the radius on dense Nevsky.
	for z in [-61, -59]:
		await _view("budget%d" % z, NEVSKY, Vector3(0.5, 5, z))
	# The sparse Palace Square still has a free slot; cross the actual radius.
	for x in [25, 23, 21]:
		await _view("radius-%d" % x, PALACE, Vector3(x, 8, -213))
	var barrier := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(13, 7, 0.22)
	barrier.mesh = box
	city.add_child(barrier)
	barrier.global_position = (city.get_node(NEVSKY) as Node3D).global_position + Vector3(0, -1, 4.2)
	await _view("behind-wall", NEVSKY, FAR)
	barrier.free()
	for preset in 5:
		prefs.use_preset(preset)
		prefs.apply_graphics(root)
		await _view("preset-%d" % preset, NEVSKY, FAR)
	var report := {"engine":Engine.get_version_info().string, "method":RenderingServer.get_current_rendering_method(),
		"adapter":RenderingServer.get_video_adapter_name() if rendered else "headless", "rendered":rendered,
		"size":[root.size.x, root.size.y], "sites":get_nodes_in_group(&"district_lamp").size(),
		"views":views, "failures":failures}
	var f := FileAccess.open(folder.path_join("pools.json"), FileAccess.WRITE)
	if not f:
		quit(3)
		return
	f.store_string(JSON.stringify(report, "  ") + "\n")
	f.close()
	print("GAS POOL CAPTURE: %s %d sites, %d views, %d failures" % [report.adapter, report.sites, views.size(), failures])
	current_scene = null
	city.queue_free()
	paused = false
	for frame in 3:
		await process_frame
		if rendered:
			await RenderingServer.frame_post_draw
	quit(int(failures > 0))

func _coords(v: Vector3) -> Array:
	return [v.x, v.y, v.z]

func _shot() -> Image:
	for tick in (8 if root.use_taa else 2):
		await process_frame
		await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

func _view(label: String, fixture: String, eye: Vector3, minute := NIGHT, wet := false, under := false) -> void:
	var lamp := city.get_node(fixture) as Node3D
	var origin := lamp.global_position
	var floor_point := origin - Vector3.UP * (2.54 if fixture.ends_with("LampGlass") else 2.78)
	camera.global_position = eye
	camera.look_at(floor_point + Vector3.UP)
	hero.global_position = floor_point if under else Vector3(eye.x, 0.1, eye.z)
	lighting.weather = Atmosphere.Weather.RAIN if wet else Atmosphere.Weather.CLEAR
	lighting._cloud_cover = float(wet)
	lighting._surface_wetness = float(wet)
	lighting._rain_strength = float(wet)
	lighting.restore_city_time(minute)
	lighting._update_lamps(camera)
	lighting._rain.update_field(camera, lighting._rain_strength, 0.12)
	if wet:
		for tick in 150:
			lighting._rain._physics_process(1.0 / 60.0)
			if lighting._rain.stats().pending_tiles == 0:
				break
		_require(lighting._rain.stats().pending_tiles == 0 and lighting._rain.visible, label + " rain field")
	var pool := lighting.get_node_or_null("GroundGasPools") as GeometryInstance3D
	var active := pool != null and pool.visible
	var near: Array[Light3D] = []
	var direct := false
	for light in lighting._lamps:
		if light.visible:
			near.append(light)
			direct = direct or light.global_position.distance_to(origin) < 0.02
	var distance := eye.distance_to(origin)
	var row := {"name":label, "eye":_coords(eye), "hero":_coords(hero.global_position), "fov":camera.fov,
		"fixture":fixture, "source":_coords(origin), "floor":_coords(floor_point), "distance":distance,
		"minute":minute, "wet":wet, "level":lighting._lamp_level(), "local":direct, "near_count":near.size(),
		"batch":active, "profile":lighting._render_profile, "scale":root.scaling_3d_scale, "taa":root.use_taa}
	_require(root.get_camera_3d() == camera and lamp.is_in_group(&"district_lamp"), label + " camera or lamp")
	_require(near.size() <= Atmosphere.LAMP_BUDGETS[lighting._render_profile], label + " budget exceeded")
	if distance > Atmosphere.LAMP_DISTANCE:
		_require(not direct, label + " outside the direct pool")
	if minute == 720:
		_require(not active and near.is_empty(), label + " active at noon")
	if rendered:
		var actual := await _shot()
		_require(actual.save_png(folder.path_join(label + ".png")) == OK, label + " PNG output")
		row.merge({"draws":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			"primitives":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
			"video_bytes":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED),
			"static_bytes":OS.get_static_memory_usage()})
		for light in near:
			light.hide()
		if pool:
			pool.hide()
		var control := await _shot()
		for light in near:
			light.show()
		if pool:
			pool.visible = active
		# Project into the captured image, not the logical canvas. Under
		# canvas_items stretch these can be 960x540 vs 1152x648.
		var canvas := root.get_visible_rect().size
		pixel_scale = Vector2(actual.get_size()) / canvas
		var center := camera.unproject_position(floor_point + Vector3.UP) * pixel_scale
		_require(center.distance_to(Vector2(actual.get_size()) * 0.5) < 1.0, label + " projection mismatch")
		row["canvas"] = [canvas.x, canvas.y]
		row["image"] = [actual.get_width(), actual.get_height()]
		var anchor := Vector2i(camera.unproject_position(floor_point) * pixel_scale)
		var crop := Rect2i(anchor - Vector2i(87, 32), Vector2i(174, 64)).intersection(Rect2i(Vector2i.ZERO, actual.get_size()))
		row["crop"] = [crop.position.x, crop.position.y, crop.size.x, crop.size.y]
		_require(control.get_region(crop).save_png(folder.path_join(label + "-control.png")) == OK, label + " control output")
		row["floor_signal"] = _sample(actual, control, floor_point)
		if label == "bridge":
			var bridge := city.get_node("NevskyProspekt/NevaBridge") as Node3D
			var water := bridge.to_global(Vector3(-14.2, -2.65, -23))
			row["water_signal"] = _sample(actual, control, water, 1.4)
		if check:
			var signal_data: Dictionary = row.floor_signal
			if label in ["nevsky-day", "behind-wall"]:
				_require(signal_data.mean_lift < 1.0, label + " leaked light")
			elif label != "street-eye":
				_require(signal_data.mean_lift > 2.0 and signal_data.warm_pixels >= 4 and signal_data.connected_cells >= 25,
						label + " missing warm ground footprint")
			if label == "bridge":
				_require(row.water_signal.mean_lift < 1.0, "Projection leaked onto distant water")
	views.append(row)
	print("GAS POOL ", JSON.stringify(row))

## Distinct image pixels sampled on a 20 cm world grid beneath the
## glass. Exclude the post, not the surrounding paving. Never count the
## emitter itself as evidence of ground illumination.
func _sample(actual: Image, control: Image, floor_point: Vector3, radius := 2.6) -> Dictionary:
	var pixels := {}
	var warm := {}
	var grid := {}
	var lift := 0.0
	var limit := ceili(radius * 5)
	for z in range(-limit, limit + 1):
		for x in range(-limit, limit + 1):
			var offset := Vector3(x, 0, z) * 0.2
			if offset.length() > radius or offset.length() < 0.4:
				continue
			var xy := Vector2i(camera.unproject_position(floor_point + offset) * pixel_scale)
			if not Rect2i(Vector2i.ZERO, actual.get_size()).has_point(xy):
				continue
			if not pixels.has(xy):
				pixels[xy] = true
				var d := (actual.get_pixelv(xy) - control.get_pixelv(xy)) * 255.0
				lift += d.get_luminance()
				if d.get_luminance() > 3.0 and d.r > d.b + 2.0:
					warm[xy] = true
			if warm.has(xy):
				grid[Vector2i(x, z)] = true
	return {"samples":pixels.size(), "warm_pixels":warm.size(), "mean_lift":lift / maxi(1, pixels.size()),
		"connected_cells":_largest_island(grid)}

## Count connected grid cells, not separate hot pixels on props. This is a
## projected proxy, not an exact area measurement on sloping or occluded ground.
func _largest_island(grid: Dictionary) -> int:
	var largest := 0
	for start: Vector2i in grid.keys():
		if not grid.erase(start):
			continue
		var pending: Array[Vector2i] = [start]
		var count := 0
		while not pending.is_empty():
			var cell: Vector2i = pending.pop_back()
			count += 1
			for step: Vector2i in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP, Vector2i.DOWN]:
				if grid.erase(cell + step):
					pending.append(cell + step)
		largest = maxi(largest, count)
	return largest
