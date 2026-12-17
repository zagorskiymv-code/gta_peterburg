extends RefCounted

## The two stone shipbuilding sheds visible on the 1897 city plan. The
## glazing encloses the sheds; the bridge, gate and workyard are walkable.
const Finish = preload("res://scripts/world/district_surfaces.gd")
const REACH := 325
var city


func build(host) -> void:
	city = host
	city.finishes.yard_brick = Finish.brick(Color("966047"))
	city.finishes.yard_pale = Finish.make(Color("b99c76"), Finish.Finish.PLASTER)
	city.finishes.yard_metal = Finish.make(Color("505a56"), Finish.Finish.SHEET_METAL)
	city.finishes.yard_shade = Finish.make(Color("282d2a"), Finish.Finish.WOOD)
	city.shapes.yard_glazed_head = _arch_skin(false)
	city.shapes.yard_spandrel = _arch_skin(true)
	for lot: Array in city.survey.admiralty_works:
		match lot[5]:
			"1838", "1893":
				_hall(lot,lot[5] == "1893")
			"office":
				_office(lot)
			"store":
				city.island_landmarks.build_brick_hall(lot,false)
	_gate(city.survey.admiralty_gate)
	city.frame = Transform3D.IDENTITY


func _block(material: String, p: Vector3, size: Vector3, collision := false, reach := REACH) -> void:
	city._piece(material,p,size,collision,Vector3.ZERO,"box",reach)


func _hall(lot: Array, large: bool) -> void:
	var w: float = lot[2]
	var d: float = lot[3]
	var h := 9.18 if large else 7.12
	var tint := "yard_brick" if large else "yard_pale"
	city._site(lot[0],lot[1],lot[4])
	var base: Transform3D = city.frame
	city.footprints.append(base.scaled_local(Vector3(w,1,d)))
	# Recess the solid inner envelope behind the glazed ends. The outer
	# walls at ground level enforce the footprint printed on the map.
	_block("yard_shade",Vector3.UP*(h*.5-.05),Vector3(w-.38,h+.1,d-.47),true)
	for i in 2:
		city.frame = base.rotated_local(Vector3.UP,i*PI)
		_glazed_end(w,d*.5,h,tint,large)
		city.frame = city.frame.rotated_local(Vector3.UP,PI*.5)
		_long_wall(d,w*.5,h,tint,large)
	city.frame = base
	var pitch := 2.64 if large else 1.64
	city._piece("yard_metal",Vector3.UP*h,Vector3(w+.24,pitch,d+.23),false,Vector3.ZERO,"gable",REACH)
	if large:
		# The north end still has the triangular gable, and Dutkin's 1898
		# upper-light monitor is low on the ridge, not a modern addition.
		_block("yard_metal",Vector3(0,h+pitch-.19,0),Vector3(1.48,.65,d*.64))
		for side in [-1,1]:
			_block("panes",Vector3(side*.728,h+pitch+.19,0),Vector3(.026,.38,d*.62))
			for j in 8:
				_block("iron",Vector3(side*.749,h+pitch+.19,d*.62*(float(j)/7.-.5)),Vector3(.039,.44,.091),false,118)
		city._piece("yard_metal",Vector3.UP*(h+pitch+.4),Vector3(1.68,.37,d*.66),false,Vector3.ZERO,"gable",REACH)
	else:
		# Square glazed sheets instead of the large later roof monitor.
		var incline := atan2(pitch,w*.5)
		for side in [-1,1]:
			for j in [-1,0,1]:
				city._piece("panes",Vector3(side*w*.237,h+pitch*.548,j*d*.244),
						Vector3(.91,.093,1.26),false,Vector3(0,0,-side*incline),"box",169)


func _long_wall(length: float, z: float, h: float, tint: String, large: bool) -> void:
	_block(tint,Vector3(0,h*.5-.07,z-.18),Vector3(length,h+.14,.36),true)
	_block("stone",Vector3(0,.27,z+.006),Vector3(length,.54,.16))
	_block("brick",Vector3(0,h-.15,z+.021),Vector3(length+.09,.26,.25))
	var bays := 6 if large else 5
	var pitch := length/bays
	var courses := 4 if large else 2
	for j in range(1,bays):
		var place := (float(j)-bays*.5)*pitch
		_block(tint,Vector3(place,h*.469,z+.06),Vector3(.34 if large else .24,h*.89,.41),false,254)
		_block("stone",Vector3(place,.61,z+.064),Vector3(.49,.21,.46),false,173)
	for j in bays:
		var u := (float(j)+.5-bays*.5)*pitch
		for i in courses:
			var y := (float(i)+(.78 if large else .69))/(courses+.58)*h
			var height := h*(.128 if large else .202)
			city.frame = city.frame.translated_local(Vector3(0,0,z)).rotated_local(Vector3.UP,PI)
			city.island_landmarks._window(-u,y,minf(1.65,pitch*.68),height,i == courses-1,true)
			city.frame = city.frame.rotated_local(Vector3.UP,-PI).translated_local(Vector3(0,0,-z))


func _glazed_end(w: float, z: float, h: float, tint: String, large: bool) -> void:
	var glazing := w * (.79 if large else .76)
	var sill := .67
	var spring := h * .62
	var rise := h * .276
	var side_width := (w-glazing)*.5
	for side in [-1,1]:
		_block(tint,Vector3(side*(glazing*.5+side_width*.5),h*.5-.06,z-.18),
				Vector3(side_width+.015,h+.12,.36),true)
		_block("trim",Vector3(side*glazing*.503,(sill+spring)*.5,z+.053),
				Vector3(.19,spring-sill,.235))
	_block("stone",Vector3(0,sill*.5,z-.138),Vector3(w,sill,.30),true)
	_block(tint,Vector3(0,(h+spring+rise)*.5,z-.178),Vector3(glazing,h-spring-rise,.36))
	_block("trim",Vector3(0,h-.035,z+.03),Vector3(w+.13,.276,.19))
	city._piece(tint,Vector3(0,spring,z+.011),Vector3(glazing,rise,1),
			false,Vector3.ZERO,"yard_spandrel",REACH)
	city._piece("panes",Vector3(0,spring,z-.018),Vector3(glazing,rise,1),
			false,Vector3.ZERO,"yard_glazed_head",205)
	_block("panes",Vector3(0,(sill+spring)*.5,z-.048),Vector3(glazing,spring-sill,.061),false,205)
	for j in range(1,8):
		var t := float(j)/4.-1.
		var upper := spring+rise*sqrt(1.-t*t)
		_block("quay_sash",Vector3(t*glazing*.5,(upper+sill)*.5,z+.009),
				Vector3(.069,upper-sill,.113),false,213)
	for j in 4:
		var level := lerpf(sill,spring,float(j+1)/4.)
		_block("quay_sash",Vector3(0,level,z+.021),Vector3(glazing,.071,.122),false,181)
	var last := Vector3(glazing*.5,spring,z+.047)
	for i in range(1,21):
		var a := PI*i/20.
		var p := Vector3(cos(a)*glazing*.5,spring+sin(a)*rise,z+.047)
		var d := p-last
		city._piece("trim",(p+last)*.5,Vector3(d.length()+.017,.18,.23),false,
				Vector3(0,0,atan2(d.y,d.x)),"box",245)
		last = p


# Two complementary skins share exactly the same sampled boundary. No
# oversized decals, projecting arch blocks or holes above the glazing.
func _arch_skin(wall: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 20:
		var a := i*PI/20.
		var b := (i+1)*PI/20.
		var right := Vector2(cos(a)*.5,sin(a))
		var left := Vector2(cos(b)*.5,sin(b))
		var top := 1. if wall else 0.
		var points := [
			Vector2(left.x,top), left, right, right, Vector2(right.x,top), Vector2(left.x,top)
		]
		if wall:
			points.reverse()
		for q: Vector2 in points:
			st.set_normal(Vector3.BACK)
			st.set_uv(q)
			st.add_vertex(Vector3(q.x,q.y,0))
	st.index()
	return st.commit()


func _office(lot: Array) -> void:
	var wing := [lot[0],lot[1],lot[2],lot[3],lot[4],2]
	city._house(wing,"cream")
	city._site(lot[0],lot[1],lot[4])
	_block("yard_pale",Vector3(0,7.44,0),Vector3(2.4,3.8,2.4))
	for y in [6.82,8.48,9.3]:
		_block("trim",Vector3.UP*y,Vector3(2.58,.17,2.58))
	city._piece("yard_metal",Vector3.UP*9.39,Vector3(2.67,1.26,2.67),false,Vector3.ZERO,"stack",REACH)
	for side in [-1,1]:
		city._piece("stone",Vector3(0,8.75,side*1.234),Vector3(.99,.068,.99),false,
				Vector3(PI*.5,0,0),"tube",187)
		city._piece("yard_shade",Vector3(0,8.75,side*1.278),Vector3(.832,.042,.832),false,
				Vector3(PI*.5,0,0),"tube",146)
		for i in 12:
			var a := TAU*i/12.
			_block("trim",Vector3(sin(a)*.341,8.75+cos(a)*.341,side*1.306),Vector3(.034,.039,.025),false,78)
		city._piece("gold",Vector3(.088,8.81,side*1.333),Vector3(.035,.257,.027),false,
				Vector3(0,0,-.8),"box",123)
		_block("gold",Vector3(0,8.887,side*1.341),Vector3(.035,.272,.032),false,123)


func _gate(mark: Array) -> void:
	city._site(mark[0],mark[1],mark[2])
	for side in [-1,1]:
		var z: float = side*5.1
		_block("stone",Vector3(0,.32,z),Vector3(1.03,.64,1.03),true)
		_block("yard_brick",Vector3(0,1.64,z),Vector3(.84,2.63,.88),true)
		_block("trim",Vector3(0,2.93,z),Vector3(1.08,.24,1.12))
		city._piece("stone",Vector3(0,3.04,z),Vector3(.87,.64,.91),false,Vector3.ZERO,"stack",201)
		# Open leaves folded back alongside the piers, not across the deck.
		for height in [.29,1.89]:
			_block("iron",Vector3(1.39,height,z),Vector3(2.9,.083,.086),true)
		for j in 13:
			_block("iron",Vector3(.29+j*.204,1.08,z),Vector3(.048,1.8,.051),false,104)
	city._sign("НОВОЕ АДМИРАЛТЕЙСТВО",Vector3(-.72,2.35,5.1),2.95,-PI*.5)
