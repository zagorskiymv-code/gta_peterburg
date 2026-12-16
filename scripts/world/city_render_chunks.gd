extends Node3D

const DISTANT_SHADER = preload("res://materials/city_distant_facade.gdshader")
const MASONRY_SHADER = preload("res://materials/district_masonry.gdshader")
const Facades = preload("res://scripts/world/district_facades.gd")
const CACHE_VERSION := 2
const CACHE_FOLDER := "user://city_hlod"
const STREAM_BUDGET := 2
const TILE_SIZE := 48.0
const PACK_MIN := 512
const PACK_LIMIT := 8
const CLOSE_RANGE := [48.0, 72.0, 107.0, 132.0]
const DETAIL_RANGE := [55.0, 86.0, 135.0, 172.0]
const SKYLINE_RANGE := [410.0, 590.0, 820.0, 980.0]
const STATIC_ROOTS := [
	"Buildings", "Landmarks", "Infill", "NevskyProspekt", "BackgroundCity",
	"EastBankQuarter", "StreetDetails", "DistrictEdges", "Canal", "Square", "Props", "PalaceStables",
	"Streets", "QuayAndCourtyardRoutes", "ResidentialCourts", "PalaceEastQuarter",
]
# Closed shells, not the roofs, portico, gates or polygonal courtyards
# attached to these monuments. The existing render meshes stay untouched.
const RESIDENT_MASONRY := [
	^"Landmarks/NewHermitage/MuseumBody",
	^"Landmarks/WinterPalace/WinterPalaceMasonry",
]
const SMALL_NAMES := ["streetlamp", "gaslamp", "bench", "bollard", "grassblade",
	"flower", "glazing", "windowreveal", "brickflue", "fluecap", "drainpipe", "ornament", "shutters"]

var profile := 1
var _tile_size := TILE_SIZE
var _distance_scale := 1.0
var _vegetation_scale := 1.0
var _applied_profile := -1
var _proxies: Array[MeshInstance3D] = []
var _facade_details: Array[GeometryInstance3D] = []
var _facade_shells: Array[GeometryInstance3D] = []
var _street_details: Array[GeometryInstance3D] = []
var _vegetation: Array[GeometryInstance3D] = []
var _skyline: Array[GeometryInstance3D] = []
var _occluders: Array[OccluderInstance3D] = []
var _material := ShaderMaterial.new()
var _stream_records: Array[Dictionary] = []
var _cache_root := ""
var _cache_entries := 0
var _mesh_fingerprints: Dictionary[Mesh, String] = {}
var _last_camera := Vector3.ZERO
var _prefetch_camera := Vector3.ZERO
var _camera_sampled := false
var _last_stream_scan := Vector3.INF
var _last_forecast := Vector3.INF
var _load_queue: Array[Dictionary] = []
var _pending_loads: Array[Dictionary] = []
var _release_queue: Array[Dictionary] = []
var _resident := 0
var _stream_ms := 0.0
var _publications := 0
var _tile_bounds := AABB()
var _bounds_frame := Transform3D.IDENTITY
var _release_radius_sq := 0.0
var _packing: Array[Dictionary] = []
var _parallel := OS.get_processor_count() > 1


## A worker owns exactly one transform snapshot and its result. In particular
## it neither reads MultiMesh nor touches any scene object or rendering RID.
class FacadePacket:
	var poses: Array[Transform3D] = []
	var buffer := PackedFloat32Array()

	func pack() -> void:
		var packed := PackedFloat32Array()
		packed.resize(poses.size() * 12)
		var offset := 0
		for pose in poses:
			# Godot stores three rows with translation in the last column.
			var x := pose.basis.x
			var y := pose.basis.y
			var z := pose.basis.z
			var p := pose.origin
			packed[offset] = x.x
			packed[offset + 1] = y.x
			packed[offset + 2] = z.x
			packed[offset + 3] = p.x
			packed[offset + 4] = x.y
			packed[offset + 5] = y.y
			packed[offset + 6] = z.y
			packed[offset + 7] = p.y
			packed[offset + 8] = x.z
			packed[offset + 9] = y.z
			packed[offset + 10] = z.z
			packed[offset + 11] = p.z
			offset += 12
		buffer = packed


func configure(district: Node3D) -> void:
	add_to_group(&"city_render_chunks")
	_tile_size = float(district.get_meta(&"performance_tile_size", TILE_SIZE))
	_material.shader = DISTANT_SHADER
	_material.set_shader_parameter(&"facade_pattern", _window_pattern())
	_cache_root = _prepare_cache()
	var tiles := {}
	for name_root in STATIC_ROOTS:
		var root := district.get_node_or_null(name_root)
		if root:
			_collect(root, tiles, name_root == "BackgroundCity")
	for tile in tiles:
		_build_tile(tiles[tile])
		_publish_batches(false)
	_add_resident_court_occluders(district)
	_add_resident_masonry_occluders(district)
	# Never defer a missing facade into gameplay. Jobs cannot outlive configure.
	_publish_batches(true)
	_bounds_frame = global_transform
	_mesh_fingerprints.clear()
	set_profile(profile)
	set_process(not _stream_records.is_empty() and DisplayServer.get_name() != "headless")


func chunk_count() -> int:
	return _proxies.size()


func resident_chunk_count() -> int:
	return _resident


func streaming_stats() -> Dictionary:
	return {"resident": _resident, "total": _proxies.size(), "loading": _pending_loads.size(),
		"queued": _load_queue.size() + _release_queue.size(), "publications": _publications,
		"last_ms": _stream_ms}


func set_profile(value: int) -> void:
	profile = clampi(value, 0, CLOSE_RANGE.size() - 1)
	if profile == _applied_profile:
		return
	_applied_profile = profile
	_last_stream_scan = Vector3.INF
	var close: float = CLOSE_RANGE[profile] * _distance_scale
	var detail: float = DETAIL_RANGE[profile]
	var distant: float = SKYLINE_RANGE[profile] * _distance_scale
	# All tile centres share this profile. Round inward to avoid a false
	# early-out at the exact single-precision visibility boundary.
	_release_radius_sq = pow(distant + 179.9, 2)
	for proxy in _proxies:
		var bounds: Vector3 = proxy.get_meta(&"extent")
		var variation: float = proxy.get_meta(&"variation")
		proxy.visibility_range_begin = close + Vector2(bounds.x, bounds.z).length() * 0.21 + variation
		proxy.visibility_range_begin_margin = 7.0
		proxy.visibility_range_end = distant
		proxy.visibility_range_end_margin = 25.0
	for model in _facade_details:
		model.visibility_range_end = (close + 12.0) if profile < 3 else 0.0
		model.visibility_range_end_margin = 8.0
	for model in _facade_shells:
		model.visibility_range_end = 0.0
	for instance in _street_details:
		instance.visibility_range_end = detail
		instance.visibility_range_end_margin = 9.0
	for instance in _vegetation:
		var name_lower := String(instance.name).to_lower()
		var base := detail
		if name_lower.begins_with("treemesh"):
			base = [185.0, 245.0, 350.0, 500.0][profile]
			instance.lod_bias = [0.7, 0.9, 1.0, 1.0][profile]
		elif name_lower.begins_with("shrub"):
			base = minf(105.0, detail + 12.0)
		instance.visibility_range_end = base * _vegetation_scale
		instance.visibility_range_end_margin = 9.0
	for instance in _skyline:
		instance.visibility_range_end = distant
		instance.visibility_range_end_margin = 25.0
	# Software occlusion has the largest payoff in nearby streets where walls hide whole blocks.
	get_viewport().use_occlusion_culling = true


func set_distance_scales(distance: float, vegetation: float) -> void:
	if is_equal_approx(_distance_scale, distance) and is_equal_approx(_vegetation_scale, vegetation):
		return
	_distance_scale = distance
	_vegetation_scale = vegetation
	_applied_profile = -1
	set_profile(profile)


func _collect(node: Node, tiles: Dictionary, background: bool, small_prop := false) -> void:
	if node is CollisionObject3D and not node is StaticBody3D:
		return
	if (node.has_meta(&"facade_floors") or node.has_meta(&"ap4_service_shell")) and _collect_facade(node, tiles):
		return
	var geometry := node as GeometryInstance3D
	if not geometry and node.get_child_count() == 0:
		return
	var label := String(node.name).to_lower()
	var small := small_prop or node.is_in_group(&"courtyard_gate_windows")
	if not small:
		for hint: String in SMALL_NAMES:
			if label.contains(hint):
				small = true
				break
	if geometry:
		if label.begins_with("grassblade") or label.begins_with("flower") or label.begins_with("shrub") or label.begins_with("treemesh"):
			_vegetation.append(geometry)
		elif small or (background and label.begins_with("stonebands")):
			_street_details.append(geometry)
		elif background and (label.begins_with("stucco") or label.begins_with("pitchedroof")):
			_skyline.append(geometry)
	if node.get_child_count() == 0:
		return
	for child in node.get_children():
		_collect(child, tiles, background, small)


func _collect_facade(building: Node3D, tiles: Dictionary) -> bool:
	var wall := building.get_node_or_null("Masonry") as MeshInstance3D
	var roof := building.get_node_or_null("PitchedRoof") as MeshInstance3D
	if not wall:
		wall = building.get_node_or_null("PolygonMasonry") as MeshInstance3D
		roof = building.get_node_or_null("HippedRoof") as MeshInstance3D
	var service := building.has_meta(&"ap4_service_shell")
	if service:
		wall = building.get_node("ServiceBrick") as MeshInstance3D
		roof = building.get_node("ServiceMetalRoof") as MeshInstance3D
	if not wall or not roof:
		return false
	var center := to_local(wall.to_global(wall.get_aabb().get_center()))
	# A distinct tier for additions leaves ALL old tile centres and distance
	# transitions unchanged, including tiles shared with protected landmarks.
	var tile := Vector3i(floori(center.x / _tile_size),floori(center.z / _tile_size),int(service))
	if not tiles.has(tile):
		tiles[tile] = []
	tiles[tile].append([building, wall, roof])
	return true


func _build_tile(buildings: Array) -> void:
	var local_center := Vector3.ZERO
	for parts: Array in buildings:
		var wall := parts[1] as MeshInstance3D
		local_center += to_local(wall.to_global(wall.get_aabb().get_center()))
	local_center /= buildings.size()
	var proxy := MeshInstance3D.new()
	proxy.name = "CityBlock"
	proxy.position = local_center
	proxy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	proxy.material_override = _material
	proxy.visibility_range_begin = CLOSE_RANGE[profile]
	proxy.set_meta(&"variation", fposmod(local_center.x * 0.17 + local_center.z * 0.13, 11.0))
	add_child(proxy, true)
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	var occluder_boxes: Array[Transform3D] = []
	var cached := _cache_path(buildings)
	var use_cache := not cached.is_empty() and FileAccess.file_exists(cached)
	var extent := AABB()
	for parts: Array in buildings:
		var wall: MeshInstance3D = parts[1]
		var roof: MeshInstance3D = parts[2]
		var local_to_proxy := proxy.global_transform.affine_inverse()
		extent = extent.merge(local_to_proxy * wall.global_transform * wall.get_aabb())
		extent = extent.merge(local_to_proxy * roof.global_transform * roof.get_aabb())
		if not use_cache:
			_append_shell(mesh, proxy, wall, true)
			_append_shell(mesh, proxy, roof, false)
		if wall.mesh is BoxMesh:
			var box := wall.mesh as BoxMesh
			var relative := proxy.global_transform.affine_inverse() * wall.global_transform
			# Stay fully inside masonry, leaving the facade and any adjacent openings unobstructed.
			occluder_boxes.append(relative.scaled_local(box.size * Vector3(0.87, 0.94, 0.87)))
		elif wall.has_meta(&"ap4_box_size"):
			var relative := proxy.global_transform.affine_inverse() * wall.global_transform
			var size: Vector3 = wall.get_meta(&"ap4_box_size")
			occluder_boxes.append(relative.scaled_local(size * Vector3(0.87,0.94,0.87)))
		elif parts[0].get_parent().is_in_group(&"perimeter_courtyards"):
			# An entire skewed wing's AABB would incorrectly hide the open well.
			var footprint: PackedVector2Array = parts[0].get_meta(&"plan_polygon")
			var inside := _inscribed_court_box(footprint, wall.get_aabb().size.y)
			if inside.basis.determinant() > 0.0001:
				occluder_boxes.append(local_to_proxy * wall.global_transform * inside)
		elif (parts[0].has_meta(&"ap4_configuration") or parts[0].has_meta(&"ap4_service_shell")) and parts[0].has_meta(&"plan_polygon"):
			# Additional returns can be triangles, trapezoids or irregular convex rings;
			# the axis-aligned bounding boxes of those polygons would occlude open sky.
			var outline: PackedVector2Array = parts[0].get_meta(&"plan_polygon")
			var solid := _inscribed_convex_box(outline, wall.get_aabb().size.y)
			if absf(solid.basis.determinant()) > 0.0001:
				occluder_boxes.append(local_to_proxy * wall.global_transform * solid)
	proxy.set_meta(&"extent", extent.size)
	var saved := use_cache
	if use_cache and DisplayServer.get_name() == "headless":
		proxy.mesh = ResourceLoader.load(cached, "ArrayMesh", ResourceLoader.CACHE_MODE_IGNORE) as ArrayMesh
	if not use_cache or (DisplayServer.get_name() == "headless" and proxy.mesh == null):
		if use_cache:
			for parts: Array in buildings:
				_append_shell(mesh, proxy, parts[1], true)
				_append_shell(mesh, proxy, parts[2], false)
		mesh.index()
		proxy.mesh = mesh.commit()
		saved = not cached.is_empty() and ResourceSaver.save(proxy.mesh, cached, ResourceSaver.FLAG_COMPRESS) == OK
		if saved and not use_cache:
			_cache_entries += 1
	_tile_bounds = AABB(proxy.global_position, Vector3.ZERO) if _proxies.is_empty() else _tile_bounds.expand(proxy.global_position)
	_proxies.append(proxy)
	_resident += int(proxy.mesh != null)
	var batches := {}
	var first_shell := _facade_shells.size()
	var first_detail := _facade_details.size()
	for parts: Array in buildings:
		var building: Node3D = parts[0]
		for detail in building.find_children("*", "GeometryInstance3D", true, false):
			var instance := detail as GeometryInstance3D
			if instance == parts[1] or instance == parts[2]:
				_facade_shells.append(instance)
				continue
			_facade_details.append(instance)
			if instance.get_parent() == building and instance.visible and instance.get_script() == null:
				_collect_batch(instance, batches)
	for key: Array in batches:
		_batch_facade_details(proxy, key, batches[key])
	# Static siblings share a relative path. Compute it only once, never
	# install a dependency on a warm-cache proxy whose mesh is not ready.
	var sources: Array[GeometryInstance3D] = []
	sources.append_array(_facade_shells.slice(first_shell))
	sources.append_array(_facade_details.slice(first_detail))
	var paths: Array[NodePath] = []
	var siblings: Dictionary[Node, NodePath] = {}
	for source in sources:
		var parent := source.get_parent()
		if not siblings.has(parent):
			siblings[parent] = source.get_path_to(proxy)
		var path := siblings[parent]
		paths.append(path)
		if proxy.mesh != null:
			source.visibility_parent = path
	if saved:
		_stream_records.append({"proxy": proxy, "sources": sources, "paths": paths,
				"path": cached, "pending": false, "usable": true})
	if not occluder_boxes.is_empty():
		_build_occluder(local_center, occluder_boxes)


## These mapped courts are outside STATIC_ROOTS. Their masonry already
## stays at full detail at all ranges, with no visibility parent. Use its
## solid interior for native culling; never install a simplified facade or
## use the footprint of an entire block (which would seal the well and gate).
func _add_resident_court_occluders(district: Node3D) -> void:
	for name_root in [&"Capital1899", &"Region1899"]:
		var region := district.get_node_or_null(NodePath(name_root))
		if region == null:
			continue
		for court in region.get_children():
			if not court is Node3D or not court.is_in_group(&"perimeter_courtyards"):
				continue
			var center := Transform3D(Basis.IDENTITY, to_local(court.global_position))
			var world_to_center := (global_transform * center).affine_inverse()
			var solids: Array[Transform3D] = []
			for wing in court.get_children():
				var wall := wing.get_node_or_null("PolygonMasonry") as MeshInstance3D
				if wall == null or not wing.has_meta(&"plan_polygon") or not wall.is_visible_in_tree() \
						or wall.visibility_range_begin != 0.0 or wall.visibility_range_end != 0.0 \
						or not wall.visibility_parent.is_empty() or wall.transparency != 0.0:
					continue
				var material := wall.material_override as ShaderMaterial
				# This specific authored wall is closed masonry, with no
				# alpha, vertex animation or depth exceptions. Do not copy
				# arbitrary visual meshes, fences, roofs or colliders.
				if material == null or material.shader != MASONRY_SHADER:
					continue
				var wing_box := _inscribed_court_box(wing.get_meta(&"plan_polygon"), wall.get_aabb().size.y)
				if wing_box.basis.determinant() > 0.0001:
					solids.append(world_to_center * wall.global_transform * wing_box)
			if not solids.is_empty():
				var occluder := _build_occluder(center.origin, solids)
				occluder.name = "ResidentCourtOccluder"
				occluder.set_meta(&"resident_court", court.get_path())


## Hide geometry that is really behind the intact, continuously drawn
## canal-side shells. These are occlusion volumes only: never replace
## the landmark mesh, modify its material or borrow a physics envelope.
func _add_resident_masonry_occluders(district: Node3D) -> void:
	for path: NodePath in RESIDENT_MASONRY:
		var wall := district.get_node_or_null(path) as MeshInstance3D
		if wall == null or not wall.mesh is BoxMesh or not wall.is_visible_in_tree() \
				or wall.visibility_range_begin != 0.0 or wall.visibility_range_end != 0.0 \
				or not wall.visibility_parent.is_empty() or wall.transparency != 0.0 \
				or wall.layers != 1:
			continue
		var material := wall.material_override as ShaderMaterial
		if material == null or material.shader != MASONRY_SHADER:
			continue
		var bounds := wall.get_aabb()
		var relative := global_transform.affine_inverse() * wall.global_transform
		var center := relative * bounds.get_center()
		var inner := Transform3D(relative.basis.scaled_local(bounds.size * Vector3(0.87, 0.94, 0.87)),
				Vector3.ZERO)
		var occluder := _build_occluder(center, [inner])
		occluder.name = "ResidentMasonryOccluder"
		occluder.set_meta(&"resident_masonry", path)


## Conservative unit-box transform inside a convex courtyard wing. A widened
## street face need not be parallel to the preserved courtyard. Clip both sides
## at the same two perpendicular depths, not the same fraction of each side.
static func _inscribed_court_box(quad: PackedVector2Array, height: float) -> Transform3D:
	var empty := Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3.ZERO)
	if quad.size() != 4 or height <= 0.0:
		return empty
	var along := quad[0].direction_to(quad[1])
	var inward := Vector2(-along.y, along.x)
	var left_depth := inward.dot(quad[3] - quad[0])
	var right_depth := inward.dot(quad[2] - quad[1])
	var depth := minf(left_depth, right_depth)
	if depth < 0.2:
		return empty
	var left := -INF
	var right := INF
	for t: float in [0.12, 0.88]:
		left = maxf(left, along.dot(quad[0].lerp(quad[3], t * depth / left_depth)))
		right = minf(right, along.dot(quad[1].lerp(quad[2], t * depth / right_depth)))
	if right - left < 0.2:
		return empty
	var center := along * ((right + left) * 0.5) + inward * (inward.dot(quad[0]) + depth * 0.5)
	var basis := Basis(Vector3(along.x, 0, along.y), Vector3.UP, Vector3(inward.x, 0, inward.y))
	return Transform3D(basis.scaled_local(Vector3((right - left) * 0.94, height * 0.92, depth * 0.76)),
			Vector3(center.x, height * 0.5, center.y))


## Fit a conservative oriented cuboid within ALL edge half-planes of the actual
## footprint. Convex and either winding only; concave/degenerate outlines get no
## occluder, never a fallback bounding box. Does not change existing legacy volumes.
static func _inscribed_convex_box(p: PackedVector2Array, h: float) -> Transform3D:
	var none := Transform3D(Basis(Vector3.ZERO,Vector3.ZERO,Vector3.ZERO),Vector3.ZERO)
	if p.size() < 3 or h <= 0.0: return none
	var center := Vector2.ZERO
	var axis := Vector2.ZERO
	var max_side := 0.0
	for i in p.size():
		var e := p[(i+1)%p.size()] - p[i]
		var l := e.length_squared()
		if l < 0.000001: return none
		if l > max_side: axis = e.normalized(); max_side = l
		center += p[i]
	center /= p.size()
	var side := Vector2(-axis.y,axis.x)
	var hx := 0.0
	var hz := 0.0
	for v in p:
		hx = maxf(hx,absf((v-center).dot(axis)))
		hz = maxf(hz,absf((v-center).dot(side)))
	if minf(hx,hz) <= 0.02: return none
	var factor := 1.0
	for i in p.size():
		var e := p[(i+1)%p.size()] - p[i]
		var n := e.orthogonal().normalized()
		if n.dot(center-p[i]) < 0.0: n = -n
		for v in p:
			if n.dot(v-p[i]) < -0.001: return none
		var distance := n.dot(center-p[i])
		var support := hx*absf(n.dot(axis)) + hz*absf(n.dot(side))
		if support <= 0.0001: return none
		factor = minf(factor,distance/support)
	if factor*minf(hx,hz) < 0.10: return none
	var basis := Basis(Vector3(axis.x,0,axis.y),Vector3.UP,Vector3(side.x,0,side.y))
	return Transform3D(basis.scaled_local(Vector3(1.84*hx*factor,h*0.90,1.84*hz*factor)),
		Vector3(center.x,h*0.5,center.y))


func _collect_batch(instance: GeometryInstance3D, batches: Dictionary) -> void:
	var mesh: Mesh
	var scale := Vector3.ONE
	if instance is MeshInstance3D and instance.mesh is BoxMesh and instance.material_override != null:
		mesh = instance.mesh
		var box := mesh as BoxMesh
		var material := instance.material_override
		# The masonry shader samples in world space. Keep the original mesh for local-space shaders.
		if material is ShaderMaterial and material.shader == MASONRY_SHADER and box.subdivide_width == 0 \
				and box.subdivide_height == 0 and box.subdivide_depth == 0:
			mesh = Facades.unit_box
			scale = box.size
	elif instance is MultiMeshInstance3D and instance.multimesh != null:
		var source := instance.multimesh as MultiMesh
		if source.use_colors or source.use_custom_data or source.visible_instance_count != -1:
			return
		mesh = source.mesh
	if mesh == null or instance.material_overlay != null:
		return
	var key := [mesh, instance.material_override, instance.cast_shadow, instance.layers]
	if not batches.has(key):
		batches[key] = []
	batches[key].append([instance, scale])


func _batch_facade_details(proxy: MeshInstance3D, key: Array, sources: Array) -> void:
	if sources.size() < 2:
		return
	var local := proxy.global_transform.affine_inverse()
	var packet := FacadePacket.new()
	for entry: Array in sources:
		var source := entry[0] as GeometryInstance3D
		var pose := (local * source.global_transform).scaled_local(entry[1])
		if source is MultiMeshInstance3D:
			var source_mesh := source.multimesh as MultiMesh
			for index in source_mesh.instance_count:
				packet.poses.append(pose * source_mesh.get_instance_transform(index))
		else:
			packet.poses.append(pose)
		source.hide()
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = key[0]
	multi.instance_count = packet.poses.size()
	var task := -1
	if _parallel and packet.poses.size() >= PACK_MIN and _packing.size() < PACK_LIMIT:
		task = WorkerThreadPool.add_task(packet.pack, false, "Facade transform buffer")
	if task >= 0:
		_packing.append({"task": task, "packet": packet, "mesh": multi})
	else:
		packet.pack()
		multi.buffer = packet.buffer
	var batch := MultiMeshInstance3D.new()
	batch.name = "StaticFacadeDetails"
	batch.multimesh = multi
	batch.material_override = key[1]
	batch.cast_shadow = key[2]
	batch.layers = key[3]
	batch.position = proxy.position
	add_child(batch, true)
	_facade_details.append(batch)


func _publish_batches(final: bool) -> void:
	for index in range(_packing.size() - 1, -1, -1):
		var item := _packing[index]
		var task: int = item.task
		if not final and not WorkerThreadPool.is_task_completed(task):
			continue
		var status := WorkerThreadPool.wait_for_task_completion(task)
		var packet: FacadePacket = item.packet
		var mesh: MultiMesh = item.mesh
		if status != OK or packet.buffer.size() != mesh.instance_count * 12:
			packet.pack()
		mesh.buffer = packet.buffer
		_packing.remove_at(index)


func _append_shell(surface: SurfaceTool, proxy: Node3D, model: MeshInstance3D, is_wall: bool) -> void:
	var transform := proxy.global_transform.affine_inverse() * model.global_transform
	var normal_basis := transform.basis.inverse().transposed()
	for index in model.mesh.get_surface_count():
		var tint := _shell_tint(model, is_wall,index).srgb_to_linear()
		tint.a = 1.0 if is_wall else 0.0
		var arrays := model.mesh.surface_get_arrays(index)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var indices: Variant = arrays[Mesh.ARRAY_INDEX]
		var indexed: bool = indices != null and not indices.is_empty()
		var count: int = indices.size() if indexed else points.size()
		for ordinal in count:
			var vertex: int = indices[ordinal] if indexed else ordinal
			var normal := normals[vertex]
			var tangent := Vector3.UP.cross(normal).normalized()
			surface.set_normal((normal_basis * normal).normalized())
			surface.set_color(tint)
			surface.set_uv(Vector2(points[vertex].dot(tangent) / 2.45, points[vertex].y / 2.65))
			surface.add_vertex(transform * points[vertex])


func _shell_tint(model: MeshInstance3D, is_wall: bool, surface := 0) -> Color:
	var tint := Color("#a49b88") if is_wall else Color("#4c5353")
	var active := model.get_active_material(surface)
	if active is ShaderMaterial:
		var baked: Variant = active.get_shader_parameter(&"tint")
		if not baked is Color:
			baked = active.get_shader_parameter(&"brick_color")
		if baked is Color:
			tint = baked
	elif active is BaseMaterial3D:
		tint = active.albedo_color
	return tint


func _prepare_cache() -> String:
	var root := CACHE_FOLDER
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--proxy-cache="):
			root = argument.get_slice("=", 1)
	var directory := DirAccess.open(root)
	if directory == null and DirAccess.make_dir_recursive_absolute(root) != OK:
		return ""
	for file in DirAccess.get_files_at(root):
		if file.begins_with("hlod-") and file.ends_with(".res"):
			_cache_entries += 1
	return root


func _cache_path(buildings: Array) -> String:
	if _cache_root.is_empty():
		return ""
	var fingerprint := PackedStringArray([str(CACHE_VERSION), Engine.get_version_info().string])
	for parts: Array in buildings:
		for index in [1, 2]:
			var model := parts[index] as MeshInstance3D
			fingerprint.append(var_to_str(model.global_transform))
			for surface in model.mesh.get_surface_count():
				fingerprint.append(var_to_str(_shell_tint(model, index == 1,surface)))
			if not _mesh_fingerprints.has(model.mesh):
				var surfaces := PackedStringArray()
				for surface in model.mesh.get_surface_count():
					surfaces.append(str(hash(model.mesh.surface_get_arrays(surface))))
				_mesh_fingerprints[model.mesh] = "|".join(surfaces)
			if not _mesh_fingerprints[model.mesh].is_empty():
				fingerprint.append(_mesh_fingerprints[model.mesh])
	var path := _cache_root.path_join("hlod-" + "|".join(fingerprint).sha256_text() + ".res")
	if _cache_entries >= 512 and not FileAccess.file_exists(path):
		return ""
	return path


func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null or delta <= 0.0:
		return
	if camera.is_in_group(&"interior_camera"):
		# Interiors are offset vertically. Keep the street resident for the return trip.
		_camera_sampled = false
		_stream_ms = 0.0
		return
	var camera_at := camera.global_position
	var step := camera_at - _last_camera if _camera_sampled else Vector3.ZERO
	_last_camera = camera_at
	_camera_sampled = true
	var forecast := (step / delta).limit_length(30.0) if step.length_squared() < 400.0 else Vector3.ZERO
	_prefetch_camera = camera_at + forecast
	var started := Time.get_ticks_usec()
	var changed := camera_at.distance_squared_to(_last_stream_scan) >= 16.0 \
			or _prefetch_camera.distance_squared_to(_last_forecast) >= 64.0
	if not changed and _pending_loads.is_empty() and _load_queue.is_empty() and _release_queue.is_empty():
		_stream_ms = 0.0
		return
	if changed:
		_last_stream_scan = camera_at
		_last_forecast = _prefetch_camera
		_queue_streaming(camera_at)
	for index in range(_pending_loads.size() - 1, -1, -1):
		var record := _pending_loads[index]
		var status := ResourceLoader.load_threaded_get_status(record.path)
		if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			continue
		var proxy := record.proxy as MeshInstance3D
		var mesh: ArrayMesh
		if status != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			mesh = ResourceLoader.load_threaded_get(record.path) as ArrayMesh
		record.pending = false
		record.usable = mesh != null
		_pending_loads.remove_at(index)
		if record.usable and _stream_distance(proxy) < proxy.visibility_range_end + 124.0:
			proxy.mesh = mesh
			_resident += 1
			_publications += 1
			_set_dependencies(record, true)
	for index in mini(STREAM_BUDGET, _release_queue.size()):
		var record := _release_queue.pop_back() as Dictionary
		_set_dependencies(record, false)
		record.proxy.mesh = null
		_resident -= 1
	while not _load_queue.is_empty() and _pending_loads.size() < STREAM_BUDGET:
		var record := _load_queue.pop_back() as Dictionary
		record.pending = ResourceLoader.load_threaded_request(record.path, "ArrayMesh", false,
				ResourceLoader.CACHE_MODE_IGNORE) == OK
		record.usable = record.pending
		if record.pending:
			_pending_loads.append(record)
	_stream_ms = float(Time.get_ticks_usec() - started) / 1000.0


func _stream_distance(proxy: MeshInstance3D) -> float:
	var center := proxy.global_position
	return minf(center.distance_to(_last_camera), center.distance_to(_prefetch_camera))


func _queue_streaming(camera_at: Vector3) -> void:
	_load_queue.clear()
	_release_queue.clear()
	# Once all tiles are resident only the current camera can release a tile.
	# The farthest corner of their AABB is a conservative upper bound. Keep
	# the full per-tile test for partial residency, outliers and moved worlds.
	if _resident == _proxies.size() and global_transform == _bounds_frame:
		var farthest := (camera_at - _tile_bounds.get_center()).abs() + _tile_bounds.size * 0.5
		if farthest.length_squared() < _release_radius_sq:
			return
	for record in _stream_records:
		var proxy := record.proxy as MeshInstance3D
		var limit := proxy.visibility_range_end + 120.0
		if proxy.mesh != null:
			if proxy.global_position.distance_to(camera_at) > limit + 60.0:
				_release_queue.append(record)
		elif record.usable and not record.pending:
			var priority := _stream_distance(proxy)
			if priority < limit:
				record.priority = priority
				_load_queue.append(record)
	_load_queue.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.priority > b.priority)


func _set_dependencies(record: Dictionary, enabled: bool) -> void:
	var sources: Array[GeometryInstance3D] = record.sources
	var paths: Array[NodePath] = record.paths
	var none := NodePath()
	for i in sources.size():
		sources[i].visibility_parent = paths[i] if enabled else none


func _exit_tree() -> void:
	# Consume the outstanding ResourceLoader requests before tearing down the renderer.
	for record in _pending_loads:
		ResourceLoader.load_threaded_get(record.path)


func _build_occluder(center: Vector3, boxes: Array[Transform3D]) -> OccluderInstance3D:
	var box := BoxMesh.new()
	var arrays := box.surface_get_arrays(0)
	var unit_vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var unit_triangles: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var vertices := PackedVector3Array()
	var triangles := PackedInt32Array()
	for transform in boxes:
		var offset := vertices.size()
		for vertex in unit_vertices:
			vertices.append(transform * vertex)
		for index in unit_triangles:
			triangles.append(offset + index)
	var volume := ArrayOccluder3D.new()
	volume.set_arrays(vertices, triangles)
	var instance := OccluderInstance3D.new()
	instance.name = "MasonryOccluder"
	instance.position = center
	instance.occluder = volume
	add_child(instance, true)
	_occluders.append(instance)
	return instance


func _window_pattern() -> ImageTexture:
	var image := Image.create_empty(32, 32, false, Image.FORMAT_RGB8)
	image.fill(Color(1.0, 1.0, 1.0))
	image.fill_rect(Rect2i(12, 8, 8, 15), Color("#aaa7a2"))
	image.fill_rect(Rect2i(13, 9, 6, 12), Color("#727779"))
	image.fill_rect(Rect2i(15, 9, 1, 12), Color("#9b9991"))
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)
