extends RefCounted

## The same UV topology and fitting coordinates drive face, ears, lids, neck,
## eyes, brows and hair. Geometric variation is independent of tint and outfit.
const BASE: ArrayMesh = preload("res://resources/characters/anatomy/portrait.res")
const HANDS := [preload("res://resources/characters/anatomy/left_hand.res"),
		preload("res://resources/characters/anatomy/right_hand.res")]

# Malar breadth, jaw breadth, chin length (mm), nose projection (mm).
# First 24 heads are male; the last eight are female.
const PLANES := [
	Vector4(1.00, .99, 0, 0), Vector4(1.06, 1.12, -3, -3),
	Vector4(.94, .92, 6, 3), Vector4(1.01, 1.09, 4, -4),
	Vector4(.97, .89, -4, 5), Vector4(.95, 1.01, 5, 9),
	Vector4(1.04, 1.14, 2, 3), Vector4(.94, .96, -5, -6),
	Vector4(.98, .82, 1, -6), Vector4(1.03, .90, 4, -2),
	Vector4(1.05, 1.15, 0, 7), Vector4(1.08, 1.03, -6, 1),
	Vector4(.93, .84, 8, -4), Vector4(1.07, 1.11, -7, 6),
	Vector4(1.02, 1.04, 7, 8), Vector4(.97, 1.13, 3, 1),
	Vector4(1.05, .87, -2, 6), Vector4(.93, .90, -7, -3),
	Vector4(1.00, 1.05, -6, -7), Vector4(1.03, .98, 7, -7),
	Vector4(.94, .95, 1, -1), Vector4(1.08, .96, -4, -5),
	Vector4(.98, 1.10, -5, 7), Vector4(.95, .85, 5, 7),
	Vector4(.94, .78, -6, -8), Vector4(1.01, .84, -3, -4),
	Vector4(.93, .89, 2, -5), Vector4(.98, .81, 3, 1),
	Vector4(.99, .93, -5, -6), Vector4(.92, .80, 4, -3),
	Vector4(1.04, .91, 0, 2), Vector4(.95, .85, -8, -1),
]
# Alar width, mouth width, orbital separation (mm per side), ear flare (mm).
const FEATURES := [
	Vector4(.99, 1., 0, 0), Vector4(1.19, 1.12, 1, -2),
	Vector4(.86, .91, -1, 2), Vector4(1.02, 1.10, -2, 5),
	Vector4(.91, .9, 2, 0), Vector4(1.04, .92, -2, 6),
	Vector4(.92, 1.13, 1, -2), Vector4(.96, .88, 2, -1),
	Vector4(.87, 1.12, 0, 3), Vector4(.94, 1.01, 3, -1),
	Vector4(1.14, 1.12, -1, 4), Vector4(1.15, 1.07, 1, 2),
	Vector4(.87, .85, 2, 3), Vector4(1.10, .96, -2, -3),
	Vector4(.98, 1.06, 1, 1), Vector4(1.19, 1.15, -1, 4),
	Vector4(.85, .97, -2, -2), Vector4(1.12, .91, -1, 5),
	Vector4(.89, 1.10, 2, -1), Vector4(1.12, .82, 1, 4),
	Vector4(1.09, 1.13, -2, 1), Vector4(1.11, 1.04, 2, 4),
	Vector4(.89, 1.06, 1, 0), Vector4(.94, .93, -1, 6),
	Vector4(.83, .88, 1, -2), Vector4(.91, .98, -2, 1),
	Vector4(.95, 1.02, 2, -1), Vector4(.81, .96, 0, -3),
	Vector4(1.03, 1.04, -1, 2), Vector4(.84, .85, 1, 0),
	Vector4(.96, .90, 2, -1), Vector4(.93, 1.07, -1, -3),
]

static var _library: Dictionary[int, Dictionary] = {}


static func portrait(index: int) -> Dictionary:
	if not _library.has(index):
		var parts := {}
		for i in BASE.get_surface_count():
			var key := BASE.surface_get_name(i)
			parts[key] = _shape(i, key, index)
		if index >= 24:
			parts["Chignon"] = _chignon(index)
		else:
			parts["Moustache"] = _whiskers(index)
			parts["Beard"] = _beard(index)
		_library[index] = parts
	return _library[index]


static func _sculpt(point: Vector3, id: int) -> Vector3:
	var shape: Vector4 = PLANES[id]
	var features: Vector4 = FEATURES[id]
	var x := absf(point.x)
	var y := point.y
	var front := smoothstep(.046, .119, -point.z)
	var jaw := (1.0 - smoothstep(.101, .159, y)) * smoothstep(.018, .081, y)
	var malar := smoothstep(.089, .156, y) * (1.0 - smoothstep(.198, .271, y))
	var nose := (1.0 - smoothstep(.009, .026, x)) * smoothstep(.127, .142, y) * (1.0 - smoothstep(.148, .187, y)) * front
	var lips := (1.0 - smoothstep(.018, .044, x)) * smoothstep(.095, .113, y) * (1.0 - smoothstep(.122, .137, y)) * front
	var eye := smoothstep(.007, .020, x) * (1.0 - smoothstep(.046, .064, x)) * smoothstep(.152, .177, y) * (1.0 - smoothstep(.196, .218, y)) * front
	var ear := smoothstep(.066, .084, x) * (1.0 - front)
	var chin := smoothstep(.044, .082, y) * (1.0 - smoothstep(.09, .134, y)) * front
	var female := id >= 24
	var out := point
	out.x *= 1.0 + (shape.x - 1.0) * malar + (shape.y - 1.0) * jaw + (features.x - 1.0) * nose + (features.y - 1.0) * lips
	out.x += signf(point.x) * .001 * (features.z * eye + features.w * ear)
	out.x *= lerpf(.70 if female else .77, 1., smoothstep(.032, .102, y))
	out.y = y * .949 - .007 - chin * shape.z * .001
	out.z += .033 * smoothstep(.007, .108, y)
	out.z -= .001 * (nose * shape.w + chin * shape.z * .38 + front * malar * (shape.x - 1.) * 49.)
	if female:
		# Draw in the glabella and masseter; retain lip volume and cheek relief.
		out.z += .004 * front * smoothstep(.175, .199, y) * (1. - smoothstep(.208, .23, y))
		out.z += .003 * chin - .0016 * lips
		out.y += (y - .185) * .14 * eye
	return out


static func _shape(surface: int, key: String, id: int) -> ArrayMesh:
	var array := BASE.surface_get_arrays(surface)
	var points: PackedVector3Array = array[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = array[Mesh.ARRAY_NORMAL]
	var mesh := ArrayMesh.new()
	var morphs: Array[Array] = []
	var blink := PackedVector3Array()
	var talk := PackedVector3Array()
	for i in points.size():
		var p := points[i]
		var v := _sculpt(p, id)
		if key == "hair":
			# Raise the forelock or comb it to the side. The covered crown
			# remains inside the same hat; the nape meets a pinned braid.
			var line := smoothstep(.053, .127, -p.z) * smoothstep(.19, .221, p.y)
			var wave := sin(p.x * 101. + p.y * 17. + id)
			v.y += (.003 * wave + .004 * (id % 4)) * line
			v.x += ((id % 3) - 1.) * .008 * line
			if id >= 24:
				v.z += .009 * smoothstep(.015, .060, p.z)
				v.y -= .014 * smoothstep(.015, .060, p.z)
		elif key == "eyebrows":
			v.z -= .001
			v.y += ((id % 5) - 2.) * .00075
		elif key == "face":
			var x := absf(p.x)
			var lid := smoothstep(.015, .025, x) * (1.0 - smoothstep(.044, .055, x))
			lid *= smoothstep(.172, .179, p.y) * (1.0 - smoothstep(.192, .201, p.y)) * smoothstep(.090, .114, -p.z)
			var crease := .183 + .12 * (x - .031)
			blink.append(Vector3(0, (crease - p.y) * .96 * lid, -.0025 * lid))
			var speech := smoothstep(.101, .135, -p.z) * (1. - smoothstep(.016, .040, x))
			var lower := smoothstep(.088, .106, p.y) * (1. - smoothstep(.113, .118, p.y))
			var upper := smoothstep(.114, .119, p.y) * (1. - smoothstep(.120, .129, p.y))
			talk.append(Vector3(-p.x * .065, -.0052 * lower + .0014 * upper, -.001 * upper) * speech)
		points[i] = v
		# Inverse transpose of the dominant nonuniform scale; preserve UV seam
		# normals from the authored source, including both sides of the neck cut.
		var width: float = lerpf(PLANES[id].y, PLANES[id].x, smoothstep(.093, .164, p.y))
		normals[i] = (normals[i] / Vector3(width, .949, 1.)).normalized()
	array[Mesh.ARRAY_VERTEX] = points
	array[Mesh.ARRAY_NORMAL] = normals
	if key == "face":
		mesh.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED
		mesh.add_blend_shape("Blink")
		mesh.add_blend_shape("Speech")
		for delta: PackedVector3Array in [blink, talk]:
			for i in points.size():
				delta[i] += points[i]
			var morph := []
			morph.resize(Mesh.ARRAY_MAX)
			morph[Mesh.ARRAY_VERTEX] = delta
			morph[Mesh.ARRAY_NORMAL] = normals
			morphs.append(morph)
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, array, morphs, BASE.get_meta(key + "_indices"))
	return mesh


static func _whiskers(id: int) -> ArrayMesh:
	var rows: Array[PackedVector3Array] = []
	for row in 5:
		var points := PackedVector3Array()
		for i in 41:
			var t := (i - 20) * .05
			var u := absf(t)
			var fullness := (1. - u * u * u) * (.0033 + .0005 * (id % 4))
			var y := .125 - .007 * u + (.002 + (id % 3) * .004) * pow(u, 6.)
			var z := -.143 + .019 * u * u - .002 * sin(PI * row / 4.)
			points.append(_sculpt(Vector3(.034 * t, y + (row - 2.) * fullness * .55, z), id))
		rows.append(points)
	return mesh_rings(rows, true, false, false)


static func _beard(id: int) -> ArrayMesh:
	var rows: Array[PackedVector3Array] = []
	for row in 13:
		var points := PackedVector3Array()
		var t := row / 12.
		for i in 41:
			var u := (i - 20.) / 20.
			var side := absf(u)
			var low := .069 + .064 * side * side
			var high := .106 + .044 * side * side
			var wave := sin(u * 61. + t * 5.) * .0016
			var y := lerpf(low, high, t)
			var z := -.135 + .047 * side * side + .025 * pow(side, 7.)
			var point := _sculpt(Vector3(u * .065, y, z), id)
			point.y -= (.009 + (id % 3) * .008) * (1. - side) * (1. - t)
			point.z -= (.012 + wave) * sin(t * PI) + .006 * t
			point.z += .042 * pow(1. - t, 4.)
			points.append(point)
		rows.append(points)
	return mesh_rings(rows, true, false, false)


static func _chignon(id: int) -> ArrayMesh:
	var rows: Array[PackedVector3Array] = []
	for row in 13:
		var ring := PackedVector3Array()
		var t := row / 12.
		for i in 32:
			var a := i * TAU / 32.
			var knot := sin(PI * lerpf(.04, .96, t)) * (.044 + .003 * cos(a * 8. + t * 7.))
			ring.append(Vector3(sin(a) * knot, .088 + t * .086 + .004 * (id % 3),
					.085 - cos(a) * knot * .76 + sin(t * PI) * .011))
		rows.append(ring)
	return mesh_rings(rows, true, true)


static func mesh_rings(rows: Array[PackedVector3Array], use_lod := false,
		caps := false, closed := true) -> ArrayMesh:
	var width := rows[0].size()
	var vertices := PackedVector3Array()
	for row in rows:
		vertices.append_array(row)
	if caps:
		for end in [0,rows.size()-1]:
			var center := Vector3.ZERO
			for point in rows[end]:
				center += point / width
			vertices.append(center)
	var columns := width if closed else width-1
	var indices := _ring_indices(rows.size(), width, rows.size(), columns, caps, closed)
	var normals := PackedVector3Array()
	normals.resize(vertices.size())
	for i in range(0, indices.size(), 3):
		var a := indices[i]
		var b := indices[i+1]
		var c := indices[i+2]
		var normal := (vertices[c]-vertices[a]).cross(vertices[b]-vertices[a])
		normals[a] += normal
		normals[b] += normal
		normals[c] += normal
	for i in normals.size():
		normals[i] = normals[i].normalized()
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	var lods := ring_lods(rows.size(),width,caps,closed) if use_lod else {}
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays,[],lods)
	return mesh


static func ring_lods(height: int, width: int, caps: bool, closed: bool) -> Dictionary:
	var lods := {}
	var columns := width if closed else width-1
	var ring_counts := [
		maxi(3, ceili(height*.72)), maxi(3, ceili(height*.52)), 3]
	var column_counts := [
		maxi(8,columns >> 1), maxi(6,columns >> 2), maxi(5,columns >> 3)]
	var errors := [.008,.022,.052]
	for i in errors.size():
		var rings: int = mini(ring_counts[i],height)
		var segments: int = mini(column_counts[i],columns)
		if rings < height or segments < columns:
			lods[errors[i]] = _ring_indices(height,width,rings,segments,caps,closed)
	return lods


static func _ring_indices(height: int, width: int, ring_count: int,
		columns: int, caps: bool, closed: bool) -> PackedInt32Array:
	var indices := PackedInt32Array()
	var span := width if closed else width-1
	for row in range(ring_count-1):
		var lower := roundi(float(row)*(height-1)/(ring_count-1))*width
		var upper := roundi(float(row+1)*(height-1)/(ring_count-1))*width
		for col in columns:
			var a := floori(float(col)*span/columns)
			var b := floori(float(col+1)*span/columns)%width
			indices.append_array(PackedInt32Array([lower+a,lower+b,upper+b,lower+a,upper+b,upper+a]))
	if caps:
		var last := (height-1)*width
		var bottom := height*width
		for col in columns:
			var a := floori(float(col)*span/columns)
			var b := floori(float(col+1)*span/columns)%width
			indices.append_array(PackedInt32Array([bottom,b,a,bottom+1,last+a,last+b]))
	return indices
