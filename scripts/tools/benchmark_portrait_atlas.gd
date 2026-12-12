extends SceneTree
## Isolated, non-rendering atlas benchmark. Run in a fresh process. Rebuild
## every mesh, compare in a stable order, and keep readback out of the timer.
const Head = preload("res://scripts/player/character_head.gd")
const RUNS := 6


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var output := "user://portrait-atlas.json"
	var expected := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			output = arg.trim_prefix("--output=")
		if arg.begins_with("--expect="):
			expected = arg.trim_prefix("--expect=")
	var samples: Array[int] = []
	var bytes: Array[int] = []
	var signature: Dictionary = {}
	for trial in RUNS:
		Head._library.clear()
		var before := OS.get_static_memory_usage()
		var start := Time.get_ticks_usec()
		for id in Head.PLANES.size():
			Head.portrait(id if trial % 2 == 0 else Head.PLANES.size() - 1 - id)
		samples.append(Time.get_ticks_usec() - start)
		bytes.append(OS.get_static_memory_usage() - before)
		var measured := _signature()
		if measured.is_empty() or (trial != 0 and measured != signature):
			push_error("Unstable or empty atlas")
			quit(1)
			return
		signature = measured
	signature.merge({"engine": Engine.get_version_info().string, "assembly_us": samples,
			"memory_delta_bytes": bytes, "order": "alternating ascending / descending"})
	var file := FileAccess.open(output, FileAccess.WRITE)
	if not file:
		push_error("Cannot open output")
		quit(2)
		return
	file.store_string(JSON.stringify(signature, "\t") + "\n")
	file.close()
	print("PORTRAIT ATLAS: ", signature)
	quit(int(not expected.is_empty() and expected != signature.sha256))


func _signature() -> Dictionary:
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	var vertices := 0
	var surfaces := 0
	var lods := 0
	for id in Head.PLANES.size():
		var parts := Head.portrait(id)
		for label in parts:
			var mesh := parts[label] as ArrayMesh
			if not mesh or mesh.get_surface_count() != 1 or mesh != Head.portrait(id)[label]:
				return {}
			var data: Array = mesh.get("_surfaces")
			if data.size() != 1 or data[0].get("vertex_data", PackedByteArray()).is_empty():
				return {}
			vertices += mesh.surface_get_array_len(0)
			surfaces += 1
			lods += int(data[0].has("lods"))
			digest.update(var_to_bytes([id, label, data, mesh.blend_shape_mode]))
			for i in mesh.get_blend_shape_count():
				digest.update(var_to_bytes(mesh.get_blend_shape_name(i)))
	return {"sha256": digest.finish().hex_encode(), "surfaces": surfaces, "vertices": vertices,
			"surfaces_with_lods": lods, "ids": Head.PLANES.size()}
