extends SceneTree
## Verify one-for-one transforms, shared mesh and material, and the project's
## existing distance tier at every rebuilt gateway, without comparing screenshots.
const WINDOW = preload("res://scenes/world/props/facade_window.tscn")
const Gates = preload("res://scripts/world/petersburg_courtyards.gd")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/world_scene"))
	await scene_changed
	var chunks = current_scene.get_node("CityRenderChunks")
	var template := WINDOW.instantiate()
	var real_renderer := DisplayServer.get_name() != "headless"
	var total := 0
	var batches := 0
	var gates := 0
	var failures := 0
	for plot in get_nodes_in_group(&"perimeter_courtyards"):
		var gate := plot.get_node_or_null("StreetArch") as Node3D
		if gate == null:
			continue
		gates += 1
		var detail := gate.get_node("CourtWindowDetails")
		var original := {}
		var height: float = plot.get_node("Range%d/PolygonMasonry" % (1 if plot.has_node("Range1") else 2)).get_aabb().size.y
		for face: float in [-1, 1]:
			for tier in (2 if height > 10 else 1):
				for x: float in [-1.1, 1.1]:
					var at := Transform3D(Basis(Vector3.UP, PI if face < 0 else 0.0), Vector3(x,5.25+tier*2.65,face*Gates.FRONT))
					for part: MeshInstance3D in template.get_children():
						var key := [part.mesh, part.material_override]
						if not original.has(key): original[key] = []
						original[key].append(at * part.transform)
		for mm: MultiMeshInstance3D in detail.get_children():
			var key := [mm.multimesh.mesh, mm.material_override]
			batches += 1
			if not chunks._street_details.has(mm) or mm.visibility_range_end <= 0 or not original.has(key):
				failures += 1
				continue
			var remaining: Array = original[key]
			for i in mm.multimesh.instance_count:
				var actual := mm.transform * mm.multimesh.get_instance_transform(i)
				# Godot's dummy headless display returns identity for every
				# get_instance_transform(). Compare real transforms under OpenGL;
				# on dummy verify material keys/instance counts without pretending.
				if not real_renderer:
					if remaining.is_empty(): failures += 1
					else: remaining.pop_back()
					total += 1
					continue
				var found := false
				for j in remaining.size():
					if (remaining[j] as Transform3D).is_equal_approx(actual):
						remaining.remove_at(j); found = true; break
				if not found: failures += 1
				total += 1
		for rem: Array in original.values(): failures += rem.size()
	template.free()
	if gates < 5 or batches > 4 * gates or total < batches * 4: failures += 1
	print("COURTYARD GATE BATCHES: %d vaulted gates, %d original casement pieces in %d material groups, real_transform_check=%s, %d failures" % [gates,total,batches,real_renderer,failures])
	quit(int(failures > 0))
