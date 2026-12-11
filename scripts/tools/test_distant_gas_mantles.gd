extends SceneTree
## Actual F5 city: all static mantles follow the clock, independent of the local
## OmniLight pool. This checks world/LOD state, not rendered pixel brightness.
const Atmosphere = preload("res://scripts/world/district_atmosphere.gd")
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func _run() -> void:
	change_scene_to_file("res://scenes/world/petersburg_district.tscn")
	await scene_changed
	var district := current_scene
	var lighting := district.get_node("Lighting") as Atmosphere
	var camera := Camera3D.new()
	district.add_child(camera)
	camera.position = Vector3(198, 3.8, -27)
	camera.look_at(Vector3(101, 2.65, -27))
	camera.make_current()
	lighting._cloud_cover = 0.0
	lighting.set_process(false)
	var markers := get_nodes_in_group(&"district_lamp")
	var batch := lighting._distant_mantles
	var far_site := Vector3(104, 2.826, -34.6)
	var far_pane: GeometryInstance3D
	for marker: Node3D in markers:
		if marker.global_position.distance_to(far_site) < 0.02:
			far_pane = marker as GeometryInstance3D
	_check(far_pane != null, "Missing existing East Bank lamp")
	if far_pane:
		district.get_node("CityRenderChunks").set_profile(1)
		_check(far_pane.visibility_range_end > 0.0 and far_pane.visibility_range_end < camera.position.distance_to(far_site),
				"Far lens must be outside full-detail HLOD")
	_check(batch.multimesh.instance_count == markers.size() and markers.size() > 25,
			"Every registered real fixture needs a lens representation")
	_check(batch.multimesh.mesh is QuadMesh and batch.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
			"Distant flames must be one two-triangle-per-site, non-shadowing draw")
	_check(batch.multimesh.custom_aabb.has_point(lighting.to_local(far_site)), "Glint not in batch bounds")
	lighting.restore_city_time(23 * 60)
	var resource := batch.multimesh
	for tier in 4:
		lighting.set_render_profile(tier)
		lighting._update_lamps(camera)
		_check(batch.visible and batch.multimesh == resource, "Night batch must not vanish with local quality/distance")
		_check(lighting.active_lamp_count() <= Atmosphere.LAMP_BUDGETS[tier], "Approach lights exceed preset")
		for light in lighting._lamps:
			if light.visible:
				_check(camera.global_position.distance_to(light.global_position) < Atmosphere.LAMP_DISTANCE + 0.01,
						"Omni light active beyond near budget")
			_check(not light.shadow_enabled, "Street light acquired a dynamic shadow")
	var budget := lighting.active_lamp_count()
	camera.position += Vector3(500, 0, 0)
	lighting._update_lamps(camera)
	_check(lighting.active_lamp_count() == 0 and batch.visible and batch.multimesh == resource,
			"Leaving all nearby lamps should not affect the static mantle batch")
	camera.add_to_group(&"interior_camera")
	lighting._update_lighting()
	_check(not batch.visible, "Outdoor mantles should not draw for an interior camera")
	camera.remove_from_group(&"interior_camera")
	lighting.restore_city_time(17 * 60 + 30)
	_check(batch.visible and lighting._lamp_level() > 0.0 and lighting._lamp_level() < 1.0, "Twilight transition missing")
	lighting.restore_city_time(12 * 60)
	lighting._update_lamps(camera)
	_check(not batch.visible and lighting.active_lamp_count() == 0, "Clear midday should submit no gas-light batch or nearby lights")
	lighting.index_street_lamps(district)
	_check(batch == lighting._distant_mantles and batch.multimesh.instance_count == markers.size(),
			"Lamp reindex duplicated batch or fixtures")
	print("DISTANT GAS MANTLES: %d indexed sites, %d static triangles, 1 night batch, 0 day batches, %d near at east camera; %d failures" %
			[markers.size(), markers.size() * 2, budget, failures])
	quit(int(failures > 0))
