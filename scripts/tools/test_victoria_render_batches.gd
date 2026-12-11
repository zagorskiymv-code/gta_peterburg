extends SceneTree

## godot --headless --path . --script res://scripts/tools/test_victoria_render_batches.gd
const Model = preload("res://scripts/vehicles/victoria_model.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var a := Model.new()
	var b := Model.new()
	root.add_child(a)
	root.add_child(b)
	var batches := a.find_children("RigidDetails*", "MultiMeshInstance3D", true, false)
	var others := b.find_children("RigidDetails*", "MultiMeshInstance3D", true, false)
	_expect(batches.size() > 0 and batches.size() == others.size(), "Matching Victoria layouts")
	for node: MultiMeshInstance3D in batches:
		var twin := b.get_node(a.get_path_to(node)) as MultiMeshInstance3D
		_expect(twin != null and twin.multimesh == node.multimesh, "Fixed layout reused")
		_expect(node.multimesh.instance_count >= 2, "No singleton batches")
	var wheel := a.get_node("SteeringPivot/WheelSpin/SolidRubberTyre") as MeshInstance3D
	var other_wheel := b.get_node("SteeringPivot/WheelSpin/SolidRubberTyre") as MeshInstance3D
	_expect(wheel.mesh == other_wheel.mesh and wheel.material_override == other_wheel.material_override,
			"Immutable tyre and finish reused")
	a.set_paint(Model.Paint.CREAM)
	b.set_paint(Model.Paint.BLUE)
	var pa := a.get_node("PaintedBodyTub").material_override as StandardMaterial3D
	var pb := b.get_node("PaintedBodyTub").material_override as StandardMaterial3D
	_expect(pa != pb and pa.albedo_color == Model.COLORS[Model.Paint.CREAM]
			and pb.albedo_color == Model.COLORS[Model.Paint.BLUE], "Paint stays local to car")
	a.set_brake_lights(true)
	var la := a.find_child("RedLens", true, false) as MeshInstance3D
	var lb := b.find_child("RedLens", true, false) as MeshInstance3D
	_expect(la.material_override != lb.material_override and la.material_override.emission_energy_multiplier > 0.0
			and is_zero_approx(lb.material_override.emission_energy_multiplier), "Brake lights remain independent")
	a.free()
	b.free()
	print("VICTORIA RENDER BATCHES: %d failures" % failures)
	quit(int(failures != 0))


func _expect(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		printerr(label)
