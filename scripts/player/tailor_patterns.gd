extends RefCounted

## Patterns in metres or the original scene's scaled dressmaking coordinates.
## The NPC skeleton combines them into its material surfaces at bind time.
const Rings = preload("res://scripts/player/character_head.gd")
const Detail = preload("res://scripts/player/character_detail.gd")

enum Cut { TUNIC, BLOUSE, KAFTAN, BODICE, GREATCOAT, LOUNGE }
static var _cache: Dictionary = {}


# A closed bodice uses the original jacket sections, preserving all of the
# existing collar/sleeve sockets. Darts, pleats and waist suppression differ by cut.
static func fitted(cut: Cut) -> ArrayMesh:
	var key := "bodice:%d" % cut
	if _cache.has(key):
		return _cache[key]
	var rows: Array[PackedVector3Array] = []
	# Open the two quarters down to the waist, exposing the vest only
	# between their edges. The lining sits an additional layer behind it.
	var open := cut == Cut.LOUNGE
	var opening := [.15, .22, .265, .34, .44, .52, .52, .58]
	for row in Detail.COAT_RINGS.size():
		var section: Vector4 = Detail.COAT_RINGS[row]
		var ring := PackedVector3Array()
		for i in (33 if open else 32):
			var a := TAU * i / 32.0
			if open:
				var slit: float = opening[row]
				a = -.5 * PI + slit + (TAU - 2. * slit) * i / 32.
			var side := cos(a)
			var front := -sin(a)
			var waist := 1.0 - smoothstep(-.42, .14, section.x)
			var shoulder := smoothstep(.23, .48, section.x)
			var pleat := cos(12.0 * a + section.x * 1.3)
			var x := section.y
			var depth := section.z
			match cut:
				Cut.BODICE:
					var dart := smoothstep(.93, 1., cos(10. * a))
					x *= 1.0 - .15 * waist
					depth += maxf(front, 0.) * (.065 + .013 * pleat) * (1. - waist) * (1. - shoulder)
					depth -= .016 * waist * dart
				Cut.LOUNGE:
					x *= 1. - .045 * waist
				Cut.BLOUSE:
					# Gather the shirt into the waistband instead of letting
					# the loose shirttail project through it.
					x += .020 * pleat * waist
					depth += .027 * pleat * (1.0 - shoulder)
					if row == 0:
						x *= .88
						depth *= .86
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
	_cache[key] = Rings.mesh_rings(rows, true, not open, not open)
	return _cache[key]


# A pressed front insert. Sections run from waist to collar and give height,
# half-width, centre depth and the turn back at the side seams, in metres.
static func inset(key: String, sections: Array, gathers := .0) -> ArrayMesh:
	if _cache.has(key):
		return _cache[key]
	var rows: Array[PackedVector3Array] = []
	for section: Vector4 in sections:
		var row := PackedVector3Array()
		for i in 17:
			var u := i / 8. - 1.
			var tuck := gathers * cos(4. * PI * u) * (1. - u * u)
			row.append(Vector3(u * section.y, section.x, section.z + section.w * u * u + tuck))
		rows.append(row)
	_cache[key] = Rings.mesh_rings(rows, true, false, false)
	return _cache[key]


# Roll the lapel over the actual opening. A narrow return at the free edge
# makes the notch readable in profile rather than drawing a triangle on top.
static func notched_lapel(side: float) -> ArrayMesh:
	var key := "lapel:%d" % int(side)
	if _cache.has(key):
		return _cache[key]
	var rows: Array[PackedVector3Array] = []
	# y, fold line x, edge x, z at fold
	for level: Vector4 in [
			Vector4(.180,.042,.047,-.129), Vector4(.240,.044,.068,-.137),
			Vector4(.333,.050,.100,-.144), Vector4(.417,.062,.140,-.135),
			Vector4(.453,.065,.145,-.123), Vector4(.459,.066,.106,-.119),
			Vector4(.470,.067,.124,-.116), Vector4(.516,.060,.109,-.092),
			Vector4(.545,.052,.076,-.062)]:
		var row := PackedVector3Array()
		for u: float in [.0,.08,.46,.93,1.]:
			var x := lerpf(level.y, level.z, u)
			var setback := 1.72 * (x * x - level.y * level.y)
			var fold := .004 * sin(PI * u)
			row.append(Vector3(side * x, level.x, level.w + setback - fold))
		if side < 0.:
			row.reverse()
		rows.append(row)
	_cache[key] = Rings.mesh_rings(rows, true, false, false)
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
			Vector4(0, .176, .136, .025), Vector4(.052, .197, .155, .031),
			Vector4(.139, .215, .178, .042), Vector4(.22, .224, .193, .06), Vector4(.46, .232, .211, .11),
			Vector4(.71, .237, .226, .16), Vector4(.96, .251, .253, .24),
			Vector4(1., .254, .256, .25), Vector4(.994, .247, .249, .25)]:
		var row := PackedVector3Array()
		var slit := section.w * (1.4 if not heavy else .78)
		for j in 33:
			var a := 1.5 * PI - slit - (TAU - 2.0 * slit) * j / 32.0
			var back := smoothstep(.37, .98, sin(a))
			var box_pleat := maxf(0., cos(8.0 * a)) * back
			var gathers := section.x * (.009 * sin(7. * a) - .022 * box_pleat)
			gathers += .009 * smoothstep(.17, .79, section.x) * back * cos(16. * a)
			# Press the quarters over each kneecap rather than raising the
			# radius around the entire hem (right under the hands).
			var ease := smoothstep(.0, .26, section.x) * smoothstep(.08, .58, -sin(a))
			var y := sin(a) * (section.z + gathers + (.015 if heavy else 0.0)) - ease * .055
			var width := section.y + gathers * .6 + (.007 if full else 0.)
			var hem := section.x - .056 * section.x * smoothstep(.7, .99, -sin(a))
			row.append(Vector3(cos(a) * width, y + .012 * section.x, hem))
		# Continue round the cut edge and back along the inside lining.
		# Joining the two windings keeps the back visible through the vent.
		for j in range(row.size()-1, -1, -1):
			var p := row[j]
			row.append(Vector3(.985 * p.x, .985 * p.y, p.z))
		rows.append(row)
	_cache[key] = Rings.mesh_rings(rows, true)
	# The front parts track the knee. The long back vent hangs from
	# the hip instead of getting pulled through a folding calf.
	_cache[key].set_meta(&"rear_drape", .49)
	return _cache[key]


static func gored_skirt(gored: bool, walking: bool) -> ArrayMesh:
	var key := "gore:%s:%s" % [gored, walking]
	if _cache.has(key):
		return _cache[key]
	var rows: Array[PackedVector3Array] = []
	# Fitted hip yoke, flare, second band at the foot and a real turned hem.
	for level: Vector4 in [
			Vector4(0., .003, .144, .132), Vector4(.04, .005, .166, .149),
			Vector4(.16, .009, .205, .179), Vector4(.30, .018, .222, .204),
			Vector4(.50, .020, .249, .248), Vector4(.63, .024, .280, .283),
			Vector4(.689, .024, .303, .296), Vector4(.696, .025, .308, .304),
			Vector4(.706, .026, .308, .305), Vector4(.71, .026, .304, .302),
			Vector4(.798, .026, .338, .331), Vector4(.81, .026, .339, .33),
			Vector4(.805, .026, .324, .314)]:
		var ring := PackedVector3Array()
		for i in 48:
			var a := -TAU * i / 48.0
			var down := level.x / .81
			var panels := 8.0 if gored else 6.0
			# Quiet flat front, narrow fan pleats opening to either side
			# of the centre back; the skirt clears the hands before flaring.
			var rear := smoothstep(-.4, .96, sin(a))
			var phase := a * panels + .34 * down + .48 * sin(3. * a)
			var release := smoothstep(.22, .94, down)
			var fold := (.011 + .016 * rear) * release * cos(phase)
			fold -= .009 * smoothstep(.11,.46,down) * rear * cos(2. * phase)
			var flare := release * (.036 if gored else (.003 if walking else .021))
			var width := level.z + fold + flare
			var length := level.x * (.966 if walking else 1.) + down * (.031 * rear - .008)
			var sweep := level.w + .78 * fold + (.042 * rear + .012) * down
			ring.append(Vector3(cos(a) * width, level.y + sin(a) * sweep,
					length - fold * .16 * down))
		rows.append(ring)
	_cache[key] = Rings.mesh_rings(rows, true)
	# The back of the hem is carried by the trailing heel on recovery.
	_cache[key].set_meta(&"rear_drape", .61)
	return _cache[key]


# A shoulder mantle falls from the neck, not from a horizontal disc.
# The clasp closes the two fronts at the chest; below it they swing apart.
static func mantle(binding: bool) -> ArrayMesh:
	var key := "mantle:%s" % binding
	if _cache.has(key):
		return _cache[key]
	var rows: Array[PackedVector3Array] = []
	for section: Vector4 in [Vector4(.204,.328,.206,.128), Vector4(.211,.329,.207,.122),
			Vector4(.221,.326,.204,.115), Vector4(.275,.307,.194,.086),
			Vector4(.411,.265,.170,.006), Vector4(.467,.237,.149,.003),
			Vector4(.511,.204,.126,.0), Vector4(.537,.157,.098,.0),
			Vector4(.561,.084,.081,.0)]:
		if binding and section.x > .222:
			break
		var row := PackedVector3Array()
		for j in 41:
			var a := -.5 * PI + section.w + (TAU - 2. * section.w) * j / 40.
			var fall := 1. - smoothstep(.213, .519, section.x)
			var fold := fall * (.010 * cos(9. * a) + .004 * cos(17. * a))
			var radius := fold + (.0025 if binding else .0)
			var sweep := .060 * fall * smoothstep(.2, 1., -sin(a))
			row.append(Vector3(cos(a) * (section.y + radius), section.x + sweep - .22 * fold,
					sin(a) * (section.z + radius) + .006))
		rows.append(row)
	_cache[key] = Rings.mesh_rings(rows, true, false, false)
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


static func trouser_seat() -> ArrayMesh:
	var key := "trouser seat"
	if _cache.has(key):
		return _cache[key]
	var rows: Array[PackedVector3Array] = []
	for section: Vector4 in [Vector4(-.052,.19,.100,.016), Vector4(-.023,.204,.121,.017),
			Vector4(.016,.207,.135,.014), Vector4(.053,.196,.141,.010),
			Vector4(.079,.185,.144,.008), Vector4(.095,.184,.140,.008)]:
		var row := PackedVector3Array()
		for i in 32:
			var a := TAU * i / 32.
			var centre := 1. - smoothstep(0., .67, absf(cos(a)))
			var split := (1. - smoothstep(-.057,.012,section.x)) * centre
			row.append(Vector3(cos(a) * section.y, section.x - .061 * split,
					sin(a) * (section.z - .048 * split) + section.w))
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


static func purse() -> ArrayMesh:
	return profile("reticule", [
			Vector4(-.50,.146,.118,0), Vector4(-.46,.334,.312,0),
			Vector4(-.30,.469,.461,0), Vector4(-.11,.504,.502,0),
			Vector4(.03,.478,.450,0), Vector4(.07,.496,.513,-.027),
			Vector4(.20,.447,.463,-.022), Vector4(.31,.349,.378,-.016),
			Vector4(.37,.260,.225,0), Vector4(.49,.228,.142,.196)], .024,.76)


# A bent leather handle runs from the two gussets into the carried grip.
# Coordinates are local to the bag so the loop follows its secondary sway.
static func carry_loop(label: String, grip: Vector3) -> ArrayMesh:
	var key := "handle:" + label
	if _cache.has(key):
		return _cache[key]
	var rows: Array[PackedVector3Array] = []
	for i in 9:
		var angle := PI * i / 8.
		var lift := sin(angle)
		var centre := Vector3(.0, .425, -.314 * cos(angle)) + (grip - Vector3(.0,.425,.0)) * lift
		var along := Vector3(0., -sin(angle), cos(angle))
		var row := PackedVector3Array()
		for j in 8:
			var a := TAU * j / 8.
			row.append(centre + Vector3.RIGHT * (.076 * cos(a)) + along * (.037 * sin(a)))
		rows.append(row)
	_cache[key] = Rings.mesh_rings(rows)
	return _cache[key]


static func bag() -> ArrayMesh:
	return profile("gusset bag", [
		Vector4(-.5,.402,.402,0), Vector4(-.44,.475,.472,0), Vector4(.07,.5,.486,0),
		Vector4(.09,.499,.50,-.025), Vector4(.19,.49,.498,-.021),
		Vector4(.39,.476,.451,-.012), Vector4(.48,.456,.390,0), Vector4(.5,.435,.325,.01)], .0,.36,16)


# Swept tape with an inset at the folded edges. Also used for sash and lapel piping.
static func ribbon(key: String, path: Array, half_width: float, shell: MeshInstance3D = null) -> ArrayMesh:
	if _cache.has(key):
		return _cache[key]
	var rows: Array[PackedVector3Array] = []
	var blouse := PackedVector3Array()
	if shell:
		blouse = shell.transform * shell.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	# Pin across each convex section, not just at the ends of a long
	# diagonal. Otherwise the tape tunnels through at the crossing.
	var pins: Array[Vector3] = [path[0]]
	for i in range(1, path.size()):
		var a: Vector3 = path[i-1]
		var b: Vector3 = path[i]
		var steps := maxi(1, ceili(a.distance_to(b) / .028)) if shell else 1
		for j in range(1, steps + 1):
			pins.append(a.lerp(b, float(j) / steps))
	for centre: Vector3 in pins:
		var row := PackedVector3Array()
		for across: float in [-1., -.83, .83, 1.]:
			var p := centre + Vector3(across * half_width, 0., absf(across) * .002)
			if shell and p.y <= .524:
				p.z = _over_shirt(blouse, p, .009 - absf(across) * .0015)
			row.append(p)
		rows.append(row)
	_cache[key] = Rings.mesh_rings(rows, false, false, false)
	return _cache[key]


# Trace each edge of the braces on the same closed sections as fitted().
# Cost is paid once per pattern, not per walker, pose or rendered frame.
static func _over_shirt(blouse: PackedVector3Array, p: Vector3, allowance: float) -> float:
	const SIDES := 32
	for level in Detail.COAT_RINGS.size() - 1:
		var base := level * SIDES
		var low := blouse[base].y
		var high := blouse[base + SIDES].y
		if p.y < low or p.y > high:
			continue
		var height := inverse_lerp(low, high, p.y)
		var start := 0 if p.z > 0. else SIDES / 2
		for i in range(start, start + SIDES / 2):
			var next := (i + 1) % SIDES
			var a := blouse[base+i].lerp(blouse[base+i+SIDES], height)
			var b := blouse[base+next].lerp(blouse[base+next+SIDES], height)
			if p.x >= minf(a.x,b.x) and p.x <= maxf(a.x,b.x):
				return lerpf(a.z, b.z, inverse_lerp(a.x, b.x, p.x)) + signf(p.z) * allowance
	return p.z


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


# Bent, turned-over edge and underside of the peak. The side tips bury
# themselves inside the band; the raised centre clears the eyebrows.
static func cap_peak() -> ArrayMesh:
	if _cache.has("peak"):
		return _cache["peak"]
	var rows: Array[PackedVector3Array] = []
	for lip: Vector2 in [Vector2(0., -.006), Vector2(.90, -.006), Vector2(1., -.004),
			Vector2(1., -.001), Vector2(.87, 0.), Vector2(0., 0.)]:
		var row := PackedVector3Array()
		for i in 17:
			var a := (i - 8) * .160
			var front := cos(a)
			var forward := lip.x * front * front
			row.append(Vector3(sin(a) * (.094 + .022 * forward),
					.227 + front * .009 - forward * .017 + lip.y, -front * (.088 + .059 * forward)))
		rows.append(row)
	_cache["peak"] = Rings.mesh_rings(rows, false, false, false)
	return _cache["peak"]


# The inner edge tucks under the crown. Scaling a man's bowler brim to
# this width leaves a visible ring of daylight around the hat.
static func turned_brim() -> ArrayMesh:
	if _cache.has("turned brim"):
		return _cache["turned brim"]
	var rows: Array[PackedVector3Array] = []
	for p: Vector3 in [Vector3(.073,.077,.003), Vector3(.113,.103,.003),
			Vector3(.172,.151,.009), Vector3(.177,.156,.012), Vector3(.178,.157,.006),
			Vector3(.172,.151,.002), Vector3(.112,.106,-.004), Vector3(.073,.077,-.003)]:
		var row := PackedVector3Array()
		for i in 32:
			var a := -TAU * i / 32.
			var curl := smoothstep(.08, .172, p.x) * (.014 * cos(a) + .008 * cos(2. * a))
			row.append(Vector3(cos(a) * p.x, p.z + curl, sin(a) * p.y))
		rows.append(row)
	_cache["turned brim"] = Rings.mesh_rings(rows, true)
	return _cache["turned brim"]
