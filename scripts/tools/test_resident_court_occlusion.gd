extends SceneTree

## godot --headless --path . --script res://scripts/tools/test_resident_court_occlusion.gd
## Inspect the geometry installed by the actual game world, not a stand-in
## occluder. Also verify the supported gate and open-sky sight lines.
const Chunks = preload("res://scripts/world/city_render_chunks.gd")
var failures := 0
var checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr(label)


func _run() -> void:
	change_scene_to_file("res://scenes/world/petersburg_district.tscn")
	await scene_changed
	var chunks := current_scene.get_node("CityRenderChunks") as Chunks
	var recorded := {}
	var triangle_count := 0
	var masonry := {}
	for occluder in chunks._occluders:
		if occluder.has_meta(&"resident_masonry"):
			var path: NodePath = occluder.get_meta(&"resident_masonry")
			_check(not masonry.has(path), "Duplicate resident masonry: " + String(path))
			masonry[path] = occluder
		if not occluder.has_meta(&"resident_court"):
			continue
		var court := current_scene.get_node(occluder.get_meta(&"resident_court")) as Node3D
		_check(not recorded.has(court), "Duplicate occluder: " + String(court.get_path()))
		recorded[court] = occluder
		triangle_count += _inspect_court(occluder, court)
	var courts := 0
	for name_root in [&"Capital1899", &"Region1899"]:
		for node in current_scene.get_node(NodePath(name_root)).get_children():
			if node.is_in_group(&"perimeter_courtyards"):
				courts += 1
				_check(recorded.has(node), "Missing resident occluder: " + String(node.get_path()))
	_check(courts >= 14 and recorded.size() == courts, "Regional court coverage")
	_check(triangle_count >= 840, "Fewer than 70 masonry wing boxes")
	_check(masonry.size() == Chunks.RESIDENT_MASONRY.size(), "Resident landmark shell coverage")
	for path in Chunks.RESIDENT_MASONRY:
		if masonry.has(path):
			_inspect_masonry(masonry[path], current_scene.get_node(path))
	for preset in 4:
		chunks.set_profile(preset)
		for path in masonry:
			var wall := current_scene.get_node(path) as MeshInstance3D
			_check(_has_no_range_limit(wall), "Preset hid resident shell: " + String(path))
		for court in recorded:
			for wing in court.get_children():
				var wall := wing.get_node_or_null("PolygonMasonry") as MeshInstance3D
				if wall != null:
					_check(_has_no_range_limit(wall),
							"Preset changed full-detail masonry: " + String(wall.get_path()))
	print("RESIDENT OCCLUSION: %d courts, %d court triangles, %d opaque landmark cores, %d checks, %d failures" %
			[courts, triangle_count, masonry.size(), checks, failures])
	quit(int(failures > 0))


func _has_no_range_limit(wall: MeshInstance3D) -> bool:
	return wall.is_visible_in_tree() and wall.visibility_parent.is_empty() \
			and wall.visibility_range_begin == 0.0 and wall.visibility_range_end == 0.0


func _inspect_masonry(node: OccluderInstance3D, wall: MeshInstance3D) -> void:
	var shape := node.occluder as ArrayOccluder3D
	_check(wall.mesh is BoxMesh and shape.indices.size() == 36, "Expected a closed masonry core")
	var bounds := wall.get_aabb().grow(-0.02)
	for corner in shape.vertices:
		_check(bounds.has_point(wall.to_local(node.to_global(corner))),
				"Landmark occluder outside the actual opaque shell")


func _inspect_court(node: OccluderInstance3D, court: Node3D) -> int:
	var shape := node.occluder as ArrayOccluder3D
	var vertices := PackedVector3Array()
	var owners: Array[Node3D] = []
	for v in shape.vertices:
		var p := node.to_global(v)
		vertices.append(court.to_local(p))
		var owner: Node3D
		for wing in court.get_children():
			var wall := wing.get_node_or_null("PolygonMasonry") as MeshInstance3D
			if wall == null:
				continue
			var local := wall.to_local(p)
			var outline: PackedVector2Array = wing.get_meta(&"plan_polygon")
			var bounds := wall.get_aabb()
			if local.y > bounds.position.y and local.y < bounds.end.y 					and Geometry2D.is_point_in_polygon(Vector2(local.x, local.z), outline):
				owner = wing
				break
		_check(owner != null, "Occluder corner outside opaque masonry: " + String(court.get_path()))
		owners.append(owner)
	var indices := shape.indices
	for t in range(0, indices.size(), 3):
		var owner := owners[indices[t]]
		_check(owner != null and owners[indices[t + 1]] == owner and owners[indices[t + 2]] == owner,
				"An occluder triangle spans two wings or a courtyard void")
	var outside: Vector2 = court.get_meta(&"court_gate_outer")
	var inside: Vector2 = court.get_meta(&"court_gate_inner")
	var outward: Vector2 = court.get_meta(&"court_gate_outward")
	var across := Vector2(-outward.y, outward.x)
	for lateral: float in [-1.25, -0.75, 0.0, 0.75, 1.25]:
		var start := outside + 1.2 * outward + lateral * across
		var end := inside - 1.2 * outward + lateral * across
		for y: float in [0.35, 1.15, 2.0]:
			_check(not _hits(Vector3(start.x, y, start.y), Vector3(end.x, y, end.y), vertices, indices),
					"Gate sight line sealed: " + String(court.get_path()))
	var well: PackedVector2Array = court.get_meta(&"court_inner")
	var center := Vector2.ZERO
	for corner in well:
		center += corner / well.size()
	for corner in well:
		var p := center.lerp(corner, 0.8)
		_check(not _hits(Vector3(p.x, 0.1, p.y), Vector3(p.x, 30.0, p.y), vertices, indices),
				"Open courtyard sky sealed: " + String(court.get_path()))
	return indices.size() / 3


func _hits(a: Vector3, b: Vector3, verts: PackedVector3Array, ix: PackedInt32Array) -> bool:
	for i in range(0, ix.size(), 3):
		if Geometry3D.segment_intersects_triangle(a, b, verts[ix[i]], verts[ix[i+1]], verts[ix[i+2]]) != null:
			return true
	return false
