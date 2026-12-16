extends SceneTree
## godot --headless --path . --script res://scripts/tools/test_minimap_ink_culling.gd

const Plan = preload("res://scripts/ui/district_map_plan.gd")

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failures += 1
		push_error(message)


func _run() -> void:
	if change_scene_to_file(ProjectSettings.get_setting("application/run/world_scene")) != OK:
		quit(2)
		return
	await scene_changed
	await process_frame
	var radar: Control = current_scene.get_node("DistrictHUD/Layout/Minimap")
	radar.set_process(false)
	var plan: Plan = radar._plan
	_check(plan._hud_ink != null and plan._hud_ink.show_behind_parent,
			"Static ink must draw below the live markers and labels")

	var stock_triangles := _triangles(plan._layers)
	var clipped_triangles := _triangles(plan._hud_meshes)
	_check(stock_triangles.counts == clipped_triangles.counts and stock_triangles.total == clipped_triangles.total,
			"Every original vertex, color and overlapping triangle is used exactly as often")
	_check(stock_triangles.translucent == clipped_triangles.translucent,
			"All translucent triangles retain their exact painter order")

	for i in plan._hud_meshes.size():
		var hull := plan._hud_bounds[i]
		var geometry: PackedVector3Array = plan._hud_meshes[i].surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var enclosed := true
		for v in geometry:
			if v.x < hull.position.x - 0.001 or v.y < hull.position.y - 0.001 					or v.x > hull.end.x + 0.001 or v.y > hull.end.y + 0.001:
				enclosed = false
				break
		_check(enclosed, "Discard bounds must conservatively contain every submitted vertex")

	var peak := 0
	var tested := 0
	for extent in [Vector2(192, 192), Vector2(158, 158)]:
		var frame := Rect2(Vector2.ZERO, extent)
		for position in [Vector2(-174.8503, -469.8494) * Plan.SCALE,  # Nevsky
				Vector2(-42.25, -627) * Plan.SCALE,  # Winter Palace
				Vector2(-258, -599) * Plan.SCALE,  # Strelka
				Vector2(436, 52) * Plan.SCALE,  # transparent woodland
				Vector2(675, 46) * Plan.SCALE, Vector2(-768, -512), Vector2.ZERO]:
			for offset in [-0.01, 0.01]:
				plan.position = -position + Vector2(offset, -offset)
				plan.rotation = PI * 0.12 if tested % 5 == 0 else 0.0
				plan.scale = Vector2.ONE * (0.8 if tested % 7 == 0 else 1.0)
				plan.limit_hud_ink(frame)
				var view := plan.transform.affine_inverse() * frame
				for i in plan._hud_bounds.size():
					_check(i in plan._hud_draws or not plan._hud_bounds[i].intersects(view, true),
							"Missing visible ink at a fractional tile edge")
				var drawn := 0
				for i in plan._hud_draws:
					drawn += plan._hud_meshes[i].surface_get_array_len(0) / 3
				peak = maxi(peak, drawn)
				tested += 1
	_check(peak < int(stock_triangles.total * 0.5), "Limit off-glass geometry in the HUD")

	plan.rotation = 0.0
	plan.scale = Vector2.ONE
	plan.position = Vector2(-624, 472)
	var rough_view := Rect2(Vector2.ZERO, Vector2(192, 192))
	plan.limit_hud_ink(rough_view)
	var retained := plan._hud_retained_rect
	var retained_draws := plan._hud_draws
	plan.position += Vector2(0.01, -0.01)
	plan.limit_hud_ink(rough_view)
	_check(plan._hud_retained_rect == retained and plan._hud_draws == retained_draws,
			"Subpixel movement reuses the already retained draw selection")

	# An options-menu resize can occur with marker processing stopped.
	radar._sheet.size += Vector2(70, 50)
	var resized_view := plan.transform.affine_inverse() * Rect2(Vector2.ZERO, radar._sheet.size)
	_check(plan._hud_retained_rect.encloses(resized_view),
			"Resizing the glass updates ink immediately without a player process tick")

	var pause := current_scene.get_node("PauseMenu")
	pause._page("Карта")
	var atlas: Plan = pause._map._plan
	_check(atlas._hud_ink == null and plan._layers == atlas._layers and plan.map_bounds == atlas.map_bounds,
			"Pause atlas still uses the original full geometry, not the HUD subset")
	print("MINIMAP INK: ", tested, " clip cases; ", stock_triangles.total, " stock triangles, ",
			peak, " max selected; ", _failures, " failures")
	quit(int(_failures > 0))


func _triangles(meshes: Array[ArrayMesh]) -> Dictionary:
	var counts: Dictionary[Array, int] = {}
	var total := 0
	var translucent := PackedVector3Array()
	for mesh in meshes:
		var data := mesh.surface_get_arrays(0)
		var points: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
		var colors: PackedColorArray = data[Mesh.ARRAY_COLOR]
		if colors[0].a < 1.0:
			translucent.append_array(points)
		for i in range(0, points.size(), 3):
			var key := [points[i], points[i+1], points[i+2], colors[i], colors[i+1], colors[i+2]]
			counts[key] = counts.get(key, 0) + 1
			total += 1
	return {"counts": counts, "total": total, "translucent": translucent}
