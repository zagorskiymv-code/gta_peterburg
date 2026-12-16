extends SceneTree
## Exercise the production camera poll (not a forced light refresh). The budget
## may change slots, but only after their renderer-side accents have faded.
const Lighting := preload("res://scripts/world/district_atmosphere.gd")
const ROUTES := [
	[Vector3(-49, 2.1, -113), Vector3(-49, 2.1, -67)],
	[Vector3(-65, 2.1, -92.42), Vector3(-33, 2.1, -92.42)],
	[Vector3(0.7, 2.2, -19), Vector3(0.7, 2.2, -149)],
	[Vector3(-14, 2.4, -202), Vector3(-83, 2.4, -246)],
	[Vector3(-91, 3.8, -215), Vector3(-201, 3.8, -255)],
	[Vector3(50, 2.8, -27), Vector3(198, 2.8, -27)],
	# Main map: Admiralty → Anichkov, University Embankment and the
	# movable crossing between the two banks of the Bolshaya Neva.
	[Vector3(-208, 2.2, -487), Vector3(104, 2.2, -415)],
	[Vector3(-390, 2.2, -506), Vector3(-296, 2.2, -574)],
	[Vector3(-420, 4.0, -506), Vector3(-304, 4.0, -443)],
]
var lights: Lighting
var camera: Camera3D
var ticks := 0
var swaps := 0
var jumps := 0
var hot_swaps := 0
var mismatches := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	seed(1899)
	var city := (load(ProjectSettings.get_setting("application/run/world_scene")) as PackedScene).instantiate()
	city.set_meta(&"performance_benchmark", true)
	root.add_child(city)
	current_scene = city
	camera = Camera3D.new()
	current_scene.add_child(camera)
	camera.make_current()
	lights = current_scene.get_node("Lighting")
	lights.set_process(false)
	lights.day_duration = 1.0e12
	lights.restore_city_time(1380)
	for tier in Lighting.LAMP_BUDGETS.size():
		lights.set_render_profile(tier)
		for route in ROUTES:
			for rate in [30, 60, 120]:
				_travel(route[0], route[1], 18.0, rate)
			_travel(route[0], route[1], 4.05, 30)
	print("GAS HANDOFF: %d camera ticks, %d exposed slot changes, %d jumps, %d nonzero swaps, %d mismatches" %
			[ticks, swaps, jumps, hot_swaps, mismatches])
	quit(int(jumps + hot_swaps + mismatches > 0 or swaps == 0))

func _travel(a: Vector3, b: Vector3, speed: float, hz: int) -> void:
	camera.global_position = a
	lights._lamp_sample_position = Vector3.INF
	lights._lamp_elapsed = 0.0
	lights._update_lamps(camera)
	var previous := _accents()
	var steps := ceili(a.distance_to(b) * hz / speed)
	for i in steps:
		var from := camera.global_position
		var interval := lights._ground_pools._handoff
		camera.global_position = a.lerp(b, float(i + 1) / steps)
		lights._process(1.0 / hz)
		ticks += 1
		var now := _accents()
		var next := lights._ground_pools._handoff
		# An order statistic of lamp distances cannot move faster than the
		# eye. A full metre of change in one walking tick causes visible steps.
		if (not previous.is_empty() and not now.is_empty()
				and absf(next.y - interval.y) > from.distance_to(camera.global_position) + 0.001):
			jumps += 1
		for site: Vector3 in previous + now:
			if site in previous and site in now:
				continue
			swaps += 1
			if (site in previous and site.distance_to(camera.global_position) < interval.y - 0.001
					or site in now and site.distance_to(from) < next.y - 0.001):
				hot_swaps += 1
		previous = now

func _accents() -> Array[Vector3]:
	var visible: Array[Vector3] = []
	var pools := lights._ground_pools
	if pools._material.get_shader_parameter(&"handoff") != pools._handoff:
		mismatches += 1
	for light in lights._lamps:
		if not light.visible or pools._embedded.has(light.global_position):
			continue
		var fade := Vector2(light.distance_fade_begin, light.distance_fade_begin + light.distance_fade_length)
		if not light.distance_fade_enabled or fade.x >= fade.y or not fade.is_equal_approx(pools._handoff):
			mismatches += 1
		visible.append(light.global_position)
	return visible
