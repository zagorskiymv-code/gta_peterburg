extends SceneTree
## godot --headless --script res://scripts/tools/test_gas_pool_masks.gd
## Check the real city's cached visibility, NOT screen brightness. The latter
## requires a rendering display and capture_lamp_pools.gd -- --check --out=...
const Atmosphere = preload("res://scripts/world/district_atmosphere.gd")
const Pools = preload("res://scripts/world/gas_light_pools.gd")
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _expect(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)

func _mask(batch: Pools) -> Image:
	var material := batch.material_override as ShaderMaterial
	var texture := material.get_shader_parameter("wall_depth") as Texture2D
	return texture.get_image()

func _run() -> void:
	seed(1899)
	var scene := load(ProjectSettings.get_setting("application/run/world_scene")) as PackedScene
	var city := scene.instantiate() as Node3D
	city.set_meta(&"performance_benchmark", true)
	city.set_meta(&"performance_preferences", preload("res://scripts/ui/game_preferences.gd").new())
	root.add_child(city)
	current_scene = city
	var atmosphere := city.get_node("Lighting") as Atmosphere
	var batch := atmosphere.get_node("GroundGasPools") as Pools
	var initial := _mask(batch)
	var markers := get_nodes_in_group(&"district_lamp")
	var count := markers.size()
	_expect(count > 100 and batch.multimesh.instance_count == count, "One receiver per real gas fixture")
	_expect(batch.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			and batch.gi_mode == GeometryInstance3D.GI_MODE_DISABLED, "Receiver should not cast shadows or GI")
	if initial.get_size() != Vector2i(Pools.SECTORS, count):
		push_error("Missing per-source angular masks")
		quit(1)
		return
	for frame in 3:
		await physics_frame
	var state := city.get_world_3d().direct_space_state
	var point := PhysicsPointQueryParameters3D.new()
	point.collision_mask = 1
	var embedded := 0
	for row in count:
		var lamp := markers[row] as Node3D
		# A few existing markers sit inside static masonry. Never let them
		# illuminate streets on the other side; do not move the landmarks.
		point.position = lamp.global_position
		var blocked := false
		for hit in state.intersect_point(point):
			if hit.collider is StaticBody3D and not hit.collider is AnimatableBody3D:
				blocked = true
		var reach := 0.0
		for s in Pools.SECTORS:
			reach = maxf(reach, initial.get_pixel(s, row).r * Pools.RADIUS)
		embedded += int(blocked)
		_expect(reach == 0.0 if blocked else reach > 1.0, "Bad visibility mask at " + str(lamp.get_path()))
	# Whether reindexed during _ready or after the fleet spawns, no carriage
	# or pedestrian may be burned into the static visibility cache.
	atmosphere.index_street_lamps(city)
	_expect(initial.get_data() == _mask(batch).get_data(), "Reindex captured transient geometry")
	_expect(batch == atmosphere.get_node("GroundGasPools"), "Reindex replaced the batch")
	var sample := city.get_node("NevskyProspekt/Avenue/GasLamp8/Glazing") as Node3D
	var row := markers.find(sample)
	var screen := AnimatableBody3D.new()
	screen.sync_to_physics = false
	var box := BoxShape3D.new()
	box.size = Vector3(0.25, 4, 2)
	var collider := CollisionShape3D.new()
	collider.shape = box
	screen.add_child(collider)
	screen.position = city.to_local(sample.global_position + Vector3(-1.7, -1, 0))
	city.add_child(screen)
	var side := Pools.SECTORS / 2
	_expect(initial.get_pixel(side, row).r > 0.5, "Expected an open ray facing the street")
	atmosphere.index_street_lamps(city)
	_expect(initial.get_data() == _mask(batch).get_data(), "Moving obstacle baked into the street")
	var wall := StaticBody3D.new()
	wall.position = screen.position
	city.add_child(wall)
	collider.reparent(wall)
	screen.free()
	atmosphere.index_street_lamps(city)
	_expect(_mask(batch).get_pixel(side, row).r * Pools.RADIUS < 1.8, "An actual wall did not clip the projection")
	wall.free()
	atmosphere.index_street_lamps(city)
	_expect(initial.get_data() == _mask(batch).get_data(), "Removed wall left a permanent gap")

	var player := city.get_node("PlayerSpawn/Player")
	var camera := player.get_game_camera() as Camera3D
	camera.make_current()
	var mesh := batch.multimesh
	atmosphere.restore_city_time(1380)
	for profile in 4:
		atmosphere.set_render_profile(profile)
		atmosphere._update_lamps(camera)
		_expect(batch.visible and batch.multimesh == mesh, "Quality change lost the static pools")
		_expect(atmosphere.active_lamp_count() <= Atmosphere.LAMP_BUDGETS[profile], "Local light budget")
	camera.add_to_group(&"interior_camera")
	atmosphere._update_lighting()
	atmosphere._update_lamps(camera)
	_expect(not batch.visible and atmosphere.active_lamp_count() == 0, "Outdoor light in an interior")
	camera.remove_from_group(&"interior_camera")
	atmosphere._update_lighting()
	_expect(batch.visible and batch.multimesh == mesh, "Pool failed to return outdoors")
	atmosphere.restore_city_time(720)
	_expect(not batch.visible, "Outdoor projection active at midday")
	print("GAS POOL MASKS: %d sources, %d embedded, %d sectors checked; %d failures" %
			[count, embedded, initial.get_data_size(), failures])
	quit(int(failures > 0))
