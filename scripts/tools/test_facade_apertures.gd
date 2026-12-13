extends SceneTree
## Check the actual façade batches, not the projected blueprint. Even hidden
## sources matter: CityRenderChunks reuses their transforms in its near batches.
## Run with a real rendering server (software Vulkan or GL works):
## godot --disable-render-loop --script res://scripts/tools/test_facade_apertures.gd
const DISTRICT := preload("res://scenes/world/petersburg_district.tscn")
const Registry := preload("res://scripts/world/city_building_registry.gd")
const MAX_DEPTH := 0.54
const GAP := 0.0005
# Inventory of shared openings on 586d257; the hand-built Singer store and
# bespoke monuments use independent meshes and are not part of this generator.
const MINIMUM := {&"WindowsGlass":9653, &"BasementLights":1509, &"ArchedFanlights":367,
	&"DormerGlass":72, &"DoubleDoor":102, &"CourtDoor":89, &"BalconyDoorGlass":2}
const OPENINGS := [&"WindowsGlass", &"BasementLights", &"ArchedFanlights",
	&"DormerGlass", &"DoubleDoor", &"CourtDoor", &"ShopDoor", &"BalconyDoorGlass"]
const BLOCKERS := [&"StoneTrim", &"StoneCourses", &"Cornice", &"ClassicalColumns",
	&"Plinth", &"Portal", &"FacadeOrnaments", &"WindowReveals", &"CutStoneBase",
	&"WindowsSurround", &"Signboard", &"ShopLintel", &"DormerCasing", &"BalconySlab",
	&"HippedRoof", &"PitchedRoof", &"CastIronAndRainpipes", &"Downpipes", &"BrickFlues", &"FlueCaps", &"Chimney"]

# Measured returns on rectangular joined lots. The lists deliberately name
# exposed corners; internal party walls and protected neighbours are not new lots.
const JOINS := {
	&"SouthTenement": [&"SouthStreetCorner"],
	&"InnerQuayWarehouse": [&"NorthCourtRange"],
	&"CrossingCorner": [&"LaneShop"],
	&"SouthWestWing": [&"SouthEndWing"],
	&"SouthEastWing": [&"SouthEndWing", &"CrossWingEast"],
	&"NorthEastWing": [&"CrossWingEast"],
	&"SouthEndWing": [&"SouthEastWing"],
	&"CrossWingWest": [&"NorthWestWing"],
	&"GardenSouthReturn": [&"QuayLodging", &"NorthEndWing"],
	&"OuterQuayFrontLink": [&"MiddleCourtEastWing"],
	&"QuayMerchant": [&"LowerCourtSouthRange"],
	&"QuayLodging": [&"GardenEastRange"],
	&"GardenEastRange": [&"QuayLodging"],
	&"QuayCustoms": [&"SouthCourtRange"],
}
# Upper bounds from the original returns; burying a partly visible pane
# completely in a wall must not be accepted as a repair.
const MAX_SEALED := {
	&"SouthTenement": 10, &"InnerQuayWarehouse": 2, &"QuayCustoms": 6,
	&"QuayMerchant": 5, &"SouthWestWing": 8, &"SouthEastWing": 11,
	&"NorthEastWing": 3, &"SouthEndWing": 8, &"CrossWingWest": 3,
	&"QuayLodging": 5, &"CrossingCorner": 8, &"GardenEastRange": 3,
	&"GardenSouthReturn": 9, &"OuterQuayFrontLink": 4,
}
const CORNER_DOORS := [&"QuayMerchant", &"QuayLodging", &"QuayCustoms"]

class Part:
	var name: StringName
	var inverse: Transform3D
	var bounds: AABB
	var local_box: AABB
	var faces: PackedVector3Array

	func _init(label: StringName, t: Transform3D, mesh: Mesh) -> void:
		name = label
		inverse = t.affine_inverse()
		local_box = mesh.get_aabb()
		bounds = t * local_box
		if not mesh is BoxMesh:
			faces = mesh.get_faces()

	func blocks(start: Vector3, end: Vector3) -> bool:
		var p := inverse * start
		var q := inverse * end
		if local_box.intersects_segment(p, q) == null:
			return false
		if faces.is_empty():
			return true
		# Do not mistake the box around a pitched roof / tapered shaft for stone.
		for i in range(0, faces.size(), 3):
			if Geometry3D.segment_intersects_triangle(p, q, faces[i], faces[i + 1], faces[i + 2]) != null:
				return true
		return false


var _lots := {}
var _joined := 0
var _tested_doors := 0
var _counts := {}
var _conflicts := {}
var _errors := 0
var _owners := 0
var _obscured := {}
var _sealed := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		printerr("FACADE APERTURES: renderer required; dummy MultiMesh transforms are identity")
		quit(2)
		return
	seed(1899)
	change_scene_to_packed(DISTRICT)
	await scene_changed
	var owners := get_nodes_in_group(Registry.GROUP)
	for building in owners:
		_lots[building.name] = building
	for building: Node3D in owners:
		if building.has_node("WindowsGlass"):
			_audit(building)
	# Missing, hidden-by-deletion, or empty fixtures shouldn't make this pass.
	if _owners < 253:
		printerr("Expected at least 253 generated buildings")
		_errors += 1
	for key in MINIMUM:
		if _counts.get(key, 0) < MINIMUM[key]:
			printerr("Missing openings for ", key)
			_errors += 1
	if _joined != JOINS.size() or _tested_doors != CORNER_DOORS.size():
		printerr("Missing joined façade or corner door")
		_errors += 1
	_east_north(_lots.get(&"MainStreetNorthWing"))
	_errors += _obscured.size()
	for key in _sealed:
		if _sealed[key] > MAX_SEALED.get(key, 0):
			printerr("More openings buried in the party wall of ", key)
			_errors += 1
	print("FACADE JOINS: ", _joined, " returns, ", _tested_doors, " corner doors")
	print("FACADE APERTURES: ", _owners, " buildings, ", _counts, " covered openings: ", _obscured.size(), ", blockers ", _conflicts,
			", ", _errors, " failures")
	quit(int(_errors != 0))


func _audit(building: Node3D) -> void:
	_owners += 1
	var blockers: Array[Part] = []
	var apertures: Array = []
	_collect(building, Transform3D.IDENTITY, blockers, apertures)
	for group: Array in apertures:
		for t: Transform3D in group[1]:
			_trace(building, group[0], t, group[2], blockers)
	if not JOINS.has(building.name):
		return
	_joined += 1
	for key in JOINS[building.name]:
		var peer := _lots.get(key) as Node3D
		if not peer or not peer.has_node("Masonry"):
			printerr("Missing joined lot ", key)
			_errors += 1
			continue
		var offset := building.global_transform.affine_inverse() * peer.global_transform
		var wall := peer.get_node("Masonry") as MeshInstance3D
		var shell := offset * wall.transform * wall.get_aabb()
		blockers.clear()
		_collect(peer, offset, blockers, [], true)
		for group: Array in apertures:
			for t: Transform3D in group[1]:
				_trace(building, group[0], t, group[2], blockers, shell)


func _collect(building: Node3D, offset: Transform3D, blockers: Array[Part], apertures: Array, neighbour := false) -> void:
	for child in building.get_children():
		var label := StringName(str(child.name).rstrip("0123456789"))
		var opening := label in OPENINGS
		if (opening and neighbour) or (not opening and label not in BLOCKERS):
			continue
		var mesh: Mesh
		var poses: Array[Transform3D] = []
		if child is MultiMeshInstance3D:
			var mm: MultiMesh = child.multimesh
			mesh = mm.mesh
			for i in mm.instance_count:
				poses.append(child.transform * mm.get_instance_transform(i))
		elif child is MeshInstance3D:
			mesh = child.mesh
			poses.append(child.transform)
		if opening:
			_counts[label] = _counts.get(label, 0) + poses.size()
			apertures.append([label, poses, mesh.get_aabb()])
		else:
			for t in poses:
				# Only full-height rainpipes, not balcony bars or fanlight spokes.
				if label == &"CastIronAndRainpipes" and t.basis.y.length() < 1.1:
					continue
				blockers.append(Part.new(label, offset * t, mesh))


func _trace(building: Node3D, label: StringName, t: Transform3D, box: AABB, blocks: Array[Part], shell := AABB()) -> void:
	var normal := t.basis.z.normalized()
	var center := t * (box.get_center() + Vector3.BACK * box.size.z * 0.5) + normal * GAP
	var x := t.basis.x * box.size.x
	var y := t.basis.y * box.size.y
	# On independent joined wings measure the immediate reveal only. A
	# neighbouring pitched roof further in the foreground is not a collision.
	var step := normal * (0.20 if shell.has_volume() else MAX_DEPTH)
	# Broad phase in owner's coordinate system. Exclude backing masonry,
	# intended crossbars, fanlight spokes, balcony railings and door hardware.
	var half := (x.abs() + y.abs() + step.abs()) * 0.5
	var bounds := AABB(center + step * 0.5 - half, half * 2.0)
	var covered := false
	if shell.has_volume():
		# The selected lots share orthogonal, solid walls. Test both outer
		# edges against the actual wall volume, not just its surface triangles.
		var left := center - x * 0.49
		var right := center + x * 0.49
		var a: bool = shell.intersects_segment(left, left + step) != null
		var b: bool = shell.intersects_segment(right, right + step) != null
		if label == &"DoubleDoor" and building.name in CORNER_DOORS:
			_tested_doors += 1
			var record: Resource = building.get_meta(&"city_building")
			var entry := building.to_local(record.main_entrance)
			if absf((entry - center).dot(x.normalized())) > 0.002 or not record.entrance_outward.is_equal_approx(building.global_basis * normal):
				printerr("Drawn door misaligned with registered entrance ", building.name)
				_errors += 1
		elif a and b:
			_sealed[building.name] = _sealed.get(building.name, 0) + 1
			return  # wholly sealed party wall
		if a or b:
			printerr("Covered ", label, "/adjacent wall in ", building.name, " at ", building.to_global(center))
			_conflicts["Adjacent masonry"] = _conflicts.get("Adjacent masonry", 0) + 1
			covered = true
	for block in blocks:
		if not bounds.intersects(block.bounds) or not _covered(center, x, y, step, block, label):
			continue
		var key := "%s/%s" % [label, block.name]
		if _conflicts.get(key, 0) < 5:
			printerr("Covered ", key, " in ", building.get_path(), " at ", building.to_global(center))
		_conflicts[key] = _conflicts.get(key, 0) + 1
		covered = true
	if covered:
		_obscured[[building, label, t]] = true


func _covered(center: Vector3, x: Vector3, y: Vector3, step: Vector3, part: Part, label: StringName) -> bool:
	# Rays start 0.5 mm beyond the front pane, not the recess. Probe its
	# centre and margins; the arched upper pane has two open corners.
	for u: float in [-0.45, -0.22, 0.0, 0.22, 0.45]:
		for v: float in [-0.45, -0.25, 0.0, 0.25, 0.45]:
			if label == &"ArchedFanlights" and Vector2(u * 2.0, v + 0.5).length_squared() > 0.9:
				continue
			var start := center + x * u + y * v
			if part.blocks(start, start + step):
				return true
	return false


# EastNorth is hand-authored; its actual gable is not in the generated
# building registry. Probe from street level and from above the sloping roof.
func _east_north(wing: Node3D) -> void:
	var east := current_scene.get_node_or_null("Streets/MainStreetBlock/Buildings/EastNorth")
	if not east or not wing:
		printerr("Missing Main Street joined lot")
		_errors += 1
		return
	var triangles := PackedVector3Array()
	for part: MeshInstance3D in east.find_children("*", "MeshInstance3D", true, false):
		triangles.append_array(part.global_transform * part.mesh.get_faces())
	var wall := TriangleMesh.new()
	if not wall.create_from_faces(triangles):
		printerr("Missing EastNorth masonry")
		_errors += 1
		return
	var viewpoints := [Vector3(9.25, 2.15, -26.85), Vector3(10.8, 10.6, -20.5)]
	var count := 0
	var hits := 0
	var child := wing.get_node("WindowsGlass") as MultiMeshInstance3D
	var mm := child.multimesh
	for i in mm.instance_count:
		var t: Transform3D = child.transform * mm.get_instance_transform(i)
		var pose := wing.global_transform * t
		if pose.basis.z.normalized().dot(Vector3.LEFT) < 0.99:
			continue
		count += 1
		var blocked := false
		for u in range(-4, 5):
			for v in range(-4, 5):
				var at := pose * Vector3(u * 0.115, v * 0.115, 0.5)
				for eye: Vector3 in viewpoints:
					if not wall.intersect_segment(eye, at).is_empty():
						hits += 1
						blocked = true
		if blocked:
			_obscured[[wing, &"WindowsGlass", t]] = true
	if hits > 0:
		printerr("MainStreetNorthWing panes obscured by EastNorth masonry")
	if count != 3:
		_errors += 1
	print("MAIN STREET RETURN: ", count, " west windows; ", hits, "/", count * 162, " obstructed sightlines")
