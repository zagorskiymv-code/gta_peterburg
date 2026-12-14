extends SceneTree
## godot --headless --script scripts/tools/bake_atlas_rig.gd
## Skin the original load-bearing pose. Both editions share the exact silhouette.

const SCULPT := preload("res://resources/architecture/atlas.res")

func _initialize() -> void:
	var arrays := SCULPT.surface_get_arrays(0)
	var indices := PackedInt32Array()
	var weights := PackedFloat32Array()
	for v: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
		var side := 3 if v.x < 0 else 10
		var x := absf(v.x)
		var pair := 0
		var blend := 0.0
		var parent := 0
		if v.y > 3.16 or (v.y > 2.28 and x > 0.26):
			# Split the deltoid across the chest and upper arm, leaving the
			# curls and the side of the face with the head.
			parent = 1
			pair = 17 if side == 3 else 18
			var d := x + 0.55 * (v.y - 2.52)
			blend = smoothstep(0.28, 0.46, d)
			if d > 0.46:
				parent = pair
				pair = side
				blend = smoothstep(0.46, 0.63, d)
			if v.y > 2.78:
				parent = side
				pair = side + 1
				blend = smoothstep(2.79, 2.98, v.y)
			if v.y > 3.1:
				parent = side + 1
				pair = side + 2
				blend = 1.0 - smoothstep(0.31, 0.45, x)
			if v.y > 3.15 and x < 0.28:
				parent = side + 2
				pair = side + 3
				blend = 1.0 - smoothstep(0.19, 0.28, x)
		elif v.y > 2.53:
			parent = 1
			pair = 2
			blend = smoothstep(2.56, 2.74, v.y + v.z * 0.22)
		elif v.y > 1.66:
			pair = 1
			blend = smoothstep(1.68, 2.16, v.y)
		elif v.y > 1.05:
			pair = side + 4
			blend = 1.0 - smoothstep(1.18, 1.57, v.y) * smoothstep(0.0, 0.15, x)
		elif v.y > 0.36:
			parent = side + 4
			pair = side + 5
			blend = 1.0 - smoothstep(0.7, 0.99, v.y)
		else:
			parent = side + 5
			pair = side + 6
			blend = 1.0 - smoothstep(0.12, 0.25, v.y)
		indices.append_array([parent, pair, 0, 0])
		weights.append_array([1.0 - blend, blend, 0.0, 0.0])
	arrays[Mesh.ARRAY_BONES] = indices
	arrays[Mesh.ARRAY_WEIGHTS] = weights
	var mesh := ImporterMesh.new()
	mesh.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.generate_lods(60, 25, [])
	var result := ResourceSaver.save(mesh.get_mesh(), "res://resources/architecture/atlas_rig.res", ResourceSaver.FLAG_COMPRESS)
	quit(result)
