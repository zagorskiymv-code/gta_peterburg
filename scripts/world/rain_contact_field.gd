extends MultiMeshInstance3D
## A camera-local ring of world-anchored tiles. Each unique, jittered drop column
## cycles at a cached real surface; unknown columns stay off. Only newly exposed
## tiles need sampling. Stationary cameras cost no ongoing physics queries.
const CONTACT_SHADER := preload("res://materials/rain_contact.gdshader")
const SIDE := 5
const TILE := 5.0
const SLOTS := SIDE * SIDE
const BAD_CELL := Vector2i(1 << 29, 1 << 29)
const WATER := 2
const SOLID := 1
const NONE := 0
const BUDGETS := [250, 500, 1000, 1550]
const PROBES := [4, 8, 12, 16]

var amount := 500
var _probe_budget := 8
var _per_tile := 20
var _columns: int
var _rows: int
var _last_intensity := -1.0
var _last_ceiling := INF
var _clock := 0.0
var _active := false
var _focus := Vector3.ZERO
var _last_floor_band := 999999
var _center := BAD_CELL
var _cells: Array[Vector2i] = []
var _counts := PackedInt32Array()
var _pending: Array[int] = []
var _water_boxes: Array[AABB] = []
var _water_tiles: Dictionary[Vector2i, Array] = {}
var _empty_water_tile: Array[AABB] = []
var _water_tile_size := 32.0
var _highest_water := -INF
var _arch_tiles: Dictionary = {}
var _ignored_actors: Array[RID] = []
var _surfaces_indexed := false
var _positions := PackedVector3Array()
var _normals := PackedVector3Array()
var _kinds := PackedByteArray()
var _material := ShaderMaterial.new()
var _query := PhysicsRayQueryParameters3D.new()
var _last_probes := 0
var _total_probes := 0

func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_query.collision_mask = 1
	_query.collide_with_areas = false
	_material.shader = CONTACT_SHADER
	material_override = _material
	hide()
	set_physics_process(false)
	set_quality(BUDGETS.find(amount))

func set_quality(quality: int) -> void:
	var q := clampi(quality, 0, BUDGETS.size() - 1)
	if multimesh != null and amount == BUDGETS[q]:
		return
	amount = BUDGETS[q]
	_per_tile = amount / SLOTS
	_columns = ceili(sqrt(float(_per_tile)))
	_rows = ceili(float(_per_tile) / _columns)
	_probe_budget = PROBES[q]
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_custom_data = true
	batch.mesh = multimesh.mesh if multimesh else _rain_mesh()
	batch.instance_count = amount
	multimesh = batch
	_positions.resize(amount)
	_normals.resize(amount)
	_kinds.resize(amount)
	_counts.resize(SLOTS)
	_cells.resize(SLOTS)
	_reset_field()

func update_field(camera: Camera3D, intensity: float, delta: float = 0.0) -> void:
	var active := is_instance_valid(camera) and intensity > 0.001 and not camera.is_in_group(&"interior_camera")
	if not active:
		if _active:
			_active = false
			_last_probes = 0
			hide()
			set_physics_process(false)
		return
	_focus = camera.global_position
	if not _active:
		_active = true
		show()
		set_physics_process(true)
	_clock = fmod(_clock + delta, 4096.0)
	_material.set_shader_parameter(&"rain_clock", _clock)
	if intensity != _last_intensity:
		_last_intensity = intensity
		_material.set_shader_parameter(&"strength", intensity)
	var ceiling := _focus.y + 9.0
	if ceiling != _last_ceiling:
		_last_ceiling = ceiling
		_material.set_shader_parameter(&"ceiling_y", ceiling)

func _reset_field() -> void:
	_center = BAD_CELL
	_last_floor_band = 999999
	_cells.fill(BAD_CELL)
	_counts.fill(0)
	_kinds.fill(NONE)
	_pending.clear()

func _physics_process(_delta: float) -> void:
	if not _active:
		return
	_last_probes = 0
	if not _surfaces_indexed:
		_index_surfaces()
	var center := Vector2i(floori(_focus.x / TILE), floori(_focus.z / TILE))
	var band := floori(_focus.y / 32.0)
	if center != _center or band != _last_floor_band:
		_remap(center, band)
	if _pending.is_empty():
		return
	var space := get_world_3d().direct_space_state
	for _i in _probe_budget:
		if _pending.is_empty():
			break
		# Interleave active tiles, not hundreds of consecutive hits in one tile.
		var slot: int = _pending.pop_back()
		var local_idx := _counts[slot]
		var index := slot * _per_tile + local_idx
		var cell := _cells[slot]
		var seed_value := hash(Vector3i(cell.x, cell.y, local_idx))
		var jitter := Vector2(float(seed_value & 65535), float((seed_value >> 16) & 65535)) / 65536.0
		# Stratified rather than random clumps; hash only shifts within a stratum.
		var xz := Vector2(cell) * TILE + Vector2((local_idx % _columns + jitter.x) / _columns,
				(floori(float(local_idx) / _columns) + jitter.y) / _rows) * TILE
		# A transient actor can cover this column as we first discover it. On
		# the next budgeted probe, sample past it rather than caching its roof.
		if _sample(space, index, xz, float(seed_value % 4093) / 4093.0):
			_counts[slot] += 1
		if _counts[slot] < _per_tile:
			_pending.push_front(slot)
		_last_probes += 1
	_total_probes += _last_probes

func _remap(center: Vector2i, band: int) -> void:
	var band_changed := band != _last_floor_band
	_center = center
	_last_floor_band = band
	var lo := Vector2(center - Vector2i(2, 2)) * TILE
	_material.set_shader_parameter(&"field_min", lo)
	_material.set_shader_parameter(&"field_max", lo + Vector2.ONE * SIDE * TILE)
	custom_aabb = AABB(Vector3(lo.x - 0.5, band * 32.0 - 37.0, lo.y - 0.5),
			Vector3(SIDE * TILE + 1.0, 121.0, SIDE * TILE + 1.0))
	_pending.clear()
	for dz in range(-2, 3):
		for dx in range(-2, 3):
			var cell := center + Vector2i(dx, dz)
			var slot := posmod(cell.x, SIDE) + SIDE * posmod(cell.y, SIDE)
			if _cells[slot] != cell or band_changed:
				_cells[slot] = cell
				_counts[slot] = 0
				# XZ-window clipping already excludes any recycled slot from a
				# different tile; invalidate its height if teleporting vertically.
				if band_changed:
					for k in _per_tile:
						var idx := slot * _per_tile + k
						if _kinds[idx] != NONE:
							multimesh.set_instance_custom_data(idx, Color(0.5, 0.5, 0, NONE))
							_kinds[idx] = NONE
			if _counts[slot] < _per_tile:
				_pending.append(slot)
	_pending.sort_custom(func(a: int, b: int) -> bool:
		return _cells[a].distance_squared_to(center) > _cells[b].distance_squared_to(center))

func _sample(space: PhysicsDirectSpaceState3D, index: int, xz: Vector2, phase: float) -> bool:
	# Start well above roofs/arches, even when the camera is beneath them:
	# do not let an overhead roof turn into rain inside an arcade.
	_query.from = Vector3(xz.x, (_last_floor_band + 1) * 32.0 + 48.0, xz.y)
	_query.to = Vector3(xz.x, _last_floor_band * 32.0 - 36.0, xz.y)
	var hit := space.intersect_ray(_query)
	if not hit.is_empty() and (not hit.collider is StaticBody3D or hit.collider is AnimatableBody3D):
		# Physics-query RIDs are shared for the local field, never multiply
		# ray calls per update. Only static architecture forms a cached endpoint.
		if _ignored_actors.size() >= 128:
			_ignored_actors.clear()
		_ignored_actors.append(hit.rid)
		_query.exclude = _ignored_actors
		return false
	var p := Vector3(xz.x, _query.to.y, xz.y)
	var n := Vector3.UP
	var kind := NONE
	if not hit.is_empty():
		p = hit.position
		n = hit.normal
		# Near-vertical wall edges are not upward splash surfaces.
		if n.y > 0.10:
			kind = SOLID
			# Ordinary buildings have a flat masonry collider below their roof.
			var collider := hit.collider as StaticBody3D
			var label := collider.name
			if label == &"MasonryCollision" or label == &"PolygonMasonryCollision":
				var roof_path := ^"PitchedRoof" if label == &"MasonryCollision" else ^"HippedRoof"
				var roof := collider.get_parent().get_node_or_null(roof_path) as MeshInstance3D
				var roof_hit := _roof_contact(roof)
				if not roof_hit.is_empty() and roof_hit.position.y >= p.y:
					p = roof_hit.position
					n = roof_hit.normal
	# A courtyard vault has a traversable underside and no solid lid. Its
	# camera-local sample can hit the pavement or either pier, not just a
	# single building collider. Test only authored covers in this exact tile.
	var cell := Vector2i(floori(xz.x / TILE), floori(xz.y / TILE))
	if _arch_tiles.has(cell):
		for roof: MeshInstance3D in _arch_tiles[cell]:
			var roof_hit := _roof_contact(roof)
			if not roof_hit.is_empty() and roof_hit.position.y >= p.y:
				p = roof_hit.position
				n = roof_hit.normal
				kind = SOLID
	# The actual top of every registered water plane is below most solid
	# contacts. Equal-height hits still need the original water tie-break.
	if p.y <= _highest_water:
		var tile := Vector2i(floori(xz.x / _water_tile_size), floori(xz.y / _water_tile_size))
		var waters: Array[AABB] = _water_tiles.get(tile, _empty_water_tile)
		var ceiling := _query.from.y
		for water_box in waters:
			var near_edge := water_box.position
			var far_edge := water_box.end
			if xz.x < near_edge.x or xz.x > far_edge.x or xz.y < near_edge.z or xz.y > far_edge.z:
				continue
			if far_edge.y >= p.y and far_edge.y <= ceiling:
				p.y = far_edge.y
				n = Vector3.UP
				kind = WATER
	_positions[index] = p
	_normals[index] = n
	_kinds[index] = kind
	multimesh.set_instance_transform(index, Transform3D(Basis.IDENTITY, p))
	multimesh.set_instance_custom_data(index, Color(n.x * 0.5 + 0.5, n.z * 0.5 + 0.5, phase, kind * 0.5))
	return true

func _roof_contact(roof: MeshInstance3D) -> Dictionary:
	if roof == null:
		return {}
	var mesh := roof.mesh
	if mesh == null:
		return {}
	# Mesh itself caches its triangle accelerator and invalidates it on edits.
	var triangles := mesh.generate_triangle_mesh()
	if triangles == null:
		return {}
	var roof_to_world := roof.global_transform
	var world_to_roof := roof_to_world.affine_inverse()
	var hit := triangles.intersect_segment(world_to_roof * _query.from, world_to_roof * _query.to)
	if not hit.is_empty():
		hit.position = roof_to_world * (hit.position as Vector3)
		var n := (world_to_roof.basis.transposed() * (hit.normal as Vector3)).normalized()
		hit.normal = n if n.y >= 0 else -n
	return hit


func _index_surfaces() -> void:
	_surfaces_indexed = true
	for roof in get_tree().get_nodes_in_group(&"rain_arch_cover"):
		if not roof is MeshInstance3D or roof.mesh == null or roof.get_world_3d() != get_world_3d():
			continue
		var bounds: AABB = roof.global_transform * roof.get_aabb()
		for z in range(floori(bounds.position.z / TILE), floori(bounds.end.z / TILE) + 1):
			for x in range(floori(bounds.position.x / TILE), floori(bounds.end.x / TILE) + 1):
				var tile := Vector2i(x, z)
				if not _arch_tiles.has(tile):
					_arch_tiles[tile] = []
				_arch_tiles[tile].append(roof)
	for area in get_tree().get_nodes_in_group(&"rain_water_surface"):
		if not area is Area3D or area.get_world_3d() != get_world_3d():
			continue
		var collider := area.get_child(0) as CollisionShape3D
		if collider == null or not collider.shape is BoxShape3D:
			continue
		var size: Vector3 = collider.shape.size
		var bounds: AABB = collider.global_transform * AABB(-0.5 * size, size)
		_water_boxes.append(bounds)
		_highest_water = maxf(_highest_water, bounds.end.y)

	# Keep broad river planes from creating a huge number of cells when a
	# world is expanded. Build once from the same world-space, static boxes
	# as the old scan. Register both endpoint cells so a shared edge is inclusive.
	for bounds in _water_boxes:
		_water_tile_size = maxf(_water_tile_size, maxf(bounds.size.x, bounds.size.z) / 16.0)
	for bounds in _water_boxes:
		var first := Vector2i(floori(bounds.position.x / _water_tile_size), floori(bounds.position.z / _water_tile_size))
		var last := Vector2i(floori(bounds.end.x / _water_tile_size), floori(bounds.end.z / _water_tile_size))
		for z in range(first.y, last.y + 1):
			for x in range(first.x, last.x + 1):
				var tile := Vector2i(x, z)
				if not _water_tiles.has(tile):
					var boxes: Array[AABB] = []
					_water_tiles[tile] = boxes
				_water_tiles[tile].append(bounds)


func stats() -> Dictionary:
	return {"active": _active, "amount": amount, "probe_limit": _probe_budget,
		"last_probes": _last_probes, "total_probes": _total_probes, "pending_tiles": _pending.size(),
		"water_patches": _water_boxes.size()}

func contact_snapshot() -> Array[Dictionary]:
	# Diagnostics only; the real-time path never builds an array of contacts.
	var result: Array[Dictionary] = []
	for slot in SLOTS:
		for k in _counts[slot]:
			var i := slot * _per_tile + k
			if _kinds[i] != NONE:
				result.append({"slot": i, "position": _positions[i], "normal": _normals[i], "kind": _kinds[i]})
	return result

func _rain_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for piece in 5: # ribbon; tangent ring; three briefly airborne crown droplets
		for i in [0, 1, 2, 0, 2, 3]:
			var uv: Vector2 = [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN][i]
			st.set_uv(uv)
			st.set_uv2(Vector2(mini(piece, 2), maxi(0, piece - 2)))
			st.set_normal(Vector3.UP)
			# Nondegenerate source quad: shader computes its animated pose.
			st.add_vertex(Vector3(uv.x, 0, uv.y))
	# Keep the five quads and corner order. Share only corners with identical
	# position, UV and UV2 (piece/droplet id) inside a quad.
	st.index()
	return st.commit()
