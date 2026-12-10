@tool
extends RefCounted

const Geometry = preload("res://scripts/world/district_geometry.gd")
const FOLIAGE_SHADER := preload("res://materials/district_foliage.gdshader")
const VARIANTS := 4
const BARK_SEGMENTS := 9
const SHADED_GREEN := Color("#304522")
const SUNLIT_GREEN := Color("#82964a")
const SHRUB_DARK := Color("#324628")
const SHRUB_LIGHT := Color("#647a40")

static var _trees: Array[ArrayMesh] = []
static var _shrubs: Array[ArrayMesh] = []
static var _bark: StandardMaterial3D
static var _foliage: ShaderMaterial


static func tree(parent: Node3D, at: Vector3, height: float, trunk_size: Vector3) -> void:
	var seed_value := hash(parent.position + at)
	var variant := posmod(seed_value, VARIANTS)
	if _trees.is_empty():
		_create_materials()
		_trees.resize(VARIANTS)
	if _trees[variant] == null:
		_trees[variant] = _make_linden(variant)

	var trunk := Geometry.group(parent, "Linden", at)
	var visual := Geometry.mesh_part(trunk, "TreeMesh", Vector3.ZERO, _trees[variant], null)
	var size := height / 5.0
	visual.scale = Vector3.ONE * size
	visual.rotation.y = TAU * float(posmod(seed_value, 101)) / 101.0
	visual.extra_cull_margin = 0.15
	Geometry.collider(trunk, "TrunkCollision", Vector3.UP * trunk_size.y * 0.5, trunk_size)


static func shrub(parent: Node3D, at: Vector3, size: float) -> void:
	var seed_value := hash(parent.position + at)
	var variant := posmod(seed_value, VARIANTS)
	if _shrubs.is_empty():
		_create_materials()
		_shrubs.resize(VARIANTS)
	if _shrubs[variant] == null:
		_shrubs[variant] = _make_shrub(variant)

	var visual := Geometry.mesh_part(parent, "Shrub", at, _shrubs[variant], null)
	visual.scale = Vector3.ONE * size
	visual.rotation.y = TAU * float(posmod(seed_value, 101)) / 101.0
	visual.extra_cull_margin = 0.07
	visual.visibility_range_end = 105.0
	visual.visibility_range_end_margin = 12.0


static func _create_materials() -> void:
	if _foliage != null:
		return
	_bark = Geometry.solid_material(Color.WHITE)
	_bark.vertex_color_use_as_albedo = true
	_bark.vertex_color_is_srgb = true
	_foliage = ShaderMaterial.new()
	_foliage.shader = FOLIAGE_SHADER


static func _make_linden(variant: int) -> ArrayMesh:
	var random := RandomNumberGenerator.new()
	random.seed = 3137 + variant
	var wood := SurfaceTool.new()
	wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	wood.set_material(_bark)
	var leaves := SurfaceTool.new()
	leaves.begin(Mesh.PRIMITIVE_TRIANGLES)
	leaves.set_material(_foliage)

	var lower := Vector3.ZERO
	var fork := Vector3(random.randf_range(-0.15, 0.15), 2.0, random.randf_range(-0.15, 0.15))
	var leader := fork + Vector3(random.randf_range(-0.2, 0.2), 1.58, random.randf_range(-0.2, 0.2))
	_branch(wood, lower, fork, 0.21, 0.12)
	_branch(wood, fork, leader, 0.12, 0.033)
	_leaf_cluster(leaves, random, leader + Vector3.UP * 0.65, Vector3(0.69, 0.78, 0.69), 210, 0.21,
			SHADED_GREEN, SUNLIT_GREEN)
	for branch_index in 8:
		var theta := branch_index * 2.39996 + random.randf_range(-0.2, 0.2)
		var outward := Vector3(cos(theta), 0.0, sin(theta))
		var rise := float(branch_index) / 7.0
		var start := fork.lerp(leader, rise * 0.77) - Vector3.UP * 0.24
		var spread := lerpf(1.48, 0.64, rise) * random.randf_range(0.88, 1.12)
		var elbow := start + outward * spread * 0.63 + Vector3.UP * 0.48
		var tip := start + outward * spread + Vector3.UP * random.randf_range(0.85, 1.15)
		var radius := lerpf(0.073, 0.032, rise)
		_branch(wood, start, elbow, radius, radius * 0.61)
		_branch(wood, elbow, tip, radius * 0.61, 0.012)
		var twig := tip.rotated(Vector3.UP, 0.23) + Vector3.UP * 0.20
		_branch(wood, elbow, twig, radius * 0.42, 0.008)
		var canopy := Vector3(0.73, 0.58, 0.70) * random.randf_range(0.86, 1.10)
		_leaf_cluster(leaves, random, (tip + twig) * 0.5, canopy, 178, 0.20, SHADED_GREEN, SUNLIT_GREEN)
	wood.index()
	leaves.index()
	var mesh := wood.commit()
	_append_leaf_lods(mesh, leaves)
	return mesh


static func _make_shrub(variant: int) -> ArrayMesh:
	var random := RandomNumberGenerator.new()
	random.seed = 6203 + variant
	var leaves := SurfaceTool.new()
	leaves.begin(Mesh.PRIMITIVE_TRIANGLES)
	leaves.set_material(_foliage)
	_leaf_cluster(leaves, random, Vector3(0, 0.58, 0), Vector3(0.43, 0.41, 0.42), 123, 0.14,
			SHRUB_DARK, SHRUB_LIGHT)
	for cluster in 5:
		var theta := cluster * TAU / 5.0 + random.randf_range(-0.25, 0.25)
		var center := Vector3(cos(theta) * 0.42, random.randf_range(0.29, 0.49), sin(theta) * 0.38)
		_leaf_cluster(leaves, random, center, Vector3(0.36, 0.32, 0.34), 83, 0.13, SHRUB_DARK, SHRUB_LIGHT)
	leaves.index()
	var mesh := ArrayMesh.new()
	_append_leaf_lods(mesh, leaves)
	return mesh


static func _append_leaf_lods(mesh: ArrayMesh, surface: SurfaceTool) -> void:
	var arrays := surface.commit_to_arrays()
	var detail: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var medium := PackedInt32Array()
	var distant := PackedInt32Array()
	# Each leaf contributes four adjacent triangles. Keep intact leaves across all clusters.
	for leaf in detail.size() / 12:
		if leaf % 3 == 0:
			medium.append_array(detail.slice(leaf * 12, leaf * 12 + 12))
		if leaf % 11 == 0:
			distant.append_array(detail.slice(leaf * 12, leaf * 12 + 12))
	var index := mesh.get_surface_count()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {0.35: medium, 1.4: distant})
	mesh.surface_set_material(index, _foliage)


static func _branch(surface: SurfaceTool, start: Vector3, end: Vector3, base: float, tip: float) -> void:
	var axis := (end - start).normalized()
	var tangent := axis.cross(Vector3.RIGHT).normalized()
	var side := axis.cross(tangent)
	for index in BARK_SEGMENTS:
		var angle := index * TAU / BARK_SEGMENTS
		var next := (index + 1) * TAU / BARK_SEGMENTS
		var a := cos(angle) * tangent + sin(angle) * side
		var b := cos(next) * tangent + sin(next) * side
		var bottom_a := start + a * base
		var bottom_b := start + b * base
		var top_a := end + a * tip
		var top_b := end + b * tip
		var bark := Color("#453729").lerp(Color("#827057"), float((index * 7) % BARK_SEGMENTS) / BARK_SEGMENTS)
		_vertex(surface, bottom_a, a, bark)
		_vertex(surface, top_a, a, bark)
		_vertex(surface, bottom_b, b, bark)
		_vertex(surface, bottom_b, b, bark)
		_vertex(surface, top_a, a, bark)
		_vertex(surface, top_b, b, bark)


static func _leaf_cluster(surface: SurfaceTool, random: RandomNumberGenerator, center: Vector3,
		extent: Vector3, count: int, length: float, dark: Color, light: Color) -> void:
	for index in count:
		var outward := _direction(random)
		var spread := pow(random.randf(), 0.29)
		var origin := center + outward * extent * spread
		var normal := (outward + Vector3.UP * 0.53 + _direction(random) * 0.60).normalized()
		var blade := normal.cross(_direction(random)).normalized()
		var width := normal.cross(blade)
		var half_length := length * random.randf_range(0.41, 0.76)
		var half_width := half_length * random.randf_range(0.52, 0.77)
		var base := origin - blade * half_length
		var tip := origin + blade * half_length
		var left := origin - width * half_width
		var right := origin + width * half_width
		var ridge := origin + normal * half_length * 0.22
		var tint := clampf(0.34 + 0.34 * outward.y + random.randf_range(-0.24, 0.39), 0.0, 1.0)
		var leaf_color := dark.lerp(light, tint)
		var fold_color := leaf_color.darkened(0.12)
		_vertex(surface, base, normal, leaf_color)
		_vertex(surface, right, normal, leaf_color)
		_vertex(surface, ridge, normal, leaf_color)
		_vertex(surface, right, normal, leaf_color)
		_vertex(surface, tip, normal, leaf_color)
		_vertex(surface, ridge, normal, leaf_color)
		_vertex(surface, tip, normal, fold_color)
		_vertex(surface, left, normal, fold_color)
		_vertex(surface, ridge, normal, fold_color)
		_vertex(surface, left, normal, fold_color)
		_vertex(surface, base, normal, fold_color)
		_vertex(surface, ridge, normal, fold_color)


static func _direction(random: RandomNumberGenerator) -> Vector3:
	var azimuth := random.randf_range(0.0, TAU)
	var y := random.randf_range(-1.0, 1.0)
	var horizontal := sqrt(1.0 - y * y)
	return Vector3(cos(azimuth) * horizontal, y, sin(azimuth) * horizontal)


static func _vertex(surface: SurfaceTool, position: Vector3, normal: Vector3, color: Color) -> void:
	surface.set_normal(normal)
	surface.set_color(color)
	surface.add_vertex(position)
