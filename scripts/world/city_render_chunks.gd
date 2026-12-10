extends Node3D

const DISTANT_SHADER = preload("res://materials/city_distant_facade.gdshader")
const TILE_SIZE := 48.0
const CLOSE_RANGE := [48.0, 72.0, 107.0, 132.0]
const DETAIL_RANGE := [55.0, 86.0, 135.0, 172.0]
const SKYLINE_RANGE := [410.0, 590.0, 820.0, 980.0]
const STATIC_ROOTS := [
	"Buildings", "Landmarks", "Infill", "NevskyProspekt", "BackgroundCity",
	"EastBankQuarter", "StreetDetails", "DistrictEdges", "Canal", "Square", "Props", "PalaceStables",
]
const SMALL_NAMES := ["streetlamp", "gaslamp", "bench", "bollard", "grassblade",
	"flower", "glazing", "windowreveal", "brickflue", "fluecap", "drainpipe", "ornament", "shutters"]

var profile := 1
var _distance_scale := 1.0
var _vegetation_scale := 1.0
var _applied_profile := -1
var _proxies: Array[MeshInstance3D] = []
var _facade_details: Array[GeometryInstance3D] = []
var _street_details: Array[GeometryInstance3D] = []
var _vegetation: Array[GeometryInstance3D] = []
var _skyline: Array[GeometryInstance3D] = []
var _occluders: Array[OccluderInstance3D] = []
var _material := ShaderMaterial.new()


func configure(district: Node3D) -> void:
	add_to_group(&"city_render_chunks")
	_material.shader = DISTANT_SHADER
	_material.set_shader_parameter(&"facade_pattern", _window_pattern())
	var tiles := {}
	for name_root in STATIC_ROOTS:
		var root := district.get_node_or_null(name_root)
		if root:
			_collect(root, tiles, name_root == "BackgroundCity")
	for tile in tiles:
		_build_tile(tiles[tile])
	set_profile(profile)


func chunk_count() -> int:
	return _proxies.size()


func set_profile(value: int) -> void:
	profile = clampi(value, 0, CLOSE_RANGE.size() - 1)
	if profile == _applied_profile:
		return
	_applied_profile = profile
	var close: float = CLOSE_RANGE[profile] * _distance_scale
	var detail: float = DETAIL_RANGE[profile]
	var distant: float = SKYLINE_RANGE[profile] * _distance_scale
	for proxy in _proxies:
		var bounds := proxy.get_aabb().size
		var variation: float = proxy.get_meta(&"variation")
		proxy.visibility_range_begin = close + Vector2(bounds.x, bounds.z).length() * 0.21 + variation
		proxy.visibility_range_begin_margin = 7.0
		proxy.visibility_range_end = distant
		proxy.visibility_range_end_margin = 25.0
	for model in _facade_details:
		model.visibility_range_end = close + 115.0
		model.visibility_range_end_margin = 8.0
	for instance in _street_details:
		instance.visibility_range_end = detail
		instance.visibility_range_end_margin = 9.0
	for instance in _vegetation:
		var base := 105.0 if String(instance.name).begins_with("Shrub") else detail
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
	if node.has_meta(&"facade_floors") and _collect_facade(node, tiles):
		return
	var label := String(node.name).to_lower()
	var small := small_prop or SMALL_NAMES.any(func(hint: String) -> bool: return label.contains(hint))
	var geometry := node as GeometryInstance3D
	if geometry:
		if label.begins_with("grassblade") or label.begins_with("flower") or label.begins_with("shrub"):
			_vegetation.append(geometry)
		elif small or (background and label.begins_with("stonebands")):
			_street_details.append(geometry)
		elif background and (label.begins_with("stucco") or label.begins_with("pitchedroof")):
			_skyline.append(geometry)
	for child in node.get_children():
		_collect(child, tiles, background, small)


func _collect_facade(building: Node3D, tiles: Dictionary) -> bool:
	var wall := building.get_node_or_null("Masonry") as MeshInstance3D
	var roof := building.get_node_or_null("PitchedRoof") as MeshInstance3D
	if not wall:
		wall = building.get_node_or_null("PolygonMasonry") as MeshInstance3D
		roof = building.get_node_or_null("HippedRoof") as MeshInstance3D
	if not wall or not roof:
		return false
	var center := to_local(wall.to_global(wall.get_aabb().get_center()))
	var tile := Vector2i(floori(center.x / TILE_SIZE), floori(center.z / TILE_SIZE))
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
	for parts: Array in buildings:
		var wall: MeshInstance3D = parts[1]
		var roof: MeshInstance3D = parts[2]
		_append_shell(mesh, proxy, wall, true)
		_append_shell(mesh, proxy, roof, false)
		if wall.mesh is BoxMesh:
			var box := wall.mesh as BoxMesh
			var relative := proxy.global_transform.affine_inverse() * wall.global_transform
			# Stay fully inside masonry, leaving the facade and any adjacent openings unobstructed.
			occluder_boxes.append(relative.scaled_local(box.size * Vector3(0.87, 0.94, 0.87)))
	proxy.mesh = mesh.commit()
	_proxies.append(proxy)
	for parts: Array in buildings:
		var building: Node3D = parts[0]
		for detail in building.find_children("*", "GeometryInstance3D", true, false):
			var instance := detail as GeometryInstance3D
			instance.visibility_parent = instance.get_path_to(proxy)
			_facade_details.append(instance)
	if not occluder_boxes.is_empty():
		_build_occluder(local_center, occluder_boxes)


func _append_shell(surface: SurfaceTool, proxy: Node3D, model: MeshInstance3D, is_wall: bool) -> void:
	var transform := proxy.global_transform.affine_inverse() * model.global_transform
	var normal_basis := transform.basis.inverse().transposed()
	var tint := Color("#a49b88") if is_wall else Color("#4c5353")
	if model.material_override is ShaderMaterial:
		var baked: Variant = model.material_override.get_shader_parameter(&"tint")
		if not baked is Color:
			baked = model.material_override.get_shader_parameter(&"brick_color")
		if baked is Color:
			tint = baked
	elif model.material_override is BaseMaterial3D:
		tint = model.material_override.albedo_color
	tint = tint.srgb_to_linear()
	tint.a = 1.0 if is_wall else 0.0
	for index in model.mesh.get_surface_count():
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


func _build_occluder(center: Vector3, boxes: Array[Transform3D]) -> void:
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


func _window_pattern() -> ImageTexture:
	var image := Image.create_empty(32, 32, false, Image.FORMAT_RGB8)
	image.fill(Color(1.0, 1.0, 1.0))
	image.fill_rect(Rect2i(12, 8, 8, 15), Color("#aaa7a2"))
	image.fill_rect(Rect2i(13, 9, 6, 12), Color("#727779"))
	image.fill_rect(Rect2i(15, 9, 1, 12), Color("#9b9991"))
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)
