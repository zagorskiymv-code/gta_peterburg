extends "res://scripts/world/east_birmingham.gd"

const GasFixture = preload("res://scripts/world/gas_fixture_render.gd")
const Foliage = preload("res://scripts/world/birmenburg_foliage.gd")
const ROAD = preload("res://materials/birmenburg_road.gdshader")
const LENGTH := 320
const TURN := 154
const NORTH_EDGE := -87
const SOUTH_EDGE := 105
const STRIPS := [-60,-48,-40,-34,-30,-26,-22,-18,-16,-14,-12,-10,-8,-7,-6,-5,-4,-3,-1.25,-.85,-.45,0,.45,.85,1.25,3,4,5,6,7,8,10,12,14,16,18,22,26,30,34,40,48,60]


func _ready() -> void:
	rng.seed = 1877
	_begin_compound()
	_palette()
	_paint("bark","boards","9b9686",1.3)
	finishes["far_bark"] = finishes["bark"]
	_paint("white","lime","ece8df",1.1)
	_paint("hay","lime","e1b54d",1.4)
	_paint("moss","soil","a8f294",1.1)
	_paint("shutter","boards","83b3bc")
	Foliage.new().populate(shapes,finishes)
	_terrain()
	_village()
	_woodland()
	_fields()
	_portal()
	_post_road()
	_flush()


static func bend(x: float) -> float:
	return 21.0*smoothstep(116,187,x) - 39.0*smoothstep(187,257,x) + 18.0*smoothstep(257,312,x)


static func boundary(x: float) -> float:
	return 5.2 + 28.0*smoothstep(0,20,x) - 22.0*smoothstep(116,175,x) - 6.1*smoothstep(295,320,x)


static func country_grade(x: float, z: float) -> float:
	if x >= 585:
		var old := town_grade(minf(244,x-521),clampf(z+27,-90,90))
		var apron := maxf(smoothstep(765,771,x),smoothstep(90,110,absf(z+27)))
		return lerpf(old,2.85,apron)
	var bank := smoothstep(528,585,x)
	var rise := 3.8 + 1.65*sin(x*.034) + 1.3*cos(z*.043) + 1.25*sin(x*.025+z*.035)
	var edge := smoothstep(265,340,x) * (1.0-smoothstep(475,551,x))
	var plateau := lerpf(town_grade(64,clampf(z+27,-90,90)),2.85,smoothstep(90,110,absf(z+27)))
	var ground := lerpf(.006 + edge*rise,plateau,bank)
	var brook := smoothstep(44,78,z) * (1.0-smoothstep(10,36,absf(x-504)))
	return lerpf(ground,2.85,brook)


func _height(x: float, z: float) -> float:
	var d := absf(z-bend(x))
	var fade := smoothstep(0,48,x)*(1.0-smoothstep(272,320,x))
	var grade := 1.53 + .75*sin(x*.047) + 1.05*smoothstep(133,231,x)
	# Beyond the village, climb through the woods, descend into a hollow,
	# then crest again before the level portal. Props sample this same grade.
	grade += 4.8 * (smoothstep(134, 187, x) - smoothstep(187, 235, x))
	grade += 2.3 * (smoothstep(235, 271, x) - smoothstep(271, 309, x))
	var rut := 1.0-smoothstep(.02,.4,absf(d-.85))
	var ditch := 1.0-smoothstep(0,1.6,absf(d-6))
	var roll := (.38*sin(x*.083+z*.16)+.31*cos(z*.31)+.17*sin(x*.44+z*.18))
	var field := smoothstep(5,14,d)
	var bank := smoothstep(boundary(x)-2,boundary(x)+7,d)
	var rise := 3.2 + 2.2*sin(x*.18+z*.06) + 6.5*smoothstep(275,320,x)
	var roadside := .006 + fade*(grade-.043*rut-.42*ditch+field*roll)
	var terrain := country_grade(x+201,z-27)
	var junction := 1.0-smoothstep(4,17,absf(x-TURN))
	var ridge := bank*rise*smoothstep(2,27,x)*(1.0-junction)
	var slope := lerpf(roadside+ridge,terrain,smoothstep(27,56,d))
	# Run the side road down both slopes without a drainage ditch across it.
	var crossing := lerpf(.006+fade*grade,terrain,smoothstep(3,53,d))
	return lerpf(slope,crossing,junction)


func _road_material() -> ShaderMaterial:
	var road := ShaderMaterial.new()
	road.shader = ROAD
	road.set_shader_parameter("soil",preload("res://resources/birmingham/soil.jpg"))
	road.set_shader_parameter("stone",preload("res://resources/birmingham/setts.jpg"))
	road.set_shader_parameter("soil_detail",preload("res://resources/birmingham/soil_pbr.png"))
	road.set_shader_parameter("stone_detail",preload("res://resources/birmingham/setts_pbr.png"))
	return road


func _terrain() -> void:
	var road := _road_material()
	road.set_shader_parameter("turn",float(TURN))
	# Separate supports let tyre grip and footsteps follow the rendered surface.
	var dirt := StaticBody3D.new()
	dirt.name = "TractDirt"
	dirt.set_meta(&"road_surface",preload("res://scripts/vehicles/vehicle_surface.gd").Kind.DIRT)
	add_child(dirt)
	_strip(road,solid,0,42)
	_strip(road,dirt,42,310)
	_strip(road,solid,310,LENGTH)
	_banks()


func _strip(road: Material, support: StaticBody3D, first: int, last: int) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(road)
	# The outer rows terminate exactly on the adjoining pasture edges.
	var rows := 14
	var count := STRIPS.size()+rows*2
	for x in range(first,last+1,2):
		for j in count:
			var offset: float
			if j < rows:
				offset = lerpf(NORTH_EDGE-bend(x), -60, float(j)/rows)
			elif j >= count-rows:
				offset = lerpf(60, SOUTH_EDGE-bend(x), float(j-count+rows+1)/rows)
			else:
				offset = STRIPS[j-rows]
			st.set_uv(Vector2(x,offset))
			st.add_vertex(_point(x,bend(x)+offset))
			if x>first and j>0:
				var index := ((x-first)/2)*count+j
				for corner in [index-count-1,index-1,index,index-count-1,index,index-count]:
					st.add_index(corner)
	st.generate_normals()
	var land := MeshInstance3D.new()
	land.mesh = st.commit()
	land.name = "Tract"
	add_child(land)
	var collision := CollisionShape3D.new()
	collision.shape = land.mesh.create_trimesh_shape()
	support.add_child(collision)


func _banks() -> void:
	# Masonry returns at the city gate give way to open farm fences.
	for side in [-1,1]:
		frame = Transform3D.IDENTITY
		_piece("burnt",Vector3(-.5,1.08,side*5.36),Vector3(1.3,2.52,.72),true)
		for x in range(0,LENGTH,4):
			var a := Vector3(x,0,bend(x)+side*boundary(x))
			var b := Vector3(x+4,0,bend(x+4)+side*boundary(x+4))
			if x<20:
				frame = Transform3D.IDENTITY
				_piece("burnt",(a+b)*.5+Vector3.UP*1.13,Vector3(a.distance_to(b)+.3,2.7,.73),true,Vector3(0,-atan2(b.z-a.z,4),0))
			if x>=20 and x<144:
				_fence(a,b)
	frame = Transform3D.IDENTITY


func _fence(a: Vector3,b: Vector3) -> void:
	var delta := b-a
	var yaw := -atan2(delta.z,delta.x)
	var start := _point(a.x,a.z)
	var end := _point(b.x,b.z)
	frame = Transform3D(Basis(Vector3.UP,yaw),start)
	_piece("boards",Vector3(0,.61,0),Vector3(.17,1.78,.17))
	for h in [.45,1.09]:
		var tilt := atan2(end.y-start.y,delta.length())
		_piece("bark",Vector3(delta.length()*.5,h+(end.y-start.y)*.5,0),Vector3(start.distance_to(end)+.1,.15,.11),false,Vector3(0,0,tilt))
	if absf(a.z-bend(a.x))<28:
		_piece("boards",Vector3(delta.length()*.5,.37,0),Vector3(delta.length(),.27,.15),true)


func _village() -> void:
	_range(19,-12,16,10,3,0,false,"ПОЧТОВАЯ СТАНЦІЯ")
	_range(26,13,16,11,2,PI,false,"ПОСТОЯЛЫЙ ДВОРЪ")
	_range(41,-12,12,9,2,0)
	for side in [-1,1]:
		for x in range(2,42,4):
			_site(x,side*5.25)
			_piece("flags",Vector3(0,-.13,0),Vector3(4,.44,1.55),true,Vector3(0,0,atan((_height(x+2,0)-_height(x-2,0))/4)))
		for x in [9,33]:
			var lamp := GasFixture.instantiate() as Node3D
			lamp.position = _point(x,side*5.25)+Vector3.UP*.1
			add_child(lamp)
	for plot in [[50,14],[69,-15],[99,16],[125,-16]]:
		var x: int = plot[0]
		var side := signi(plot[1])
		_cottage(x,plot[1],side,false)
		_cottage(x+9,side*23,side,true)
		for j in range(-2,3):
			_site(x+j*.92,side*23)
			_piece("soil",Vector3.ZERO,Vector3(.68,.34,5.6),false,Vector3.ZERO,"sack")
			for k in 6:
				_piece("leaves",Vector3(0,.11,k*.83-2.2),Vector3.ONE*.37,false,Vector3.ZERO,"bush",55)
		for j in range(-8,8,4):
			if j==(-4 if side>0 else 0):
				continue
			_fence(Vector3(x+j,0,side*9),Vector3(x+j+4,0,side*9))
		for j in range(9,29,4):
			_fence(Vector3(x-8,0,side*j),Vector3(x-8,0,side*(j+4)))
		# Planked crossings over the drainage ditch.
		var crossing := x-side*2.35
		var center := bend(crossing)
		_site(crossing,center+side*6)
		var rise := _height(crossing,center+side*4.5)-frame.origin.y
		for i in 11:
			_piece("boards",Vector3(0,rise+.016,i*.28-1.4),Vector3(2.4,.11,.265),true)
	for p in [Vector2(88,-20),Vector2(92,-23),Vector2(73,18),Vector2(78,22),Vector2(119,19)]:
		_site(p.x,p.y)
		_piece("hay",Vector3(0,.57,0),Vector3(3.3,3.3,3.2),true,Vector3.ZERO,"sack")
		_piece("boards",Vector3(0,1.2,0),Vector3(.1,3.35,.1))
		for j in 24:
			var angle := j*TAU/24
			var straw := Vector3(sin(angle)*1.13,.91,cos(angle)*1.13)
			_piece("hay",straw,Vector3(.49,2.38,.49),false,Vector3(-.43,angle,0),"stack",60)
	_crates(39,10)
	_cart(52,-10)
	for side in [-1,1]:
		_site(TURN+5,bend(TURN)+side*6,-PI/2)
		_piece("boards",Vector3.UP*1.25,Vector3(.2,3,.2),true)
		_sign("ВЪ ЛИПКИ" if side<0 else "ВЪ ГОРКИ",Vector3(0,2.36,.16),3.7)
	for x in [7,79,148]:
		_site(x,bend(x)+4.65,-PI/2)
		_piece("boards",Vector3(0,1.24,0),Vector3(.19,2.87,.19),true)
		_sign("ПЕТЕРБУРГЪ",Vector3(0,2.32,-.19),3.7,PI)


func _fields() -> void:
	for corner: Vector2 in [Vector2(66,10),Vector2(85,-17),Vector2(109,10)]:
		for row in 11:
			for j in 21:
				var x := corner.x+j*.74+rng.randf_range(-.13,.13)
				var z := corner.y+row*.65
				_site(x,z,rng.randf()*TAU)
				_piece("leaves",Vector3.DOWN*.08,Vector3(1.05,rng.randf_range(.85,1.3),1.05),false,Vector3.ZERO,"rye",83)
	for side: int in [-1,1]:
		for j in 105:
			var x := rng.randf_range(148,307)
			if absf(x-TURN)<5:
				continue
			var z := bend(x)+side*rng.randf_range(4.1,7.3)
			_site(x,z,rng.randf()*TAU)
			_piece("moss" if j%3 else "stone",Vector3.DOWN*.1,Vector3(1,.52,.76)*rng.randf_range(.42,1.23),false,Vector3.ZERO,"sack",58)


func _cottage(x: float,z: float,side: int,barn: bool) -> void:
	_site(x,z,0 if side<0 else PI)
	var width := 6.0 if barn else 9.0
	var depth := 5.0 if barn else 7.0
	var face := depth*.5
	footprints.append(frame.scaled_local(Vector3(width,1,depth)))
	_piece("stone",Vector3(0,-.25,0),Vector3(width+.12,1.4,depth+.12),true)
	_piece("boards",Vector3(0,1.62,0),Vector3(width,3.05,depth),true)
	for s in [-1,1]:
		for j in 13:
			var h := .44+j*.217
			_piece("bark",Vector3(0,h,s*face),Vector3(.245,width+.47,.245),false,Vector3(0,0,PI/2),"tube",95)
			_piece("boards",Vector3(s*width*.5,h,0),Vector3(.245,depth+.47,.245),false,Vector3(PI/2,0,0),"tube",95)
		_piece("boards" if barn else "slate",Vector3(0,4.14,s*face*.5),Vector3(width+1,.2,sqrt(face*face+4)+.94),false,Vector3(s*atan2(2,face),0,0))
		for j in 11:
			_piece("boards",Vector3(s*(width*.5-.07),3.17+j*.18,0),Vector3(.18,.19,depth*(1-j/11.0)))
		_piece("white",Vector3(0,3.06,face*s),Vector3(width+.63,.13,.31))
	_piece("boards",Vector3(0,5.16,0),Vector3(width+1.1,.19,.22))
	if barn:
		_piece("green",Vector3(0,1.43,face+.15),Vector3(3.7,2.75,.2))
		for s in [-1,1]:
			_piece("boards",Vector3(.9*s,1.43,face+.29),Vector3(.13,3.08,.14),false,Vector3(0,0,s*.57))
		return
	_piece("brick",Vector3(-2,4.89,-.89),Vector3(.73,2.65,.71))
	_piece("stone",Vector3(-2,6.23,-.89),Vector3(.94,.19,.91))
	for u in [-3.1,-.98,1.08]:
		_window(Vector3(u,1.77,face+.15),false,false)
		for s in [-1,1]:
			_piece("shutter",Vector3(u+s*.84,1.78,face+.21),Vector3(.34,1.87,.12))
			_piece("white",Vector3(u,1.77+s*.98,face+.29),Vector3(1.86,.13,.14))
	_piece("green",Vector3(3,1.53,face+.15),Vector3(1.31,2.45,.21))
	for i in 3:
		_piece("boards",Vector3(3,-.13,face+.4+i*.35),Vector3(1.76,1.04-i*.24,.37),true)
	_piece("slate",Vector3(3,2.83,face+.83),Vector3(2.26,.15,1.74),false,Vector3(.16,0,0))

func _solid_tree(x: float,z: float) -> bool:
	# Other districts also reuse this tree builder outside the tract.
	if x>=0 and x<=LENGTH and z>=NORTH_EDGE and z<=SOUTH_EDGE:
		return true
	return absf(z-bend(x)) < boundary(x)+.5


func _tree(x: float, z: float, birch: bool, far: bool, reach := 116) -> void:
	var size := rng.randf_range(.67,1.31)
	var pine := rng.randf()<.38
	var h := (10.0 if birch else (20.0 if pine else 14.0))*size
	_site(x,z,rng.randf()*TAU)
	var bark := "white" if birch else "bark"
	var radius := (.14 if birch else .23)*size
	var solid_trunk := _solid_tree(x,z)
	_piece("far_bark" if far else bark,Vector3.UP*(h*.44-.4),Vector3(radius*2,h*.88+1.4,radius*2),solid_trunk,Vector3.ZERO,"stack",230 if far else maxi(145,reach))
	if far:
		_piece("distant",Vector3.UP*h*.36,Vector3(size*1.35,h*.07,size*1.35),false,Vector3.ZERO,"silhouette",230)
		return
	if birch:
		_piece("leaves",Vector3.UP*h*.53,Vector3.ONE*size,false,Vector3.ZERO,"birch",reach)
		for j in 9:
			var a := j*2.4
			var branch := Vector3(.94*sin(a),.77,.94*cos(a))*size
			_piece("bark",Vector3.UP*(h*(.41+j*.045))+branch,Vector3(.094,2.55*size,.094),false,Vector3(.88,a,0),"stack",77)
			var scar := Vector3(.095*sin(a),.46+j*.61,.095*cos(a))*size
			_piece("bark",scar,Vector3(radius*1.54,.08,radius*.79),false,Vector3(.16,a,.1),"sack",52)
	else:
		var length := h*(.54 if pine else .81)
		_piece("needles",Vector3.UP*(h-length),Vector3(size*1.21,length*.105,size*1.21),false,Vector3.ZERO,"pine" if pine else "spruce",141)
		for j in 5:
			var a := j*1.26
			var root := Vector3(sin(a),0,cos(a))*.46
			_piece("bark",root,Vector3(.22,1.37,.21),false,Vector3(1.97,a,0),"stack",47)


func _woodland() -> void:
	for side: int in [-1,1]:
		for i in 840:
			var x := rng.randf_range(8,319)
			var edge := boundary(x)
			var limit := SOUTH_EDGE if side > 0 else NORTH_EDGE
			var d := rng.randf_range(edge+1,absf(limit-bend(x))-2)
			if absf(x-TURN)<5 or (x>307 and d<14):
				continue
			_tree(x,bend(x)+side*d,false,true)
		for i in 138:
			var x := rng.randf_range(138,318)
			if absf(x-TURN)<6:
				continue
			var d := rng.randf_range(9 if x>292 else 7.5,23)
			_tree(x,bend(x)+side*d,rng.randf()<.14,false)
		for x in [36,57,79,91,112,135,143]:
			_tree(x,bend(x)+side*rng.randf_range(7.4,8.7),true,false)
		for i in 370:
			var x := rng.randf_range(15,319)
			if absf(x-TURN)<5:
				continue
			var d := boundary(x)+rng.randf_range(-1.55,1.8)
			_site(x,bend(x)+side*d,rng.randf()*PI)
			_piece("leaves",Vector3.DOWN*.3,Vector3.ONE*rng.randf_range(1.25,2.4),false,Vector3.ZERO,"bush",91)
		for i in 1900:
			var x := rng.randf_range(36,317)
			var d := rng.randf_range(4.05,9.86) if i%2 else rng.randf_range(5,29)
			if absf(x-TURN)<4:
				continue
			var fern := x>145 and d>6 and i%3==0
			_site(x,bend(x)+d*side,rng.randf()*PI)
			_piece("leaves",Vector3.DOWN*.065,Vector3.ONE*rng.randf_range(.65,1.7),false,Vector3.ZERO,"fern" if fern else "grass",55)
		for x in range(166,303,9):
			var z := bend(x)+side*(boundary(x)-.67)
			_site(x,z,-atan2(bend(x+2)-bend(x-2),4))
			_piece("bark",Vector3.UP*.43,Vector3(.59,6.8,.59),true,Vector3(0,0,1.48),"tube",95)
			for i in 6:
				_piece("moss",Vector3(i-.3*8,.61,.17),Vector3(1.4,.74,.98),false,Vector3.ZERO,"sack",63)


func _portal() -> void:
	for side: int in [-1,1]:
		for j in 7:
			var x := 319.5-j
			var z := side*(5.79+j*.56)
			frame = Transform3D(Basis.IDENTITY,Vector3(x,0,z))
			_piece("ash",Vector3(0,1.96-j*.23,0),Vector3(1.66,6.35-j*.55,1.64),true)
			_piece("stone",Vector3(0,5.17-j*.51,0),Vector3(1.79,.24,1.79))
			_piece("moss",Vector3(0,5.32-j*.51,0),Vector3(1.81,.32,1.88),false,Vector3.ZERO,"sack")
		for i in 19:
			frame = Transform3D.IDENTITY
			var z := side*rng.randf_range(5.2,10.8)
			var length := rng.randf_range(.3,2.3)
			_piece("moss",Vector3(319.98,9.45-length*.5,z),Vector3(.09,length,.22),false,Vector3.ZERO,"sack")
			_piece("leaves",Vector3(321,9.38,z),Vector3.ONE*rng.randf_range(.65,1.52),false,Vector3.ZERO,"bush",87)
		for i in 14:
			var x := rng.randf_range(324,370)
			var z := side*rng.randf_range(2,12)
			frame = Transform3D(Basis(Vector3.UP,rng.randf()*TAU),Vector3(x,9.48,z))
			_piece("needles",Vector3.UP*2,Vector3(1.07,.87,1.07),false,Vector3.ZERO,"spruce",117)
			_piece("bark",Vector3.UP*2.5,Vector3(.31,5.8,.31),false,Vector3.ZERO,"tube",117)


func _post_road() -> void:
	# Leave the carriageway and the post station doors clear.
	for side in [-1,1]:
		for x in [4,8,36,47]:
			if side < 0 and x >= 36:
				continue
			_tree(x,side*8.5,true,false)
		for x in range(8,41,3):
			_site(x,side*6.45)
			_piece("stone",Vector3.UP*.3,Vector3(.32,.89,.32),true,Vector3.ZERO,"tube")
		for x in range(21,123,6):
			_site(x,side*30)
			_piece("leaves",Vector3.DOWN*.1,Vector3(2.4,1.8,2.4),false,Vector3.ZERO,"bush",98)
	_site(44,6.6,-PI/2)
	_piece("boards",Vector3.UP*1.35,Vector3(.18,3,.18),true)
	_sign("БИРМЕНБУРГЪ",Vector3(0,2.42,.14),4)
