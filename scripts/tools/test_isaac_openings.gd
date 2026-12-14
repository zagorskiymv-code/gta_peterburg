extends SceneTree
## Probe the visible opening, not just a facade's collision wall. The stone
## courses have no collision of their own. Run in the real district so we also
## exercise the entrance, return link, and the separate colonnade access.
var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr(message)


func _check_facade(cathedral: Node3D, index: int, parts: Array[Node]) -> void:
	var facade := cathedral.get_node("Facade%d" % index) as Node3D
	var inv := facade.global_transform.affine_inverse()
	var holes: Dictionary[String, AABB] = {}
	for side in 2:
		var leaf := facade.get_node("DoorLeaf%d" % side) as MeshInstance3D
		var window := facade.get_node("WindowRecess%d" % side) as MeshInstance3D
		var sill := facade.get_node("WindowSill%d" % side) as MeshInstance3D
		var face := leaf.transform * leaf.get_aabb()
		var pane := window.transform * window.get_aabb()
		# Leave the stile, sill, curved voussoirs and jambs out of the clear area.
		var inner_sill := (sill.transform * sill.get_aabb()).end.y
		holes[str(leaf.name)] = AABB(Vector3(face.position.x + 0.14, face.position.y + 0.05,
				face.end.z), Vector3(face.size.x - 0.28, face.size.y - 0.10, 1.7))
		holes[str(window.name)] = AABB(Vector3(pane.position.x + 0.26, inner_sill + 0.01,
				pane.end.z), Vector3(pane.size.x - 0.52, pane.get_center().y + 1.8 - inner_sill, 1.5))
	if index == 0:
		var service := facade.get_node("ServiceDoorLeaf") as MeshInstance3D
		var face := service.transform * service.get_aabb()
		holes["ServiceDoorLeaf"] = AABB(Vector3(face.position.x + 0.02, 0.32, face.end.z),
				Vector3(face.size.x - 0.04, face.end.y - 0.34, 1.4))

	var blocked := {}
	for part: MeshInstance3D in parts:
		if not part.is_visible_in_tree() or not part.mesh:
			continue
		var key := str(part.name)
		# The inset bronze panels, hardware and glazing bars are intentional.
		if part.get_parent() == facade and (key.begins_with("DoorPanel") or key.begins_with("DoorHinge") \
				or key.begins_with("DoorPull") or key.begins_with("WindowMullion") or key == "ServiceDoorHandle"):
			continue
		var bounds := (inv * part.global_transform) * part.get_aabb()
		for label in holes:
			if key != label and bounds.intersects(holes[label]):
				blocked.get_or_add(label, []).append(key)
	for label in holes:
		_check(not blocked.has(label), "%s/%s crossed by %s" % [facade.name, label, blocked.get(label, [])])

	# Keep both courses at the original projection either side of each portal.
	var depth := 24.68 if index % 2 == 0 else 21.63
	for side in [-1, 1]:
		for band in [Vector2(3.18, depth), Vector2(1.25, depth + 0.13)]:
			var edge := Vector3(side * 3.35, band.x, band.y - 0.01)
			var kept := false
			for part in cathedral.get_children():
				if part is MeshInstance3D and part.visible and (str(part.name).begins_with("BaseMoulding") \
						or str(part.name).begins_with("LowerStringcourse")):
					if ((inv * part.global_transform) * part.get_aabb()).has_point(edge):
						kept = true
			_check(kept, "%s: original stonework missing at %s" % [facade.name, edge])


func _check_inside(room: Node3D) -> void:
	var portal := room.get_node("SouthBronzePortal") as Node3D
	var frame := portal.get_node("PortalArchitrave") as MeshInstance3D
	var back := frame.transform * frame.get_aabb()
	var aperture := AABB(Vector3(back.position.x + 0.01, 0.05, 0.24),
			Vector3(back.size.x - 0.02, back.size.y - 0.06, 0.86))
	var blocked: Array[String] = []
	for part: MeshInstance3D in room.find_children("*", "MeshInstance3D", true, false):
		if not part.is_visible_in_tree() or not part.mesh or portal.is_ancestor_of(part):
			continue
		var bounds := (portal.global_transform.affine_inverse() * part.global_transform) * part.get_aabb()
		if bounds.intersects(aperture):
			blocked.append(str(part.name))
	_check(blocked.is_empty(), "Bronze exit crossed by %s" % [blocked])
	_check(portal.find_children("BronzeLeaf*", "MeshInstance3D", true, false).size() == 2,
			"Missing bronze exit leaves")
	_check(room.find_children("MarblePilaster*", "MeshInstance3D", true, false).size() == 28,
			"Lost an aisle or nave pilaster")


func _check_end_windows(room: Node3D) -> void:
	var courses := room.find_children("AisleSpringCourse*", "MeshInstance3D", true, false)
	_check(courses.size() == 4, "Missing side aisle spring course")
	for name in ["EndWall", "EndWall2"]:
		var panes := room.get_node(name).find_children("LuminousGlazing*", "MeshInstance3D", false, false)
		_check(panes.size() == 6, "Missing end wall glazing at %s" % name)
		for pane: MeshInstance3D in panes:
			var inv := pane.global_transform.affine_inverse()
			var face := pane.get_aabb()
			var clear := AABB(Vector3(face.position.x, face.position.y, face.end.z),
					Vector3(face.size.x, face.size.y, 0.6))
			for course: MeshInstance3D in courses:
				var box := (inv * course.global_transform) * course.get_aabb()
				_check(not box.intersects(clear), "%s crosses %s" % [course.name, pane.get_path()])


func _press(key: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = key
		event.keycode = key
		event.pressed = down
		root.push_input(event, true)
	for i in 8:
		await physics_frame


func _run() -> void:
	seed(1899)
	change_scene_to_file(ProjectSettings.get_setting("application/run/world_scene"))
	await scene_changed
	var cathedral := current_scene.get_node("Landmarks/SaintIsaacsCathedral") as Node3D
	var room := current_scene.get_node("DistrictInteriors/SaintIsaacsInterior") as Node3D
	var player := current_scene.get_node("PlayerSpawn/Player") as CharacterBody3D
	var entry := cathedral.get_node("InteriorDoor") as Node3D
	var parts := cathedral.find_children("*", "MeshInstance3D", true, false)
	for i in 4:
		_check_facade(cathedral, i, parts)
	player.global_position = entry.global_position
	player.velocity = Vector3.ZERO
	player.reset_physics_interpolation()
	for i in 8:
		await physics_frame
	await _press(KEY_F)
	_check(room.is_visible_in_tree() and player.global_position.distance_to(
			room.get_node("InteriorDoor").global_position) < 1.0, "F did not enter the cathedral")
	_check_inside(room)
	_check_end_windows(room)
	await _press(KEY_F)
	_check(not room.visible and player.global_position.distance_to(entry.global_position) < 1.0,
			"F did not return to the main entry")
	var access := cathedral.get_node("ColonnadeAccess")
	var lower := access.get_node("LowerDoor") as Node3D
	var upper := access.get_node("UpperDoor") as Node3D
	player.global_position = lower.global_position
	player.velocity = Vector3.ZERO
	player.reset_physics_interpolation()
	for i in 8:
		await physics_frame
	await _press(KEY_E)
	_check(player.global_position.distance_to(upper.global_position) < 1.0, "Colonnade ascent failed")
	await _press(KEY_E)
	_check(player.global_position.distance_to(lower.global_position) < 1.0, "Colonnade descent failed")
	print("ISAAC OPENINGS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
