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

func _faces(lamp: Node3D, cast: int) -> PackedVector3Array:
	var result := PackedVector3Array()
	for child in lamp.get_children():
		var part := child as MeshInstance3D
		if part == null or part.mesh == null or part.is_in_group(&"district_lamp") 				or int(part.cast_shadow) != cast:
			continue
		var arrays := part.mesh.surface_get_arrays(0)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for index in indices:
			result.append(part.transform * points[index])
	return result

func _run() -> void:
	var authored := Original.instantiate() as Node3D
	var assembled := Fixture.instantiate()
	var other := Fixture.instantiate()
	var total := 0
	for cast in [0, 1]:
		var expected := _faces(authored, cast)
		var rendered := _faces(assembled, cast)
		total += rendered.size()
		_expect(expected == rendered, "Ordered local shadow-class triangle stream changed")
		var name := "Ironwork" if cast else "IronworkDetails"
		var a := assembled.get_node(name) as MeshInstance3D
		var b := other.get_node(name) as MeshInstance3D
		var original_iron := authored.get_node("Post") as MeshInstance3D
		_expect(a.mesh == b.mesh and a.material_override == original_iron.material_override
				and int(a.cast_shadow) == cast and a.layers == original_iron.layers,
				"Assembly isn't shared or changes iron/shadow/layer state")
	var a := authored.get_node("Glazing") as MeshInstance3D
	var b := assembled.get_node("Glazing") as MeshInstance3D
	_expect(a.transform == b.transform and a.mesh == b.mesh and a.material_override == b.material_override
			and b.is_in_group(&"district_lamp"), "Glass or the indexed position changed")
	var source := authored.get_node("PostBody/CollisionShape3D") as CollisionShape3D
	var body := assembled.get_node("PostBody/CollisionShape3D") as CollisionShape3D
	_expect(source.shape == body.shape and source.transform == body.transform
			and source.get_parent().collision_layer == body.get_parent().collision_layer,
			"Post collider changed")
	_expect(total > 100, "Missing rendered iron geometry")
	for lamp in [authored, assembled, other]:
		lamp.free()
	print("GAS FIXTURE: ", total, " exact local corners; ", failed, " failures")
	quit(int(failed > 0))
