extends RefCounted

## Patterns in metres or the original scene's scaled dressmaking coordinates.
## The NPC skeleton combines them into its material surfaces at bind time.
const Rings = preload("res://scripts/player/character_head.gd")
const Detail = preload("res://scripts/player/character_detail.gd")

enum Cut { TUNIC, BLOUSE, KAFTAN, BODICE, GREATCOAT }
static var _cache: Dictionary = {}


# A closed bodice uses the original jacket sections, preserving all of the
# existing collar/sleeve sockets. Darts, pleats and waist suppression differ by cut.
static func fitted(cut: Cut) -> ArrayMesh:
	var key := "bodice:%d" % cut
	if _cache.has(key):
		return _cache[key]
	var rows: Array[PackedVector3Array] = []
	for section: Vector4 in Detail.COAT_RINGS:
		var ring := PackedVector3Array()
		for i in 32:
			var a := TAU * i / 32.0
			var side := cos(a)
			var front := -sin(a)
			var waist := 1.0 - smoothstep(-.42, .14, section.x)
			var shoulder := smoothstep(.23, .48, section.x)
			var pleat := cos(12.0 * a + section.x * 1.3)
			var x := section.y
			var depth := section.z
			match cut:
				Cut.BODICE:
					x *= 1.0 - .112 * waist
					depth += maxf(front, 0.0) * (.057 + pleat * .013) * (1.0 - waist) * (1.0 - shoulder)
				Cut.BLOUSE:
					x += .020 * pleat * waist
					depth += .027 * pleat * (1.0 - shoulder)
				Cut.GREATCOAT:
					x *= 1.025
					depth += .023 * (1.0 - shoulder)
				Cut.KAFTAN:
					x += .023 * smoothstep(-.43, -.19, section.x) * (1.0 - shoulder)
					depth += .017 * pleat * waist
				Cut.TUNIC:
					x *= 1.0 - .05 * waist
					depth += .012 * smoothstep(.96, 1.0, front)
			# Pressed back seam; shallow bias wrinkles near the armpit.
			depth -= .014 * smoothstep(.978, 1.0, -front)
			depth += .010 * sin(31. * section.x + a) * smoothstep(.6, .97, absf(side))
			ring.append(Vector3(side * x, section.x, section.w - front * depth))
		rows.append(ring)
	_cache[key] = Rings.mesh_rings(rows, true, true)
	return _cache[key]


# The side panels stop short of centre front. Their turnback opens over the
# knees; the back has extra allowance in the inverted pleat. Axis +Z points down.
static func coat_panels(heavy: bool, full: bool) -> ArrayMesh:
	var key := "skirts:%s:%s" % [heavy, full]
	if _cache.has(key):
		return _cache[key]
	var rows: Array[PackedVector3Array] = []
	# Distance down, half-width, depth, front cutaway.
	for section: Vector4 in [
			Vector4(0, .178, .151, .025), Vector4(.052, .207, .161, .031),
			Vector4(.22, .228, .186, .06), Vector4(.46, .232, .211, .11),
			Vector4(.71, .237, .226, .16), Vector4(.96, .251, .253, .24),
			Vector4(1., .254, .256, .25), Vector4(.994, .247, .249, .25)]:
		var row := PackedVector3Array()
		var slit := section.w * (1.4 if not heavy else .78)
		for j in 33:
			var a := 1.5 * PI - slit - (TAU - 2.0 * slit) * j / 32.0
			var back := smoothstep(.37, .98, sin(a))
			var box_pleat := maxf(0., cos(8.0 * a)) * back
			var gathers := section.x * (.009 * sin(7. * a) - .022 * box_pleat)
			# Press the quarters over each kneecap rather than raising the
			# radius around the entire hem (right under the hands).
			var ease := smoothstep(.0, .31, section.x) * smoothstep(.10, .60, -sin(a))
			var y := sin(a) * (section.z + gathers + (.015 if heavy else 0.0)) - ease * .041
			var width := section.y + gathers * .6 + (.011 if full else 0.)
			var hem := section.x - .056 * section.x * smoothstep(.7, .99, -sin(a))
			row.append(Vector3(cos(a) * width, y + .012 * section.x, hem))
		rows.append(row)
	_cache[key] = Rings.mesh_rings(rows, true, false, false)
	return _cache[key]


static func gored_skirt(gored: bool, walking: bool) -> ArrayMesh:
	var key := "gore:%s:%s" % [gored, walking]
	if _cache.has(key):
		return _cache[key]
	var rows: Array[PackedVector3Array] = []
	# Fitted hip yoke, flare, second band at the foot and a real turned hem.
	for level: Vector4 in [
			Vector4(0., .003, .153, .143), Vector4(.04, .005, .181, .154),
			Vector4(.16, .009, .208, .179), Vector4(.30, .018, .234, .204),
			Vector4(.50, .020, .257, .248), Vector4(.63, .024, .281, .283),
			Vector4(.689, .024, .303, .296), Vector4(.696, .025, .308, .304),
			Vector4(.706, .026, .308, .305), Vector4(.71, .026, .304, .302),
			Vector4(.798, .026, .338, .331), Vector4(.81, .026, .339, .33),
			Vector4(.805, .026, .324, .314)]:
		var ring := PackedVector3Array()
		for i in 40:
			var a := -TAU * i / 40.0
			var down := level.x / .81
			var panels := 8.0 if gored else 6.0
			var fold := cos(a * panels + .38 * down) * (.011 + .010 * smoothstep(0., 1., sin(a)))
			var flare := down * down * (.013 if gored else -.004)
			var width := level.z + fold * down + flare
			var rear := smoothstep(.10, 1., sin(a))
			var length := level.x * (.966 if walking else 1.) + down * (.023 * rear - .009)
			ring.append(Vector3(cos(a) * width,
					level.y + sin(a) * (level.w + .7 * fold * down + .025 * rear * down), length))
		rows.append(ring)
	_cache[key] = Rings.mesh_rings(rows, true)
	return _cache[key]


static func profile(key: String, sections: Array, crease := .0, angular := 0., sides := 20) -> ArrayMesh:
	if _cache.has(key):
		return _cache[key]
	var rows: Array[PackedVector3Array] = []
	for layer: Vector4 in sections:
		var row := PackedVector3Array()
		for i in sides:
			var a := TAU * float(i) / sides
			var fold := crease * sin(a * 6.0 + 13.0 * layer.x) * cos(a)
			var x := cos(a)
			var z := sin(a)
			# Superellipse for soft, squared satchels rather than sharp-edged boxes.
			if angular > 0.:
				x = signf(x) * pow(absf(x), angular)
				z = signf(z) * pow(absf(z), angular)
			row.append(Vector3(x * (layer.y + fold), layer.x, z * (layer.z + fold) + layer.w))
		rows.append(row)
	_cache[key] = Rings.mesh_rings(rows, true, true)
	return _cache[key]


static func boot_shaft() -> ArrayMesh:
	return profile("officer boot", [
		Vector4(-.5,.365,.352,0), Vector4(-.39,.385,.369,0), Vector4(-.335,.403,.378,.015),
		Vector4(-.29,.357,.339,.008), Vector4(-.245,.401,.379,0), Vector4(-.13,.407,.381,-.021),
		Vector4(.09,.449,.448,.012), Vector4(.31,.481,.481,.03), Vector4(.42,.466,.461,.016),
		Vector4(.43,.493,.489,.014), Vector4(.49,.502,.498,.02), Vector4(.5,.476,.471,.02)], .007)


static func shoe(side: int, fine: bool) -> ArrayMesh:
	var key := "last:%d:%s" % [side, fine]
	if _cache.has(key):
		return _cache[key]
	var rows: Array[PackedVector3Array] = []
	for size: Vector4 in [
			Vector4(-.084,.064,.116,-.060), Vector4(-.074,.067,.119,-.059),
			Vector4(-.063,.065,.119,-.059), Vector4(-.058,.063,.116,-.060),
			Vector4(-.035,.059,.101,-.049), Vector4(-.016,.054,.076,-.033),
			Vector4(.015,.053,.059,-.010), Vector4(.041,.052,.054,.001),
			Vector4(.094,.051,.051,.002), Vector4(.101,.053,.054,.002),
			Vector4(.108,.051,.051,.002), Vector4(.116,.046,.047,.002)]:
		var ring := PackedVector3Array()
		for i in 20:
			var a := TAU * i / 20.0
			var toe := smoothstep(.22, 1.0, -sin(a)) * (1.0 - smoothstep(-.06, -.008, size.x))
			var taper := .11 if fine else .035
			ring.append(Vector3(cos(a) * (size.y - taper * size.y * toe) + (.004 if side == 0 else -.004) * toe,
					size.x, size.w + sin(a) * size.z))
		rows.append(ring)
	_cache[key] = Rings.mesh_rings(rows, true, true)
	return _cache[key]


static func bag() -> ArrayMesh:
	return profile("gusset bag", [
		Vector4(-.5,.402,.402,0), Vector4(-.44,.475,.472,0), Vector4(.07,.5,.486,0),
		Vector4(.09,.499,.50,-.025), Vector4(.19,.49,.498,-.021),
		Vector4(.39,.476,.451,-.012), Vector4(.48,.456,.390,0), Vector4(.5,.435,.325,.01)], .0,.36,16)


# Swept tape with an inset at the folded edges. Also used for sash and lapel piping.
static func ribbon(key: String, path: Array, half_width: float) -> ArrayMesh:
	if _cache.has(key):
		return _cache[key]
	var rows: Array[PackedVector3Array] = []
	for centre: Vector3 in path:
		var row := PackedVector3Array()
		for across: float in [-1., -.83, .83, 1.]:
			row.append(centre + Vector3(across * half_width, 0., absf(across) * .002))
		rows.append(row)
	_cache[key] = Rings.mesh_rings(rows, false, false, false)
	return _cache[key]


static func button_row(key: String, centres: Array, radius: float) -> ArrayMesh:
	if _cache.has(key):
		return _cache[key]
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for centre: Vector3 in centres:
		for i in 10:
			var a := TAU * i / 10.
			var b := TAU * (i+1) / 10.
			var left := Vector3(cos(a), sin(a), 0.)
			var right := Vector3(cos(b), sin(b), 0.)
			tool.set_normal(Vector3.FORWARD)
			tool.add_vertex(centre + Vector3.FORWARD * .0024)
			tool.set_normal((left + Vector3.FORWARD).normalized())
			tool.add_vertex(centre + left * radius)
			tool.set_normal((right + Vector3.FORWARD).normalized())
			tool.add_vertex(centre + right * radius)
	tool.index()
	_cache[key] = tool.commit()
	return _cache[key]
