@tool
extends RefCounted

## Same strategy as city_render_chunks: batch only like geometry, materials
## and shadow flags. Unlike city chunks, batches are local to ONE rigid
## assembly on ONE moving car; no traffic AABB spans multiple vehicles.
const G = preload("res://scripts/world/district_geometry.gd")
const CACHE_LIMIT := 96
static var _unit_box: BoxMesh
static var _unit_cylinder: CylinderMesh
static var _layouts: Dictionary = {}


static func compact(anchor: Node3D, moving_branch: Node3D, fixed_surfaces: Array) -> void:
	if _unit_box == null:
		_unit_box = BoxMesh.new()
		_unit_cylinder = CylinderMesh.new()
		_unit_cylinder.top_radius = 1.0
		_unit_cylinder.bottom_radius = 1.0
		_unit_cylinder.height = 1.0
		_unit_cylinder.radial_segments = 12
	var buckets := {}
	for part in anchor.get_children():
		if part is Node3D:
			_collect(part, part.transform, moving_branch, fixed_surfaces, buckets)
	for key: Array in buckets:
		var parts: Array = buckets[key]
		if parts.size() < 2:
			continue
		var poses: Array[Transform3D] = []
		for part: Array in parts:
			poses.append(part[1])
		# Geometry can be shared across paints and vehicles; a mutable material
		# override belongs to the instance, never to the cached MultiMesh.
		var layout := [key[0], poses]
		var batch: MultiMeshInstance3D
		if _layouts.has(layout):
			batch = MultiMeshInstance3D.new()
			batch.name = "RigidDetails"
			batch.multimesh = _layouts[layout]
			batch.material_override = key[1]
			anchor.add_child(batch, true)
		else:
			G.batch(anchor, "RigidDetails", key[0], key[1], poses)
			batch = anchor.get_child(-1) as MultiMeshInstance3D
			if _layouts.size() < CACHE_LIMIT:
				_layouts[layout] = batch.multimesh
		batch.cast_shadow = key[2]
		batch.layers = key[3]
		for part: Array in parts:
			var source: MeshInstance3D = part[0]
			source.free()


static func _collect(node: Node3D, local: Transform3D, moving_branch: Node3D,
		fixed_surfaces: Array, buckets: Dictionary) -> void:
	if node == moving_branch or not node.visible:
		return
	var part := node as MeshInstance3D
	if part != null and part.get_child_count() == 0 and part.material_override in fixed_surfaces:
		var shape: Mesh
		var dimensions := Vector3.ONE
		if part.mesh is BoxMesh:
			var box := part.mesh as BoxMesh
			if box.subdivide_width == 0 and box.subdivide_height == 0 and box.subdivide_depth == 0:
				shape = _unit_box
				dimensions = box.size
		elif part.mesh is CylinderMesh:
			var tube := part.mesh as CylinderMesh
			if tube.top_radius == tube.bottom_radius and tube.radial_segments == 12 \
					and tube.rings == _unit_cylinder.rings and tube.cap_top and tube.cap_bottom:
				shape = _unit_cylinder
				dimensions = Vector3(tube.top_radius, tube.height, tube.top_radius)
		if shape != null:
			var key := [shape, part.material_override, part.cast_shadow, part.layers]
			if not buckets.has(key):
				buckets[key] = []
			buckets[key].append([part, local.scaled_local(dimensions)])
	for child in node.get_children():
		if child is Node3D:
			_collect(child, local * child.transform, moving_branch, fixed_surfaces, buckets)
