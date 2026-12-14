extends SceneTree
## The actual streamed city must own every new wing; its occluders must not be
## bounding boxes spanning gateways or courtyard voids, especially on rhombi.
const Chunks = preload("res://scripts/world/city_render_chunks.gd")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/world_scene"))
	await scene_changed
	var chunks := current_scene.get_node("CityRenderChunks") as Chunks
	var plots := get_nodes_in_group(&"perimeter_courtyards")
	var wings := 0
	var checked := 0
	var failures := 0
	var proxies := {}
	for plot: Node3D in plots:
		for wing: Node3D in plot.find_children("*", "Node3D", false, false):
			var wall := wing.get_node_or_null("PolygonMasonry") as MeshInstance3D
			if wall == null:
				continue
			wings += 1
			var roof := wing.get_node("HippedRoof") as MeshInstance3D
			var proxy := wall.get_node_or_null(wall.visibility_parent) if not wall.visibility_parent.is_empty() else null
			if proxy == null or proxy.get_parent() != chunks or roof.visibility_parent.is_empty() or roof.get_node(roof.visibility_parent) != proxy:
				printerr("No HLOD shell: ", wing.get_path()); failures += 1
			else:
				proxies[proxy] = true
			var footprint: PackedVector2Array = wing.get_meta(&"plan_polygon")
			var box := Chunks._inscribed_court_box(footprint, wall.get_aabb().size.y)
			if box.basis.determinant() > 0.0001:
				for x: float in [-0.5, 0.5]:
					for z: float in [-0.5, 0.5]:
						var inner := box * Vector3(x, 0.5, z)
						checked += 1
						if inner.y >= wall.get_aabb().end.y or not Geometry2D.is_point_in_polygon(Vector2(inner.x,inner.z), footprint):
							printerr("Occluder leaks through real wall: ", wing.get_path()); failures += 1
	if plots.size() < 15 or wings != 5 * plots.size() or checked < 3 * wings or proxies.size() < 3:
		failures += 1
	print("COURTYARD HLOD: %d / %d plot wings, %d resident chunk dependencies, %d occluder corner checks, %d failures" % [wings, 5*plots.size(),proxies.size(),checked,failures])
	quit(int(failures > 0))
