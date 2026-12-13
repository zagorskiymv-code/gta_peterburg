extends RefCounted

## Hand-shaped ring profiles in metres. The two silhouette rails are sampled
## independently: a vertical section at the flank becomes oblique at the throat.
## This gives a continuous skin from poll to dock, including a real wither.
const Sections = preload("res://scripts/world/section_mesh.gd")


static func body() -> ArrayMesh:
	# Dorsal Z, Y; ventral Z, Y; half breadth. The seat and collar sit on
	# their original tangencies; the hollow behind each shoulder is deliberate.
	return _loft([
		[-1.056, 1.981, -1.061, 1.967, 0.007],
		[-0.993, 2.045, -1.054, 1.831, 0.105],
		[-0.913, 2.055, -1.007, 1.731, 0.132],
		[-0.814, 2.015, -0.938, 1.648, 0.144],
		[-0.715, 1.942, -0.908, 1.537, 0.167],
		[-0.610, 1.851, -0.932, 1.415, 0.193],
		[-0.520, 1.785, -0.931, 1.290, 0.222],
		[-0.439, 1.744, -0.876, 1.166, 0.262],
		[-0.371, 1.713, -0.762, 1.063, 0.287],
		[-0.291, 1.669, -0.614, 1.005, 0.303],
		[-0.212, 1.635, -0.437, 0.963, 0.315],
		[-0.125, 1.614, -0.269, 0.928, 0.333],
		[0.019, 1.601, -0.080, 0.907, 0.344],
		[0.160, 1.609, 0.119, 0.919, 0.335],
		[0.288, 1.633, 0.291, 0.961, 0.296],
		[0.408, 1.660, 0.409, 1.017, 0.293],
		[0.532, 1.678, 0.518, 1.045, 0.329],
		[0.652, 1.685, 0.652, 1.033, 0.352],
		[0.768, 1.669, 0.772, 1.042, 0.344],
		[0.859, 1.629, 0.871, 1.091, 0.301],
		[0.931, 1.568, 0.950, 1.177, 0.240],
		[0.986, 1.510, 1.001, 1.279, 0.157],
		[1.022, 1.454, 1.032, 1.355, 0.083],
		[1.037, 1.404, 1.037, 1.400, 0.002]
	], 20)


static func head() -> ArrayMesh:
	# The lips, nasal bridge, angular cheek and poll all share one contour.
	# UV chart runs from the end of the muzzle to the roots of the ears.
	return _loft([
		[-0.502, -0.355, -0.502, -0.359, 0.002],
		[-0.507, -0.320, -0.486, -0.396, 0.065],
		[-0.491, -0.284, -0.447, -0.414, 0.100],
		[-0.464, -0.250, -0.395, -0.414, 0.115],
		[-0.431, -0.213, -0.335, -0.390, 0.119],
		[-0.397, -0.159, -0.288, -0.354, 0.106],
		[-0.362, -0.098, -0.236, -0.319, 0.100],
		[-0.328, -0.041, -0.181, -0.297, 0.112],
		[-0.292, 0.016, -0.120, -0.279, 0.129],
		[-0.252, 0.062, -0.062, -0.251, 0.149],
		[-0.204, 0.093, -0.015, -0.212, 0.150],
		[-0.147, 0.113, 0.022, -0.174, 0.136],
		[-0.076, 0.107, 0.062, -0.111, 0.117],
		[-0.016, 0.079, 0.074, -0.051, 0.085],
		[0.050, 0.018, 0.053, 0.009, 0.004]
	], 20, 0.0, 0.0, true)


static func _loft(rows: Array, sides: int, side := 0.0, drop := 0.0, seal_front := false) -> ArrayMesh:
	# Build the wrap twice for the UV discontinuity, but calculate both
	# normals with the same neighbours. No dependence on SurfaceTool reindexing.
	var vertices := PackedVector3Array()
	var uv := PackedVector2Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	var stride := sides + 1
	for j in rows.size():
		var row: Array = rows[j]
		for i in stride:
			var angle := TAU * float(i % sides) / sides
			var t := 0.5 + 0.5 * sin(angle)
			var y := lerpf(row[3], row[1], t)
			var z := lerpf(row[2], row[0], t)
			var x: float = row[4] * cos(angle)
			# Curl the pad over the barrel. At the top of each limb, bury
			# the muscle attachment inside the chest or pelvis instead of
			# ending in a conical point on the outside of the coat.
			y -= drop * cos(angle) * cos(angle)
			if side != 0.0:
				x -= side * 0.055 * (1.0 - smoothstep(-0.16, 0.27, z))
			uv.append(Vector2(float(i) / sides, float(j) / (rows.size() - 1)))
			vertices.append(Vector3(x, y, z))
	for j in rows.size():
		var start := j * stride
		for i in stride:
			var a := start + i
			var next := start + (i + 1) % sides
			var prev := start + (i + sides - 1) % sides
			var before := a - stride if j > 0 else a
			var after := a + stride if j < rows.size() - 1 else a
			var around := vertices[next] - vertices[prev]
			var along := vertices[after] - vertices[before]
			var normal := around.cross(along).normalized()
			if side != 0.0:
				# Feather the upper outside into the normal of the ribcage.
				var point := vertices[a]
				var fade := smoothstep(0.0, 0.071, point.x * side) * (1.0 - smoothstep(0.045, 0.35, point.z))
				var trunk := Vector3(side, point.y * 1.8, point.z * 1.9).normalized()
				normal = normal.lerp(trunk, fade * 0.86).normalized()
			normals.append(normal)
			if i < sides and j < rows.size() - 1:
				indices.append_array([a, a + stride, a + 1, a + 1, a + stride, a + stride + 1])
	# The end of the muzzle is visible head-on. Close its last 4 mm
	# instead of leaving a bright pinhole in the middle of the lip.
	if seal_front:
		for i in range(1, sides - 1):
			indices.append_array([0, i, i + 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_INDEX] = indices
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uv
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return result


static func _rings(profile: Array[Vector4], sides: int, side := 0.0, drop := 0.0) -> ArrayMesh:
	var rows: Array = []
	for r in profile:
		rows.append([r.x, r.y + r.w, r.x, r.y - r.w, r.z])
	return _loft(rows, sides, side, drop)


static func leg(fore: bool, side: float) -> ArrayMesh:
	# Local Z points down. The forearm bends back under the chest, whereas
	# the stifle points forwards and the tarsus has a projecting rear point.
	var thigh: Array[Vector4]
	if fore:
		thigh = [
			Vector4(-0.278, 0.014, 0.003, 0.004), Vector4(-0.182, 0.022, 0.084, 0.152),
			Vector4(-0.051, -0.011, 0.113, 0.196), Vector4(0.058, -0.011, 0.121, 0.199),
			Vector4(0.180, 0.029, 0.106, 0.160), Vector4(0.284, 0.073, 0.089, 0.133),
			Vector4(0.359, 0.069, 0.079, 0.100), Vector4(0.485, 0.018, 0.057, 0.064),
			Vector4(0.586, 0.006, 0.046, 0.052), Vector4(0.657, -0.003, 0.058, 0.063),
			Vector4(0.709, -0.002, 0.051, 0.055)]
	else:
		thigh = [
			Vector4(-0.311, 0.051, 0.003, 0.004), Vector4(-0.202, 0.065, 0.099, 0.149),
			Vector4(-0.071, 0.061, 0.135, 0.215), Vector4(0.075, 0.032, 0.154, 0.244),
			Vector4(0.205, -0.012, 0.146, 0.222), Vector4(0.304, -0.075, 0.128, 0.176),
			Vector4(0.387, -0.054, 0.097, 0.134), Vector4(0.506, 0.002, 0.073, 0.093),
			Vector4(0.593, 0.039, 0.059, 0.082), Vector4(0.655, 0.044, 0.064, 0.092),
			Vector4(0.722, 0.014, 0.052, 0.065)]
	thigh.append_array([
		Vector4(0.801, 0.006, 0.041, 0.050), Vector4(0.947, 0.004, 0.034, 0.045),
		Vector4(1.073, 0.004, 0.035, 0.043), Vector4(1.125, 0.011, 0.046, 0.054),
		Vector4(1.155, 0.012, 0.053, 0.065), Vector4(1.189, 0.007, 0.050, 0.053),
		Vector4(1.232, 0.000, 0.038, 0.042), Vector4(1.280, -0.001, 0.043, 0.045),
		Vector4(1.318, -0.002, 0.053, 0.053), Vector4(1.341, -0.008, 0.038, 0.037)])
	return _rings(thigh, 10, side)


static func hoof() -> ArrayMesh:
	# The two extremes of the bearing edge match the heel/toe rocker used by IK.
	return _rings([
		Vector4(-0.019, -0.003, 0.038, 0.042), Vector4(-0.004, -0.006, 0.054, 0.053),
		Vector4(0.009, -0.005, 0.056, 0.055), Vector4(0.070, -0.018, 0.065, 0.074),
		Vector4(0.087, -0.0195, 0.066, 0.0765),
		Vector4(0.080, -0.0195, 0.001, 0.001)], 12)


static func ear() -> ArrayMesh:
	return Sections.build([
		Vector4(-0.029, 0, 0.022, 0.020), Vector4(0.011, 0, 0.036, 0.032),
		Vector4(0.052, 0.015, 0.044, 0.028), Vector4(0.103, 0.023, 0.038, 0.023),
		Vector4(0.139, 0.029, 0.026, 0.016), Vector4(0.159, 0.037, 0.014, 0.008),
		Vector4(0.171, 0.041, 0.001, 0.001)], 8)


static func noseband() -> ArrayMesh:
	# Cut the strap on a bias following the bridge and the contact at the bit.
	return _loft([
		[-0.414, -0.194, -0.319, -0.373, 0.111],
		[-0.421, -0.188, -0.312, -0.379, 0.121],
		[-0.403, -0.160, -0.288, -0.360, 0.115],
		[-0.395, -0.161, -0.291, -0.353, 0.104]], 20)


static func backstrap() -> ArrayMesh:
	# A single curved girth in place of the flat crossbar and two posts.
	return Sections.build([
		Vector4(-0.288, 1.293, 0.324, 0.376), Vector4(-0.282, 1.293, 0.338, 0.389),
		Vector4(-0.173, 1.277, 0.351, 0.371), Vector4(-0.167, 1.277, 0.341, 0.352)], 24)


static func blanket() -> ArrayMesh:
	return _rings([
		Vector4(-0.278, 1.642, 0.267, 0.004), Vector4(-0.255, 1.643, 0.293, 0.025),
		Vector4(-0.117, 1.616, 0.310, 0.027), Vector4(0.074, 1.607, 0.309, 0.028),
		Vector4(0.248, 1.637, 0.303, 0.023), Vector4(0.269, 1.631, 0.271, 0.004)], 20, 0.0, 0.191)


static func saddle() -> ArrayMesh:
	return _rings([
		Vector4(-0.224, 1.670, 0.010, 0.003), Vector4(-0.193, 1.675, 0.141, 0.069),
		Vector4(-0.143, 1.652, 0.187, 0.078), Vector4(-0.053, 1.659, 0.157, 0.049),
		Vector4(0.061, 1.649, 0.171, 0.052), Vector4(0.141, 1.665, 0.205, 0.068),
		Vector4(0.186, 1.688, 0.214, 0.082), Vector4(0.210, 1.689, 0.155, 0.054),
		Vector4(0.217, 1.673, 0.008, 0.002)], 16, 0.0, 0.056)
