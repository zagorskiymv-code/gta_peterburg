extends SceneTree
## Use generated triangles: the cornice and gate relief are not physics bodies.
var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, reason: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures <= 6:
			printerr(reason)

func _triangles(part: MeshInstance3D) -> TriangleMesh:
	var tri := TriangleMesh.new()
	tri.create_from_faces(part.transform * part.mesh.get_faces())
	return tri

func _winter_palace(palace: Node3D) -> void:
	var cornice := palace.get_node_or_null("ContinuousCornice") as MeshInstance3D
	var arches := palace.find_children("GateArch*", "MeshInstance3D", false, false)
	_check(cornice != null and arches.size() == 3, "Lost cornice or one of the three gate arches")
	if not cornice:
		return
	var stone := _triangles(cornice)
	for arch: MeshInstance3D in arches:
		var gate := _triangles(arch)
		for offset: float in [-0.24, -0.12, 0.0, 0.12, 0.24]:
			for y: float in [3.83, 3.89, 3.95]:
				var at := Vector3(arch.position.x + offset, y, 14.0)
				var panel := gate.intersect_ray(at, Vector3.FORWARD)
				var band := stone.intersect_ray(at, Vector3.FORWARD)
				_check(not panel.is_empty() and (band.is_empty() or band.position.z < panel.position.z - 0.01),
						"Winter Palace cornice cuts the gate crown at %s" % at)
	# The courses beside the gate and on the river front must retain their projection.
	for x: float in [-51.0, -4.3, 4.3, 51.0, 0.0]:
		for side: float in [-1.0, 1.0]:
			if x == 0.0 and side > 0:
				continue
			var hit := stone.intersect_ray(Vector3(x, 3.95, side * 14.0), side * Vector3.FORWARD)
			_check(not hit.is_empty() and absf(hit.position.z - side * 12.85) < 0.001,
					"Lost original cornice at x=%s side=%s" % [x, side])

func _staff(staff: Node3D) -> void:
	# Fixed extents of the existing geometry, including the rotation of each
	# bay: voussoirs end at 4.559; the nearest hood starts at 5.634, the jamb
	# at 5.804 and the glass at 5.943. Check the entire trim, not one ray in
	# the centre of each window. Dummy rendering has no MultiMesh readback.
	var arch := staff.get_node("TriumphalArch") as Node3D
	var glass := staff.get_node("RecessedGlass") as MultiMeshInstance3D
	_check(glass.multimesh.instance_count == 84, "Lost General Staff glazing")
	for kind: String in ["TriumphalColumn", "ColumnPlinth", "ColumnCapital"]:
		var parts := arch.find_children(kind + "*", "MeshInstance3D", false, false)
		_check(parts.size() == 4, "Lost paired trim: " + kind)
		var left := 0
		for part: MeshInstance3D in parts:
			var box := part.transform * part.mesh.get_aabb()
			var edge := absf(box.get_center().x)
			var half := box.size.x * 0.5
			_check(edge - half > 4.56 and edge + half < 5.63,
					"Arch trim outside the clear pier: " + str(part.name))
			# Wing courses at y=3.63 and 7.27 reach z=-0.577 across
			# the outer shafts. Their visible half must remain in front.
			if kind == "TriumphalColumn" and edge > 5.2:
				_check(box.get_center().z < -0.577, "Stringcourse cuts the outer column")
			if box.get_center().x < 0:
				left += 1
		_check(left == 2, "Not a pair on either side of arch: " + kind)
	var beam := arch.get_node("TriumphalEntablature") as MeshInstance3D
	var band := beam.transform * beam.mesh.get_aabb()
	_check(band.position.x > -5.63 and band.position.x <= -5.60 and band.end.x >= 5.60 and band.end.x < 5.63,
			"Entablature must span both pairs but stop before the first windows")

func _run() -> void:
	seed(1899)
	change_scene_to_file(ProjectSettings.get_setting("application/run/world_scene"))
	await scene_changed
	await physics_frame
	_winter_palace(current_scene.get_node("Landmarks/WinterPalace"))
	_staff(current_scene.get_node("Landmarks/GeneralStaff"))
	print("LANDMARK OPENINGS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
