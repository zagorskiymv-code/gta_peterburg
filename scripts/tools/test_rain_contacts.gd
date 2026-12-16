extends SceneTree
## godot --headless --path . --script res://scripts/tools/test_rain_contacts.gd
const Field = preload("res://scripts/world/rain_contact_field.gd")
const Water = preload("res://scripts/world/water_death_zone.gd")
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func expect(value: bool, what: String) -> void:
	if not value:
		failures += 1
		push_error(what)

func body(parent: Node3D, label: String, center: Vector3, size: Vector3, tilt: float = 0.0) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.name = label
	b.position = center
	b.rotation.z = tilt
	var c := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	c.shape = box
	b.add_child(c)
	parent.add_child(b)
	return b

func warm(field: Field, camera: Camera3D, n: int = 150) -> void:
	field.update_field(camera, 1.0, 0.01)
	field.set_physics_process(false)
	for i in n:
		field._physics_process(1.0 / 60.0)
		expect(field.stats().last_probes <= field.stats().probe_limit, "Unbounded physics queries")
		if field.stats().pending_tiles == 0:
			break

func _run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var floor_body := body(world, "SlopingStone", Vector3(-5, -0.5, 0), Vector3(8, 1, 25), deg_to_rad(13.0))
	var roof_body := body(world, "MasonryCollision", Vector3(5.5, 2, 0), Vector3(6, 4, 8))
	var roof := MeshInstance3D.new()
	roof.name = "PitchedRoof"
	var prism := PrismMesh.new()
	prism.size = Vector3(6, 2, 8)
	roof.mesh = prism
	roof.position = Vector3(5.5, 5, 0)
	world.add_child(roof)
	Water.add_at_surface(world, Vector3(3, -2.35, 0), Vector2(18, 25))
	body(world, "Bridge", Vector3(6, -0.1, 7), Vector3(7, 0.45, 3.5))
	var field := Field.new()
	world.add_child(field)
	var camera := Camera3D.new()
	world.add_child(camera)
	camera.position = Vector3(0, 1.5, 0)
	await physics_frame
	await physics_frame
	field.set_quality(0)
	warm(field, camera)
	expect(field.amount == 250 and field.stats().probe_limit == 4, "Low profile")
	var counts := {"slope": 0, "water": 0, "roof": 0, "bridge": 0}
	for entry in field.contact_snapshot():
		var pos: Vector3 = entry.position
		var n: Vector3 = entry.normal
		if pos.x > -8.0 and pos.x < -2.0 and absf(pos.z) < 10:
			var local: Vector3 = floor_body.to_local(pos)
			expect(absf(local.y - 0.5) < 0.006 and n.dot(floor_body.global_basis.y) > 0.998, "Sloped street impact sits on sloped plane")
			counts.slope += 1
		elif pos.x > 3 and pos.x < 8 and absf(pos.z) < 3.5:
			expect(pos.y >= roof_body.position.y + 2.0 and pos.y <= 6.01, "Roof taken ahead of underlying water")
			expect(absf(n.y) < 0.99 or pos.y > 5.99, "Rain hit pitched mesh rather than flat masonry eaves")
			counts.roof += 1
		elif pos.x > 3.5 and pos.x < 8.5 and absf(pos.z - 7) < 1:
			expect(entry.kind == Field.SOLID and absf(pos.y - 0.125) < 0.004, "Higher real bridge wins over water")
			counts.bridge += 1
		elif entry.kind == Field.WATER:
			expect(absf(pos.y + 2.35) < 0.004, "Water ring at authored surface")
			counts.water += 1
	for key in counts:
		expect(counts[key] > 0, "Missing representative fixture: %s" % key)
	var initial: int = field.stats().total_probes
	for i in 120:
		field._physics_process(1.0 / 60.0)
	expect(field.stats().total_probes == initial, "Still camera should do zero repeat raycasts")
	camera.position.x += Field.TILE
	warm(field, camera)
	expect(field.stats().total_probes - initial == 50, "One tile shift should update one row, not full field")
	camera.add_to_group(&"interior_camera")
	field.update_field(camera, 1.0)
	expect(not field.visible and not field.is_physics_processing(), "Interior disables all impact work")
	camera.remove_from_group(&"interior_camera")
	field.update_field(camera, 0.0)
	expect(not field.visible, "Dry weather disables impact work")
	field.set_quality(3)
	warm(field, camera)
	expect(field.amount == 1550 and field.stats().probe_limit == 16 and field.stats().pending_tiles == 0, "High quality warms under bounded query count")
	print("RAIN CONTACT FIXTURE: ", counts, " high slots=", field.amount, " max queries=", field.stats().probe_limit)
	world.queue_free()
	await process_frame
	await process_frame
	await _indexed_surfaces()
	await _city()
	print("RAIN CONTACTS: ", failures, " failures")
	quit(int(failures > 0))

func _indexed_surfaces() -> void:
	var world := Node3D.new()
	root.add_child(world)
	Water.add_at_surface(world, Vector3(0, -2, 0), Vector2(640, 640))
	Water.add_at_surface(world, Vector3(-20, 1, -20), Vector2(40, 40))
	Water.add_at_surface(world, Vector3(20, 2, -20), Vector2(40, 40))
	Water.add_at_surface(world, Vector3(20, 100, -20), Vector2(40, 40))
	var field := Field.new()
	world.add_child(field)
	field._last_floor_band = 0
	field._index_surfaces()
	await physics_frame
	var space := world.get_world_3d().direct_space_state
	for row in [
		[Vector2(-320, -320), -2.0, Field.WATER],
		[Vector2(320, 320), -2.0, Field.WATER],
		[Vector2(-320.001, -320), -36.0, Field.NONE],
		[Vector2(-40, -40), 1.0, Field.WATER],
		[Vector2(-40.001, -40), -2.0, Field.WATER],
		[Vector2(-0.001, -20), 1.0, Field.WATER],
		[Vector2(0, -20), 2.0, Field.WATER],
		[Vector2(40, 0), 2.0, Field.WATER],
		[Vector2(40.001, 0), -2.0, Field.WATER],
	]:
		expect(field._sample(space, 0, row[0], 0.0), "No dynamic water-test colliders")
		expect(field._positions[0].y == row[1] and field._kinds[0] == row[2],
				"Rain water index: closed bounds, overlapping levels and ray ceiling at %s" % row[0])

	var roof := MeshInstance3D.new()
	roof.mesh = PrismMesh.new()
	world.add_child(roof)
	var roof_basis := Basis(Vector3(0.25, 1, 0.4).normalized(), 0.54).scaled(Vector3(-2.2, 1.4, 3.3))
	roof.transform = Transform3D(roof_basis, Vector3(20, 16, -24))
	for offset in [Vector3.ZERO, Vector3(-1.0, 3.0, 0.1)]:
		roof.position += offset
		field._query.from = roof.global_position + Vector3(0.1, 10.0, -0.07)
		field._query.to = field._query.from - Vector3.UP * 20.0
		var reference := roof.mesh.generate_triangle_mesh().intersect_segment(
				roof.to_local(field._query.from), roof.to_local(field._query.to))
		var actual := field._roof_contact(roof)
		expect(not reference.is_empty() and not actual.is_empty(), "Mirrored, tilted, scaled roof is hit")
		if not reference.is_empty() and not actual.is_empty():
			var n: Vector3 = (roof.global_basis.inverse().transposed() * reference.normal).normalized()
			expect(actual.position == roof.to_global(reference.position) and actual.normal == (n if n.y >= 0 else -n),
					"Roof hit uses exact current affine origin and inverse-transpose normal")
	world.queue_free()
	await process_frame
	await process_frame


func _city() -> void:
	change_scene_to_file("res://scenes/world/petersburg_district.tscn")
	await scene_changed
	await physics_frame
	await physics_frame
	var field := current_scene.get_node("Lighting/Rain") as Field
	var camera := Camera3D.new()
	current_scene.add_child(camera)
	camera.position = Vector3(26.5, 1.7, 93)
	field.set_quality(1)
	warm(field, camera)
	var water_hits := 0
	var bridge_hits := 0
	for entry in field.contact_snapshot():
		var p: Vector3 = entry.position
		if entry.kind == Field.WATER:
			water_hits += 1
			expect(absf(p.y + 2.35) < 0.006, "New Holland canal surface plane")
		if absf(p.x-26.5) < 1.7 and absf(p.z-93) < 2.4 and absf(p.y - 0.01) < 0.015 and entry.kind == Field.SOLID:
			bridge_hits += 1
	expect(bridge_hits > 0 and water_hits > 0, "Real bridge and adjacent canal must yield separate contact heights")
	print("LIVE RAIN NEW HOLLAND: ", bridge_hits, " bridge, ", water_hits, " water, ", field.stats())

	# These six production samples hit flat pier colliders 0.28–1.19 m below
	# the rendered arch roof. Also check the ceiling over its open passage.
	camera.position = Vector3(125, 3, 60)
	warm(field, camera)
	var roof := current_scene.get_node("ResidentialCourts/EastGardenStreetCourt/StreetArch/PitchedRoof") as MeshInstance3D
	var tris := roof.mesh.generate_triangle_mesh()
	var arch_hits := 0
	var space := camera.get_world_3d().direct_space_state
	for xz: Vector2 in [Vector2(127.4615, 59.50447), Vector2(123.1859, 58.71046),
			Vector2(122.2128, 58.80125), Vector2(126.8189, 60.2313), Vector2(128.0804, 60.33224),
			Vector2(122.306, 60.32427), Vector2(125.0, 59.50447)]:
		var top := Vector3(xz.x, 40, xz.y)
		var bottom := Vector3(xz.x, -4, xz.y)
		var surface := tris.intersect_segment(roof.to_local(top), roof.to_local(bottom))
		expect(not surface.is_empty(), "Regression sample must lie on the visible East Garden arch cover")
		if surface.is_empty():
			continue
		var expected := roof.to_global(surface.position)
		var hit := field._sample(space, 0, xz, 0.0)
		expect(hit and field._kinds[0] == Field.SOLID and field._positions[0].distance_to(expected) < 0.006,
				"East Garden arch: rain must stop on the visible roof at %s, expected %s, actual %s" % [xz, expected.y, field._positions[0].y])
		if hit and field._positions[0].distance_to(expected) < 0.006:
			arch_hits += 1
	print("LIVE RAIN EAST GARDEN ARCH: ", arch_hits, "/7 visible roof contacts")
