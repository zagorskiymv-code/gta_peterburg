extends RefCounted

## Residential detail for the two surveyed island districts. The original
## volumes and entrance poses stay in Capital1899; every add-on is visual.
enum Style { PLAIN, ECLECTIC, BRICK }
const StaticDepth = preload("res://scripts/world/static_depth_mesh.gd")
const STORY := 3.23
const DOOR_WIDTH := 1.67
const DOOR_HEIGHT := 2.79
const ROOF := "island_hip"
const SURROUND := "island_surround"
const FLAT_SURROUND := "island_flat_surround"
const LINTEL := "island_lintel"
const SHELLS := ["ochre","celadon","rose","chalk","pearl","cream"]

var _shores: Dictionary[String, PackedVector2Array] = {}


func _init(regions: Array) -> void:
	for region in regions:
		var ring := PackedVector2Array()
		for p in region[1]:
			ring.append(Vector2(p[0],p[1]))
		_shores[region[0]] = ring


func district(p: Vector2) -> String:
	for name in _shores:
		if Geometry2D.is_point_in_polygon(p,_shores[name]):
			return name
	return ""


func shell(home: String, lot: Array, wall: String, is_house: bool) -> String:
	# Several profiles on a street, one on both halves of a court entrance.
	# Stable from surveyed coordinates, independent of the capital's RNG.
	if not is_house:
		return wall
	var choice := _choice(lot)
	if home == "petersburg" and choice % 5 in [0,1]:
		return "brick" if choice % 2 == 0 else "burnt"
	return SHELLS[choice % SHELLS.size()]


func build(city, lot: Array, home: String, wall: String, front: bool, wing: bool, sign_title: String, shared_roof := false) -> void:
	var pose: Transform3D = city.frame
	var width: float = lot[2]
	var depth: float = lot[3]
	var floors := int(lot[5])
	var height := STORY*floors+.52
	var style := _style(home,lot,wall,front)
	prepare_roof(city)
	if not city.shapes.has(SURROUND):
		var unit := BoxMesh.new()
		city.shapes[SURROUND] = StaticDepth.architectural_part(_surround(unit,false))
		city.shapes[FLAT_SURROUND] = StaticDepth.architectural_part(_surround(unit,true))
		city.shapes[LINTEL] = StaticDepth.architectural_part(_lintel(unit))
	var roof_rise := minf(1.9,depth * (.155 if style == Style.PLAIN else .19))
	var overhang := .18 if wing else .34
	if not shared_roof:
		city._piece("slate",Vector3.UP*(height+.01),Vector3(width+overhang,roof_rise,depth+overhang),
				false,Vector3.ZERO,ROOF,300)
	city._piece("brick",Vector3(width*.23,height+roof_rise+.1,0),Vector3(.54,1.3,.54),
			false,Vector3.ZERO,"box",185)
	city._piece("stone",Vector3(width*.23,height+roof_rise+.8,0),Vector3(.67,.14,.67),
			false,Vector3.ZERO,"box",185)
	for side in 4:
		if wing and side%2:
			continue # shared party walls between the perimeter wings
		city.frame = pose.rotated_local(Vector3.UP,side*PI/2)
		var length := width if side%2 == 0 else depth
		var face := (depth if side%2 == 0 else width)*.5
		_face(city,length,face,floors,height,style,wall,side==0,front and side==0,
				sign_title if side==0 else "")
	city.frame = Transform3D.IDENTITY


func _style(home: String, lot: Array, wall: String, front: bool) -> Style:
	if wall in ["brick","burnt"]:
		return Style.BRICK
	if front and (_choice(lot)%3 == 0 or (home=="petersburg" and _choice(lot)%3 == 1)):
		return Style.ECLECTIC
	return Style.PLAIN


func _choice(lot: Array) -> int:
	return absi(roundi(lot[0]*137.0)*97 + roundi(lot[1]*103.0)*193)


func _face(city, length: float, face: float, floors: int, top: float, style: Style,
		wall: String, entrance: bool, parade: bool, sign_title: String) -> void:
	# Retain the old door location and bay count. Fit openings to the bay
	# spacing instead of drawing a fixed-width window onto a narrow wing.
	var bays := maxi(2,roundi(length/2.85))
	var pitch := length/bays
	var door_bay := int(bays/2.0)
	var door_x := (float(door_bay)+.5)*pitch-length*.5
	var door_width := minf(DOOR_WIDTH,pitch*.68)
	var stone := "stone" if style==Style.BRICK else "trim"
	if entrance:
		var pose: Transform3D = city.frame
		city.front_doors.append(pose.translated_local(Vector3(door_x,0,face)))
		var gap := door_width*.5+.15
		_band(city,-length*.5,door_x-gap,.30,.64,.20,face,"stone",300)
		_band(city,door_x+gap,length*.5,.30,.64,.20,face,"stone",300)
	else:
		_band(city,-length*.5,length*.5,.30,.64,.20,face,"stone",300)
	# Roofline and sill bands stay outside the opening rectangles.
	_band(city,-length*.5,length*.5,top-.10,.26,.26,face,stone,310)
	_band(city,-length*.5,length*.5,top-.35,.16,.13,face,stone,310)
	if parade:
		for story in range(1,floors):
			_band(city,-length*.5,length*.5,STORY*story+.13,.14,.12,face,stone,115)
		if style != Style.PLAIN:
			# Short courses form corner quoining without crossing the openings.
			var pier := minf(.37,pitch*.16)
			for side in [-1,1]:
				for i in 6:
					var taper := 1.0 if i%2==0 else .7
					city._piece(stone,Vector3(side*(length*.5-pier*.52),.87+i*.42,face+.046),
							Vector3(pier*taper,.34,.14),false,Vector3.ZERO,"box",95)
	# Brick wings show brick lintels and simpler light trim in the court.
	for bay in bays:
		var x := (bay+.5)*pitch-length*.5
		for storey in floors:
			if entrance and storey==0 and bay==door_bay:
				_door(city,x,face,door_width,stone,parade and style!=Style.PLAIN)
				continue
			var y := 1.77 + STORY*storey + (.11 if storey==1 and parade else 0.0)
			var window := minf(1.29,pitch*.60)
			var tall := 1.51 if storey==floors-1 else 1.85
			if storey==1 and parade:
				tall = 2.02
			_window(city,x,y,face,window,tall,stone,style if parade else Style.PLAIN,
					wall,storey==1)
		if parade and style == Style.BRICK and (not entrance or bay!=door_bay):
			city._piece("iron",Vector3(x,.31,face+.12),Vector3(minf(.82,pitch*.46),.25,.04),
					false,Vector3.ZERO,"box",68)
	if parade:
		city._piece("iron",Vector3(-length*.5+.10,top*.49,face+.12),Vector3(.075,top*.98,.075),
				false,Vector3.ZERO,"box",85)
		if sign_title != "":
			# Signs sit over the side bays, not across the entrance/porch.
			var sign_x := -length*.25 if door_x >= 0 else length*.25
			city._sign(sign_title,Vector3(sign_x,3.37,face+.22),minf(6.0,length*.34))


func _door(city,x: float,face: float,width: float,stone: String,arched: bool) -> void:
	var door_half := width*.5
	city._piece("boards",Vector3(x,DOOR_HEIGHT*.5,face+.082),Vector3(width,DOOR_HEIGHT,.15),
			false,Vector3.ZERO,"box",110)
	city._piece("iron",Vector3(x,DOOR_HEIGHT*.5,face+.169),Vector3(.043,DOOR_HEIGHT,.045),
			false,Vector3.ZERO,"box",75)
	for side in [-1,1]:
		city._piece(stone,Vector3(x+side*(door_half+.082),DOOR_HEIGHT*.5,face+.072),
				Vector3(.14,DOOR_HEIGHT,.20),false,Vector3.ZERO,"box",95)
	if arched:
		_head(city,x,DOOR_HEIGHT+.035,face,width+.31,.22,stone)
	else:
		city._piece(stone,Vector3(x,DOOR_HEIGHT+.08,face+.082),Vector3(width+.31,.14,.24),
				false,Vector3.ZERO,"box",95)


func _window(city,x: float,y: float,face: float,width: float,height: float,stone: String,
		style: Style,wall: String,piano_nobile: bool) -> void:
	# The thin glass retains the normal scheduled-window material; the
	# mouldings and sill occupy only the perimeter outside the glass.
	city._piece("panes",Vector3(x,y,face+.058),Vector3(width,height,.10),
			false,Vector3.ZERO,"box",163)
	var curved := style==Style.BRICK or (style==Style.ECLECTIC and piano_nobile)
	city._piece(stone,Vector3(x,y,face+.068),Vector3(width,height,1),
			false,Vector3.ZERO,SURROUND if curved else FLAT_SURROUND,95)
	var cap := y+height*.5
	if style == Style.ECLECTIC and piano_nobile:
		_head(city,x,cap+.022,face,width+.34,.23,stone)
	elif style == Style.BRICK:
		_head(city,x,cap+.022,face,width+.28,.16,wall)
	city._piece("boards",Vector3(x,y,face+.119),Vector3(.047,height,.043),
			false,Vector3.ZERO,"box",75)
	city._piece("boards",Vector3(x,y+height*.20,face+.119),Vector3(width,.042,.043),
			false,Vector3.ZERO,"box",75)


func _head(city,x: float,cap: float,face: float,span: float,rise: float,mat: String) -> void:
	# All bevelled courses of a lintel share one mesh/instance.
	city._piece(mat,Vector3(x,cap+.07,face+.077),Vector3(span,rise,.21),
			false,Vector3.ZERO,LINTEL,95)

func _band(city,a: float,b: float,y: float,h: float,push: float,face: float,mat: String,reach: int) -> void:
	if b-a>.01:
		city._piece(mat,Vector3((a+b)*.5,y,face+.035),Vector3(b-a,h,push),
				false,Vector3.ZERO,"box",reach)


func _box_into(st: SurfaceTool, unit: BoxMesh, pos: Vector3, size: Vector3, angle := 0.0) -> void:
	st.append_from(unit,0,Transform3D(Basis(Vector3.BACK,angle).scaled_local(size),pos))


func _surround(unit: BoxMesh, flat: bool) -> ArrayMesh:
	# The opening rectangle in this shared mesh is [-.5,.5] on both axes.
	# Merge its jambs, projecting sill and (for plain windows) lintel.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in [-1,1]:
		_box_into(st,unit,Vector3(side*.547,0,0),Vector3(.09,1,.15))
	_box_into(st,unit,Vector3(0,-.542,0),Vector3(1.18,.08,.23))
	if flat:
		_box_into(st,unit,Vector3(0,.542,0),Vector3(1.16,.08,.21))
	return st.commit()


func _lintel(unit: BoxMesh) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 5:
		var a := i/5.0
		var b := (i+1)/5.0
		var p := Vector2(a-.5,sin(PI*a))
		var q := Vector2(b-.5,sin(PI*b))
		var c := (p+q)*.5
		_box_into(st,unit,Vector3(c.x,c.y+.23,0),Vector3(p.distance_to(q)+.025,.42,1),(q-p).angle())
	return st.commit()


static func prepare_roof(city) -> void:
	if not city.shapes.has(ROOF):
		city.shapes[ROOF] = StaticDepth.architectural_part(_hip())


static func _hip() -> ArrayMesh:
	# Four joined slopes, rather than two floating roof boards over a flat
	# slab. Shapes are shared across islands and scaled in sector batches.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nw := Vector3(-.5,0,-.5)
	var ne := Vector3(.5,0,-.5)
	var se := Vector3(.5,0,.5)
	var sw := Vector3(-.5,0,.5)
	var west := Vector3(-.30,1,0)
	var east := Vector3(.30,1,0)
	for tri in [[sw,se,east],[sw,east,west],[ne,nw,west],[ne,west,east],[nw,sw,west],[se,ne,east]]:
		var a: Vector3 = tri[0]
		var b: Vector3 = tri[1]
		var c: Vector3 = tri[2]
		var n := (b-a).cross(c-a).normalized()
		for p: Vector3 in [a,c,b]:
			st.set_normal(n)
			st.add_vertex(p)
	return st.commit()
