extends SceneTree

## Compare the renderer's original local triangle stream per shadow class.
## The real glass/marker and post collider remain independent of batching.
const Fixture := preload("res://scripts/world/gas_fixture_render.gd")
const Original := preload("res://scenes/world/props/gas_lamp.tscn")
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _expect(condition: bool, label: String) -> void:
	if not condition:
		failed += 1
		printerr(label)


func _corners(lamp: Node3D, cast: int, depth := false) -> Dictionary:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var uv := PackedVector2Array()
	for child in lamp.get_children():
		var part := child as MeshInstance3D
		if part == null or part.mesh == null or part.is_in_group(&"district_lamp") \
				or int(part.cast_shadow) != cast:
			continue
		var geometry := part.mesh
		if depth and geometry is ArrayMesh:
			geometry = geometry.shadow_mesh
			if not geometry:
				continue
		var arrays := geometry.surface_get_arrays(0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var to_normal := part.basis.inverse().transposed()
		for index in indices:
			points.append(part.transform * vertices[index])
			if not depth:
				normals.append((to_normal * arrays[Mesh.ARRAY_NORMAL][index]).normalized())
				uv.append(arrays[Mesh.ARRAY_TEX_UV][index])
	return {"points":points,"normals":normals,"uv":uv}


func _run() -> void:
	var authored := Original.instantiate() as Node3D
	var assembled := Fixture.instantiate()
	var other := Fixture.instantiate()
	var original_iron := authored.get_node("Post") as MeshInstance3D
	var total := 0
	var max_normal_error := 0.0
	for cast in [0, 1]:
		var expected := _corners(authored, cast)
		var rendered := _corners(assembled, cast)
		total += rendered.points.size()
		_expect(expected.points == rendered.points, "Ordered local shadow-class triangle stream changed")
		_expect(expected.uv == rendered.uv, "Ordered UV stream changed")
		if expected.normals.size() == rendered.normals.size():
			for i in expected.normals.size():
				max_normal_error = maxf(max_normal_error, expected.normals[i].distance_to(rendered.normals[i]))
		else:
			_expect(false, "Missing vertex normals")
		var name := "Ironwork" if cast else "IronworkDetails"
		var a := assembled.get_node_or_null(name) as MeshInstance3D
		var b := other.get_node_or_null(name) as MeshInstance3D
		_expect(a != null and b != null and a.mesh == b.mesh and a.material_override == original_iron.material_override
				and int(a.cast_shadow) == cast and a.layers == original_iron.layers and a.gi_mode == original_iron.gi_mode
				and a.visibility_range_begin == 0.0 and a.visibility_range_end == 0.0 and a.visibility_parent.is_empty(),
				"Assembly isn't shared or changes iron/shadow/layer/visibility state")
	_expect(max_normal_error <= .00015, "Vertex normals differ beyond the 16-bit encoding round-trip")
	_expect(_corners(authored, 1, true).points == _corners(assembled, 1, true).points,
			"Welded shadow/depth positions or indices changed")
	var glass_a := authored.get_node("Glazing") as MeshInstance3D
	var glass_b := assembled.get_node("Glazing") as MeshInstance3D
	_expect(glass_a.transform == glass_b.transform and glass_a.mesh == glass_b.mesh
			and glass_a.material_override == glass_b.material_override and glass_b.is_in_group(&"district_lamp")
			and glass_a.cast_shadow == glass_b.cast_shadow, "Glass or the indexed position changed")
	var source := authored.get_node("PostBody/CollisionShape3D") as CollisionShape3D
	var body := assembled.get_node("PostBody/CollisionShape3D") as CollisionShape3D
	_expect(source.shape == body.shape and source.transform == body.transform
			and source.get_parent().collision_layer == body.get_parent().collision_layer
			and source.get_parent().collision_mask == body.get_parent().collision_mask, "Post collider changed")
	_expect(total > 100, "Missing rendered iron geometry")
	original_iron.visibility_range_end = 72.0
	_expect(Fixture._bake(authored).is_empty(), "A future authored LOD was silently erased")
	original_iron.visibility_range_end = 0.0
	original_iron.material_override = original_iron.material_override.duplicate()
	original_iron.material_override.normal_enabled = true
	_expect(Fixture._bake(authored).is_empty(), "A future tangent-space material was silently baked")
	for lamp in [authored, assembled, other]:
		lamp.free()
	print("GAS FIXTURE: ", total, " exact local corners and UVs, max normal error=", max_normal_error, "; ", failed, " failures")
	quit(int(failed > 0))
