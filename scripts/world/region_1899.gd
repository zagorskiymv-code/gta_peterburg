extends "res://scripts/world/birmenburg_approach.gd"

const Death = preload("res://scripts/world/water_death_zone.gd")
const Surface = preload("res://scripts/vehicles/vehicle_surface.gd")
const Court = preload("res://scripts/world/perimeter_court.gd")
const Plan = preload("res://scripts/ui/district_map_plan.gd")
const Agent = preload("res://scripts/systems/traffic_agent.gd")
const Carriage = preload("res://scripts/vehicles/horse_carriage.gd")
const Audio = preload("res://scripts/audio/audio_manager.gd")
const FIELDS := [Vector2(286,-199),Vector2(415,-277),Vector2(280,192),Vector2(452,212),
	Vector2(270,-171), Vector2(394,-144), Vector2(452,-196),
	Vector2(258,94), Vector2(395,102), Vector2(457,116), Vector2(526,185)]
const NORTH := [Vector2(202,-251.4),Vector2(282,-251.4),Vector2(370,-211),
	Vector2(436,-224),Vector2(511,-164),Vector2(558,-151),Vector2(568,-71),Vector2(585,-71)]
const SOUTH := [Vector2(71,90),Vector2(71,184),Vector2(160,184),Vector2(244,161),
	Vector2(320,173),Vector2(401,148),Vector2(465,165),Vector2(490,137),Vector2(518,137),Vector2(546,107),Vector2(607,107),Vector2(607,63)]
const RAIL := [Vector2(588,-136),Vector2(773,-136),Vector2(834,-136),Vector2(923,-136)]
const BOUNDS := Rect2(-267,-310,1230,630)
const CROSSROAD := 201 + TURN
const PARISHES := [Vector2(CROSSROAD,-152), Vector2(CROSSROAD,115)]
const PLACES := {
	"Берёзовка":Vector2(CROSSROAD,-152), "Сосновка":Vector2(CROSSROAD,115),
	"Балтийский вокзал":Vector2(108,271), "Варшавский вокзал":Vector2(194,272),
	"Обводный канал":Vector2(148,230), "Липки":Vector2(366,-242),
	"Горки":Vector2(433,187), "Мельница":Vector2(324,-192), "Заводская пристань":Vector2(775,-51),
	"Товарная станция":Vector2(870,-149), "Рабочая слобода":Vector2(879,43),
	"Мартеновский цех":Vector2(689,-180), "Уездная управа":Vector2(137,160)}
var lane_material: ShaderMaterial
var groves := PackedVector2Array()
var water := ShaderMaterial.new()
var mill: Node3D
var furnace: Node3D
var _sound_elapsed := 0.0
var _plumes: Array[CPUParticles3D] = []


func _ready() -> void:
	rng.seed = 189912
	_begin_compound()
	_palette()
	for spec in [["bark","boards","9b9686"],["white","lime","ece8df"],["hay","lime","ddba73"],
			["moss","soil","87af76"],["shutter","boards","60918f"]]:
		_paint(spec[0],spec[1],spec[2])
	finishes["far_bark"] = finishes.bark
	Foliage.new().populate(shapes,finishes)
	_paint("fire","glass","ff6923",1.3,4.0)
	water.shader = preload("res://materials/canal_water.gdshader")
	water.set_shader_parameter("river_exposure",0.48)
	lane_material = _road_material()
	lane_material.set_shader_parameter("country_lane",true)
	_landscape()
	_petersburg()
	_country()
	_harbour()
	_foundry()
	_railway()
	_details()
	_parishes()
	_limits()
	_residents()
	_flush()
	for child in get_children():
		if child is CPUParticles3D:
			_plumes.append(child)
			child.emitting = false


func _height(x: float, z: float) -> float:
	var terrain := country_grade(x,z)
	if x >= 521 and x < 547 and absf(z+27) < 56:
		# Meet the end of the forest cutting at the tunnel, on both flanks.
		var grade := super._height(LENGTH,z+27)
		return lerpf(grade,terrain,smoothstep(521,547,x))
	return terrain


func _river(z: float) -> float:
	return 799.0 + 5.5*sin(z*.039) + 3.0*cos(z*.062)


func _surface(label: String, st: SurfaceTool, mat: Material, ink: int, collision := true) -> void:
	st.generate_normals()
	# Index after computing the original normals, so neither the grade
	# mesh's smooth shading nor the collision triangle order changes.
	st.index()
	var part := MeshInstance3D.new()
	part.name = label
	part.mesh = st.commit()
	if label in ["DistrictPlot","Pasture"]:
		part.mesh.set_meta(&"rectangular_road",true)
	part.material_override = mat
	part.set_meta(&"map_ink",ink)
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(part,true)
	if collision:
		var hit := CollisionShape3D.new()
		hit.shape = part.mesh.create_trimesh_shape()
		if label == "TractDirt":
			var dirt := StaticBody3D.new()
			dirt.set_meta(&"road_surface",Surface.Kind.DIRT)
			add_child(dirt)
			dirt.add_child(hit)
		else:
			solid.add_child(hit)


func _quad(st: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,d: Vector3) -> void:
	for p: Vector3 in [a,b,c,a,c,d]:
		st.set_uv(Vector2(p.x,p.z))
		st.add_vertex(p)


func _plot(x1: float,z1: float,x2: float,z2: float, rural := false) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Match the odd X coordinates of the approach strip along the common edge.
	var step := 2 if rural else 4
	var first := int(x1)
	if rural and first%2==0:
		first -= 1
	for column in range(first,int(x2),step):
		var x := maxf(column,x1)
		var right := minf(column+step,x2)
		for z in range(int(z1),int(z2),step):
			var bottom := minf(z+step,z2)
			_quad(st,_point(x,z),_point(right,z),_point(right,bottom),_point(x,bottom))
	_surface("Pasture" if rural else "DistrictPlot",st,finishes.moss if rural else finishes.soil,
			Plan.Ink.GARDEN if rural else Plan.Ink.LAND)


func _landscape() -> void:
	_plot(62,90,90,140)
	_plot(62,140,254,222)
	_plot(62,238,254,302)
	_plot(202,-290,270,-114)
	_plot(270,-290,521,-114,true)
	_plot(521,-234,585,-33,true)
	_plot(521,-21,585,78,true)
	_plot(202,78,254,140,true)
	_plot(254,78,500,242,true)
	_plot(508,78,585,242,true)
	var brook := MeshInstance3D.new()
	brook.mesh = PlaneMesh.new()
	brook.mesh.size = Vector2(8,164)
	brook.material_override = water
	brook.position = Vector3(504,1.58,160)
	add_child(brook)
	Death.add_at_surface(self,brook.position,brook.mesh.size)
	_beam(Vector3(500,1.7,78),Vector3(508,1.7,78),.4,2.33,"stone",true)
	for x in [500,508]:
		_beam(Vector3(x,1.7,78),Vector3(x,1.7,242),.34,2.33,"bark",true)
	_bridge(Vector3(497,2.96,137),Vector3(511,2.96,137),9,false)
	_bridge(Vector3(499,2.92,193),Vector3(509,2.92,193),3)
	_plot(585,-224,765,-117)
	_plot(585,63,765,154)
	# Curved quay faces and river share edge vertices. The old town ends at x=765.
	for kind in 3:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for z in range(-224,154,6):
			var left := _river(z)-19
			var right := _river(z+6)-19
			var a: float = [765,left,left+38][kind]
			var b: float = [left,left+38,946][kind]
			var c: float = [right,right+38,946][kind]
			var d: float = [765,right,right+38][kind]
			if kind == 1:
				_quad(st,Vector3(a,.45,z),Vector3(b,.45,z),Vector3(c,.45,z+6),Vector3(d,.45,z+6))
				Death.add_at_surface(self,Vector3((a+d)*.5+19,.45,z+3),Vector2(41,6.1))
				for side in [0,38]:
					_beam(Vector3(a+side,1.3,z),Vector3(d+side,1.3,z+6),.55,3.15,"stone",true)
					_beam(Vector3(a+side,2.84,z),Vector3(d+side,2.84,z+6),.81,.16,"flags")
			else:
				_quad(st,_point(a,z),_point(b,z),_point(c,z+6),_point(d,z+6))
		_surface("Izhora" if kind==1 else "Quays",st,water if kind==1 else finishes.setts,
				Plan.Ink.WATER if kind==1 else Plan.Ink.LAND,kind!=1)
	_channel(62,254,222,238)
	_road(NORTH,8,true)
	_road(SOUTH,8,true)
	_road([Vector2(359,-237),Vector2(359,-216)],4,true)
	_road([Vector2(CROSSROAD,-218),Vector2(CROSSROAD,-114)],6,true)
	_road([Vector2(CROSSROAD,78),Vector2(CROSSROAD,162)],6,true)


func _channel(x1: float,x2: float,z1: float,z2: float) -> void:
	var center := Vector3((x1+x2)*.5,-1.62,(z1+z2)*.5)
	var plane := PlaneMesh.new()
	plane.size = Vector2(x2-x1,z2-z1)
	var channel := MeshInstance3D.new()
	channel.mesh = plane
	channel.material_override = water
	channel.position = center
	add_child(channel)
	Death.add_at_surface(self,center,plane.size)
	for z in [z1,z2]:
		_beam(Vector3(x1,-1.25,z),Vector3(x2,-1.25,z),.58,2.65,"stone",true)


func _beam(a: Vector3,b: Vector3,width: float,height: float,mat: String,hit := false) -> void:
	frame = Transform3D(Basis.looking_at(b-a),(a+b)*.5)
	_piece(mat,Vector3.ZERO,Vector3(width,height,a.distance_to(b)+.03),hit)
	frame = Transform3D.IDENTITY


func _road(points: Array,width: float, country := false) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(1,points.size()):
		var a: Vector2 = points[i-1]
		var b: Vector2 = points[i]
		var dir := a.direction_to(b)
		var side := dir.orthogonal()*width*.5
		var steps := ceili(a.distance_to(b)/2)
		for j in steps:
			var start := a.lerp(b,float(j)/steps) - dir*(width*.49 if i>1 and j==0 else 0.0)
			var end := a.lerp(b,float(j+1)/steps) + dir*(width*.49 if i<points.size()-1 and j==steps-1 else 0.0)
			var p := start+side
			var q := end+side
			var r := end-side
			var s := start-side
			var lift := Vector3.UP*(.046 + i*.001)
			if country:
				# UVs follow the lane so wheel ruts turn with the road.
				for band in 4:
					var left := band*.25
					var right := left+.25
					var outer := p.lerp(s,left)
					var inner := q.lerp(r,right)
					for point: Vector2 in [outer,q.lerp(r,left),inner,outer,inner,p.lerp(s,right)]:
						var offset := (point-a).dot(side.normalized())
						st.set_uv(Vector2((point-a).dot(dir),offset*8.0/width))
						st.add_vertex(_point(point.x,point.y)+lift)
				continue
			_quad(st,_point(p.x,p.y)+lift,_point(q.x,q.y)+lift,_point(r.x,r.y)+lift,_point(s.x,s.y)+lift)
	_surface("TractDirt" if country else "Avenue",st,lane_material if country else finishes.setts,Plan.Ink.STREET)


func _bridge(a: Vector3,b: Vector3,width: float, truss := false) -> void:
	var length := a.distance_to(b)
	var pose := Transform3D(Basis.looking_at(b-a),(a+b)*.5)
	frame = pose
	_piece("boards" if width<6 or a.x==497 else "setts",Vector3.DOWN*.24,Vector3(width,.48,length),true)
	var deck := MeshInstance3D.new()
	deck.mesh = PlaneMesh.new()
	deck.mesh.size = Vector2(width,length)
	deck.transform = pose
	deck.visible = false
	deck.set_meta(&"map_ink",Plan.Ink.STREET)
	add_child(deck)
	for sign_side in [-1,1]:
		var x: float = sign_side*(width*.5-.18)
		var height := 3.4 if truss else 1.03
		_piece("iron",Vector3(x,.48,0),Vector3(.17,1.02,length),true)
		_piece("steel",Vector3(x,height,0),Vector3(.28,.2,length))
		var bays := ceili(length/3)
		var pitch := length/bays
		for i in bays:
			var z := -length*.5+i*pitch
			_piece("iron",Vector3(x,height*.5,z),Vector3(.18,height,.18))
			_piece("steel",Vector3(x,height*.5,z+pitch*.5),Vector3(.12,.16,Vector2(height,pitch).length()),
					false,Vector3(atan2(height,pitch)*(1 if i%2 else -1),0,0))
	frame = Transform3D.IDENTITY


func _petersburg() -> void:
	for x in [71,155,239]:
		_road([Vector2(x,144),Vector2(x,221)],9)
		_bridge(Vector3(x,.08,221),Vector3(x,.08,239),10)
		_road([Vector2(x,239),Vector2(x,294)],9)
	for z in [146,215,246,291]:
		_road([Vector2(65,z),Vector2(250,z)],8)
	_road([Vector2(212,-251),Vector2(254,-187),Vector2(254,-121)],8)
	var court := Court.new()
	for lot in [[96,163,32,28,2],[96,200,33,18,0],[132,201,30,17,0],[180,156,32,17,2],
			[218,154,24,12,2],[215,195,34,25,0],[177,199,21,21,1],[224,-270,30,23,2]]:
		court.build(self,"RentalCourt",Vector2(lot[0],lot[1]),Vector2(lot[2],lot[3]),&"rectangle",
				lot[4],rng.randi_range(2,4),Color(["bf9777","bba977","a4aaa2","c2b49d"][rng.randi()%4]),finishes.flags)
	_range(137,160,23,13,3,0,false,"УѢЗДНАЯ УПРАВА")
	_range(250,-269,16,19,3,0,false,"ПОЧТА")
	for x in [108,194]:
		_station(x,271,x==108)
	for x in range(82,237,16):
		for z in [176,219,251]:
			if abs(x-155)>6:
				_lamp(x,z)
	for i in 10:
		_tree(246+rng.randf_range(-6,4),-144+i*2.7,true,false)
	for x in [121,129,137,145]:
		_site(x,174)
		_piece("boards",Vector3(0,.52,0),Vector3(4,1,1.6),true)
		_piece("green",Vector3(0,2.45,0),Vector3(4.5,.18,2.2),false,Vector3(.17,0,0))
		for s in [-1,1]:
			_piece("boards",Vector3(s*1.9,1.2,0),Vector3(.12,2.5,.12))
		for j in 8:
			_piece("hay",Vector3(rng.randf_range(-1.7,1.7),1.1,rng.randf_range(-.5,.5)),Vector3(.33,.31,.31),false,Vector3.ZERO,"sack",55)
	frame = Transform3D.IDENTITY


func _lamp(x: float,z: float) -> void:
	var lamp := GasFixture.instantiate()
	lamp.position = _point(x,z)
	add_child(lamp)


func _station(x: float,z: float,baltic: bool) -> void:
	_range(x,z,42,18,2,PI,false,"БАЛТІЙСКІЙ ВОКЗАЛЪ" if baltic else "ВАРШАВСКІЙ ВОКЗАЛЪ")
	_site(x,z,PI)
	for side in [-1,1]:
		_piece("ochre",Vector3(18*side,5,0),Vector3(6,11,19),true)
		_piece("slate",Vector3(18*side,11.4,0),Vector3(7,2,20))
		for i in 3:
			_window(Vector3(18*side,2+i*3.35,9.55),false,false)
	if not baltic:
		for side in [-1,1]:
			_piece("burnt",Vector3(side*18,13,0),Vector3(5.8,4,6))
			_piece("slate",Vector3(side*18,15.2,0),Vector3(6.6,.6,6.6))
			_window(Vector3(side*18,13.55,3.04),false,false)
	for i in 18:
		var angle := PI*(i+.5)/18
		_piece("steel",Vector3(cos(angle)*10,7.3+sin(angle)*5,0),Vector3(1.95,.24,19),
				false,Vector3(0,0,atan2(.5*cos(angle),-sin(angle))))
		_piece("glass",Vector3(cos(angle)*9.6,7.3+sin(angle)*2.46,9.34),Vector3(1.71,sin(angle)*4.94,.13))
	for s in [-1,1]:
		_piece("steel",Vector3(s*1.22,10,9.58),Vector3(.14,5.2,.15))
	_piece("lime",Vector3(0,10,9.77),Vector3(2,.25,2),false,Vector3(PI/2,0,0),"tube")
	_piece("iron",Vector3(.16,10.22,9.93),Vector3(.085,.88,.04),false,Vector3(0,0,-.7))
	_piece("iron",Vector3(-.25,10,9.94),Vector3(.55,.09,.04))
	frame = Transform3D.IDENTITY


func _country() -> void:
	for route in [NORTH,SOUTH]:
		var north: bool = route == NORTH
		for i in range(2,route.size()-1):
			var a: Vector2 = route[i-1]
			var b: Vector2 = route[i]
			if a.x<230 or b.x>554 or (a.x<518 and b.x>475 and not north):
				continue
			var across := a.direction_to(b).orthogonal()
			for j in 35:
				var p := a.lerp(b,rng.randf_range(.15,.86)) + across*rng.randf_range(24,49)*(-1 if j%2 else 1)
				if p.x<273 or p.x>576 or p.y < -286 or absf(p.y-( -230 if north else 170))<20:
					continue
				if _clear_for_trees(p):
					_tree(p.x,p.y,j%4==0,j%3!=0)
			for j in 50:
				var p := a.lerp(b,rng.randf_range(.1,.9)) + across*rng.randf_range(4.4,6.6)*(-1 if j%2 else 1)
				_site(p.x,p.y,rng.randf()*TAU)
				_piece("leaves",Vector3.ZERO,Vector3.ONE*1.35,false,Vector3.ZERO,"grass",66)
	for location in [Vector2(366,-242),Vector2(433,187)]:
		for i in 5:
			var x: float = location.x+(i-2)*14
			var z: float = location.y + (i%2)*(-5 if location.y<0 else 6)
			_cottage(x,z,-1 if z<0 else 1,i%3==0)
			_crates(x+5,z+3)
		_site(location.x,location.y,0 if location.y<0 else PI)
		_sign("ПОСТОЯЛЫЙ ДВОРЪ",Vector3(0,2.7,3.8),6)
	for origin: Vector2 in FIELDS:
		for row in 15:
			for col in 32:
				_site(origin.x+col*1.22,origin.y+row*.88,.12)
				_piece("leaves",Vector3.ZERO,Vector3(1.42,1.02,1.42),false,Vector3.ZERO,"rye",94)
		for j in 4:
			_site(origin.x+4+j*9,origin.y+16)
			_piece("hay",Vector3.UP*.86,Vector3(3.2,2.55,3.1),false,Vector3.ZERO,"sack")
	for i in 12:
		var x := 296+i*5
		_site(x,105+sin(i*.55)*3)
		_piece("moss",Vector3(0,-.25,0),Vector3(8,1,7),false,Vector3.ZERO,"sack")
		_piece("leaves",Vector3(0,.15,1),Vector3.ONE*2,false,Vector3.ZERO,"bush",80)
	_road([Vector2(398,149),Vector2(398,201),Vector2(454,207),Vector2(499,193)],4,true)
	frame = Transform3D.IDENTITY


func _harbour() -> void:
	for z in [-71,-27]:
		_bridge(Vector3(771,2.94,z),Vector3(834,2.94,z),10,true)
		_road([Vector2(765,z),Vector2(772,z)],9)
		_road([Vector2(833,z),Vector2(935,z)],9)
	_bridge(Vector3(771,2.94,58),Vector3(833,2.94,58),4)
	for x in [844,889,933]:
		_road([Vector2(x,-122),Vector2(x,137)],8)
	for z in [12,58,102,135,-110]:
		_road([Vector2(833,z),Vector2(934,z)],7)
	for z in [-91,-49,-7,34,81,120]:
		for x in [866,911]:
			var storage: bool = z < -30
			var title := ""
			if x==866:
				title = {-91:"ПАКГАУЗЪ", -49:"ТАМОЖНЯ", -7:"ТРАКТИРЪ",34:"АРТЕЛЬ",81:"РЫНОКЪ",120:"БАНИ"}[z]
			_range(x,z,32,14 if storage else 10,2 if storage else rng.randi_range(2,4),0,storage,title)
			_crates(x-7,z+9)
			if not storage:
				_range(x+10,z+11,11,8,2,PI,false)
		_lamp(839,z)
		_lamp(894,z)
	for z in [-94,-49,7,92]:
		var x := _river(z)-19
		_site(x,z)
		_piece("boards",Vector3(2,-1.23,0),Vector3(7,.42,18),true)
		for j in range(-8,9,4):
			_piece("bark",Vector3(5,-2,j),Vector3(.46,3.8,.46),true,Vector3.ZERO,"tube")
		for i in 6:
			_piece("boards",Vector3(-.25+i*.49,-i*.18,0),Vector3(.54,.32,3.2),true)
		_crane(x-3,z)
		_crates(x-5,z+5)
		_site(x+10,z)
		_piece("iron",Vector3(0,-1.97,0),Vector3(6,1.5,17),true)
		_piece("boards",Vector3(0,-1.18,0),Vector3(5.8,.16,16.9))
		for s in [-1,1]:
			_piece("steel",Vector3(2.85*s,-.93,0),Vector3(.23,.66,17))
			_piece("iron",Vector3(0,-1.73,s*9),Vector3(5.9,1.1,2.1),false,Vector3(-s*.36,0,0))
		_piece("green",Vector3(0,-.12,5.7),Vector3(4,2,4),true)
		_piece("slate",Vector3(0,1.03,5.7),Vector3(4.5,.23,4.5))
		for j in 12:
			_piece("coal",Vector3(rng.randf_range(-1,1),-.94,rng.randf_range(-6,1)),Vector3(3.3,1.54,3.8),false,Vector3.ZERO,"sack")
	_road([Vector2(607,107),Vector2(751,107),Vector2(769,83),Vector2(769,-95)],7)
	_road([Vector2(731,63),Vector2(731,142)],8)
	for z in [-106,-88,-53,-44,-10,19,39,75,92,120]:
		var edge := _river(z)+19
		_site(edge+1,z)
		_piece("iron",Vector3.UP*.38,Vector3(.58,.82,.58),true,Vector3.ZERO,"tube")
		_piece("iron",Vector3.UP*.78,Vector3(.84,.16,.84),false,Vector3.ZERO,"tube")
		_crates(edge+4,z)
		if z in [-88,-44,19,92]:
			_lamp(edge+2,z+2)
			_site(edge+6,z+4)
			for j in 4:
				for k in range(4-j):
					_piece("bark",Vector3(k*.54+j*.27,.26+j*.46,0),Vector3(.53,5,.53),
							j==0,Vector3(PI/2,0,0),"tube")
	for x in [633,681,752]:
		_range(x,83,32 if x!=752 else 20,17,2,0,true,"СКЛАДЪ")
		_range(x,130,30,16,2,PI,false,"ПОЧТОВЫЙ ДВОРЪ" if x==681 else "")
		_cart(x,98)
	frame = Transform3D.IDENTITY


func _crane(x: float,z: float) -> void:
	_site(x,z)
	_piece("stone",Vector3.UP*.7,Vector3(3.4,1.5,3.4),true)
	_piece("steel",Vector3.UP*4,Vector3(1,7,1),true,Vector3.ZERO,"tube")
	_piece("iron",Vector3(4,8,0),Vector3(14,.48,.68),false,Vector3(0,0,.26))
	_piece("steel",Vector3(3,5.9,0),Vector3(8,.33,.32),false,Vector3(0,0,.78))
	_piece("iron",Vector3(10.47,6.7,0),Vector3(.06,5.1,.06))
	_piece("steel",Vector3(10.47,4,0),Vector3(.8,.8,.8),false,Vector3(PI/2,0,0),"wheel")
	_piece("coal",Vector3(-2,6.3,0),Vector3(2,2,2))


func _foundry() -> void:
	_road([Vector2(558,-151),Vector2(606,-151),Vector2(606,-118)],8)
	_road([Vector2(606,-151),Vector2(762,-151)],8)
	_road([Vector2(731,-118),Vector2(731,-204)],8)
	_range(648,-181,58,29,4,0,true,"СТАЛЕЛИТЕЙНЫЙ ЗАВОДЪ")
	_range(700,-179,36,26,5,0,true,"МАРТЕНОВСКІЙ ЦЕХЪ")
	_range(750,-181,24,30,3,0,true,"КОТЕЛЬНАЯ")
	_range(644,-126,48,11,2,0,true,"ЭКСПЕДИЦІЯ")
	for x in [628,652,686,710,749]:
		_site(x,-205)
		var height := rng.randf_range(52,79)
		_piece("ash",Vector3.UP*4,Vector3(8,10,8),true)
		_piece("burnt",Vector3.UP*height*.5,Vector3(7,height,7),false,Vector3.ZERO,"stack",560)
		for j in 10:
			var diameter := 7.24-j*.28
			_piece("iron",Vector3.UP*(height*(.1+j*.098)),Vector3(diameter,.28,diameter),false,Vector3.ZERO,"tube",385)
		_smoke(Vector3.UP*height,false)
	for x in [595,607]:
		_site(x,-190)
		_piece("steel",Vector3.UP*7,Vector3(10,14,10),true,Vector3.ZERO,"tube",270)
		for j in 5:
			_piece("iron",Vector3.UP*(1+j*3),Vector3(10.4,.28,10.4),false,Vector3.ZERO,"tube")
		_smoke(Vector3.UP*14,true)
	for x in range(613,766,12):
		_site(x,-160)
		for s in [-1,1]:
			_piece("steel",Vector3(s*1.8,4,0),Vector3(.32,8,.35),true)
			_piece("iron",Vector3(0,8,s*.8),Vector3(.85,12.2,.85),false,Vector3(0,0,PI/2),"tube")
			_piece("iron",Vector3(0,6.3,0),Vector3(4.6,.18,.28),false,Vector3(0,0,s*.65))
		_piece("steel",Vector3(0,7.45,0),Vector3(5,.41,.42))
	_site(728,-181)
	_piece("steel",Vector3(0,12,0),Vector3(24,4,5),true)
	for i in 7:
		_window(Vector3(i*3-9,12,2.52),false,false)
	for x in [636,652,691,704]:
		_site(x,-165)
		_piece("ash",Vector3(0,2,0),Vector3(5,5,2),true)
		_piece("fire",Vector3(0,1.78,1.03),Vector3(3.25,2.8,.08))
		for i in 7:
			_piece("iron",Vector3(i*.48-1.44,1.8,1.16),Vector3(.083,3,.1))
		for j in 5:
			_piece("fire",Vector3(j*1.3-2.6,7,-.85),Vector3(1.05,2,.28))
		if x==691:
			_light(Vector3(0,2,2.3))
			furnace = Node3D.new()
			add_child(furnace)
			furnace.position = frame*Vector3(0,2,2)
			_sparks()
	_site(712,-164)
	mill = Node3D.new()
	mill.position = frame*Vector3.UP*3
	add_child(mill)
	var hoop := MeshInstance3D.new()
	hoop.mesh = shapes.wheel
	hoop.material_override = finishes.steel
	hoop.rotation.x = PI/2
	hoop.scale = Vector3.ONE*5
	mill.add_child(hoop)
	for j in 6:
		var spoke := MeshInstance3D.new()
		spoke.mesh = shapes.box
		spoke.material_override = finishes.iron
		spoke.rotation.z = j*PI/6
		spoke.scale = Vector3(4.6,.19,.3)
		mill.add_child(spoke)
	_piece("steel",Vector3(0,3,-1),Vector3(.8,.8,3),true)
	frame = Transform3D.IDENTITY


func _sparks() -> void:
	var sparks := CPUParticles3D.new()
	sparks.amount = 22
	sparks.direction = Vector3.UP
	sparks.gravity = Vector3(0,-3,1)
	sparks.initial_velocity_min = 2.0
	sparks.initial_velocity_max = 4.1
	sparks.mesh = BoxMesh.new()
	sparks.mesh.size = Vector3(.026,.11,.026)
	sparks.mesh.material = finishes.fire
	furnace.add_child(sparks)


func _process(delta: float) -> void:
	if not furnace:
		return
	_sound_elapsed += delta
	if mill.visible:
		mill.rotate_z(delta*.57)
	if _sound_elapsed < .14:
		return
	_sound_elapsed = 0.0
	var near := Audio.instance.audible(furnace.global_position,75)
	mill.visible = near
	furnace.get_child(0).emitting = near
	if near:
		Audio.instance.set_loop(&"foundry",furnace,.39,.84)
	for plume in _plumes:
		plume.emitting = Audio.instance.audible(plume.global_position,360)


func _railway() -> void:
	_bridge(Vector3(767,2.95,-136),Vector3(834,2.95,-136),6,true)
	for x in range(588,924):
		_site(x,-136)
		_piece("boards",Vector3(0,.125,0),Vector3(.25,.14,3.1))
		for s in [-1,1]:
			_piece("steel",Vector3(0,.24,s*.77),Vector3(1.01,.14,.12))
	_range(872,-171,62,23,2,0,true,"ТОВАРНАЯ СТАНЦІЯ")
	_range(922,-192,25,42,3,0,true,"ДЕПО")
	_site(874,-145)
	_piece("brick",Vector3(0,.55,0),Vector3(68,1.2,10),true)
	_piece("flags",Vector3(0,1.18,0),Vector3(69,.19,10.3))
	for i in 6:
		_site(848+i*10,-145)
		_piece("steel",Vector3(0,3.54,0),Vector3(.22,4.7,.22),true)
		_piece("slate",Vector3(0,5.92,0),Vector3(10.08,.24,8),false,Vector3(.09,0,0))
		for side in [-1,1]:
			_piece("steel",Vector3(0,4.94,side*.95),Vector3(.17,.17,2.52),false,Vector3(-side*.65,0,0))
		for j in 3:
			_piece("boards",Vector3(1.7+j*1.14,1.8,1.7),Vector3(1.09,1.11,1.26),true)
			_piece("iron",Vector3(1.7+j*1.14,1.8,1.7),Vector3(.1,1.15,1.29))
	for x in [593,919]:
		_site(x,-136)
		_piece("boards",Vector3.UP*.69,Vector3(.48,1.42,3),true)
	for x in [839,850,861,872,883]:
		_site(x,-136)
		_piece("iron",Vector3.UP*.9,Vector3(10,.47,2.9),true)
		_piece("boards",Vector3.UP*2,Vector3(9.8,1.8,2.8),true)
		for j in 7:
			_piece("steel",Vector3(j*1.53-4.6,2,0),Vector3(.12,1.9,2.92))
		for j in 4:
			_piece("coal",Vector3(j*2.15-3,2.89,0),Vector3(2.7,1.32,2.6),false,Vector3.ZERO,"sack")
		_wheels(3.1,.94)
	_site(894,-136)
	_piece("iron",Vector3.UP*1.12,Vector3(12,.6,3),true)
	_piece("green",Vector3(1,2.43,0),Vector3(2.52,8,2.52),true,Vector3(0,0,PI/2),"tube")
	for x in [-2,1,4]:
		_piece("steel",Vector3(x,2.43,0),Vector3(2.63,.19,2.63),false,Vector3(0,0,PI/2),"tube")
	_piece("coal",Vector3(4,3.94,0),Vector3(1.1,2,1.1),false,Vector3.ZERO,"stack")
	_piece("burnt",Vector3(-4,2.61,0),Vector3(3,3.48,3.1),true)
	_piece("slate",Vector3(-4,4.47,0),Vector3(3.53,.21,3.57))
	_smoke(Vector3(4,5,0),true)
	_wheels(3.7,1.68)
	for side in [-1,1]:
		_piece("steel",Vector3(0,.76,side*1.53),Vector3(8,.21,.13))
		_piece("glass",Vector3(-4,3.38,side*1.56),Vector3(1.44,1.12,.06))
	frame = Transform3D.IDENTITY


func _wheels(axle: float,diameter: float) -> void:
	for x in [-axle,0,axle]:
		for side in [-1,1]:
			_piece("iron",Vector3(x,diameter*.5+.27,side*1.37),Vector3.ONE*diameter,false,Vector3(PI/2,0,0),"wheel")
			_piece("steel",Vector3(x,diameter*.5+.27,side*1.37),Vector3(diameter*.33,.45,diameter*.33),false,Vector3(PI/2,0,0),"tube")


func _residents() -> void:
	var paths := [[81,180,146,180],[151,213,151,154],[76,252,151,252],[162,252,230,252],
			[614,-155,725,-155],[688,-158,716,-158],[835,-114,835,106],[847,53,930,53],
			[897,-116,897,-128],[610,103,717,103],[768,-66,768,-32],[840,15,840,96]]
	for i in paths.size():
		var pair: Array = paths[i]
		var path := Path3D.new()
		path.curve = Curve3D.new()
		path.curve.add_point(_point(pair[0],pair[1]))
		path.curve.add_point(_point(pair[2],pair[3]))
		add_child(path)
		var citizen := CITIZEN.instantiate()
		citizen.add_to_group(&"region_residents")
		citizen.route = path
		citizen.position = path.curve.get_point_position(0)+Vector3.UP*.16
		citizen.outfit = [Outfit.VENDOR,Outfit.CLERK,Outfit.TOWNSWOMAN,Outfit.ELDER][i] if i<4 else Outfit.WORKER
		citizen.variation_seed = 1910+i
		citizen.crowd_lod = true
		citizen.activity_radius = 86
		add_child(citizen)
	var lane := Path3D.new()
	lane.curve = Curve3D.new()
	for p: Vector2 in [Vector2(844,20),Vector2(844,92),Vector2(854,102),Vector2(923,102),
			Vector2(933,92),Vector2(933,22),Vector2(923,12),Vector2(854,12),Vector2(844,20)]:
		lane.curve.add_point(_point(p.x,p.y)+Vector3.UP*.05)
	add_child(lane)
	var agent := Agent.new()
	add_child(agent)
	agent.setup(lane,Agent.Profile.CARRIAGE,8,true)
	agent.add_child(Carriage.new())


func _solid_tree(x: float,z: float) -> bool:
	groves.append(Vector2(x,z))
	return true


func _windmill() -> void:
	_site(324,-192,PI)
	footprints.append(frame.scaled_local(Vector3(7,1,7)))
	_piece("stone",Vector3.UP*.45,Vector3(7,2.4,7),true,Vector3.ZERO,"tube")
	_piece("boards",Vector3.UP*6,Vector3(6.6,10,6.6),true,Vector3.ZERO,"stack",270)
	_piece("slate",Vector3.UP*11.7,Vector3(5.2,2.1,5.2),false,Vector3.ZERO,"stack",270)
	_piece("iron",Vector3(0,10,2),Vector3(.58,4,.58),false,Vector3(PI/2,0,0),"tube")
	var base := frame
	for i in 4:
		frame = base.translated_local(Vector3(0,10,3.7)).rotated_local(Vector3.BACK,.46+i*PI/2)
		_piece("bark",Vector3(0,4,0),Vector3(.19,8,.22))
		_piece("hay",Vector3(.61,5,0),Vector3(1.12,5.8,.07))
		for j in 9:
			_piece("bark",Vector3(.58,2.2+j*.7,.07),Vector3(1.34,.08,.08))
	frame = Transform3D.IDENTITY


func _details() -> void:
	_windmill()
	_range(83,116,31,9,3,-PI/2,false,"ИЗВОЗЪ")
	_lamp(76,99)
	_lamp(76,136)
	for spec in [[275,-257,-PI/2,"ВЪ ЛИПКИ"],[282,161,-PI/2,"ВЪ ГОРКИ"],
			[551,-146,PI/2,"ПЕТЕРБУРГЪ"],[568,101,PI/2,"ПЕТЕРБУРГЪ"]]:
		_site(spec[0],spec[1],spec[2])
		_piece("boards",Vector3.UP*1.3,Vector3(.22,3.1,.22),true)
		_sign(spec[3],Vector3(0,2.4,.16),3.7)
	for center in [Vector2(312,108),Vector2(482,-132),Vector2(523,219),Vector2(436,-178)]:
		for i in 30:
			var p: Vector2 = center+Vector2(rng.randf_range(-16,16),rng.randf_range(-11,11))
			if _clear_for_trees(p):
				_tree(p.x,p.y,i%3==0,i%4==0)
	for i in 90:
		_site(rng.randf_range(294,347),rng.randf_range(101,110))
		_piece("leaves",Vector3.ZERO,Vector3(1.3,2.7,1.3),false,Vector3.ZERO,"grass",70)
	_range(222,-205,24,14,3,0,false,"ГОСТИНЫЙ ДВОРЪ")
	_range(227,-167,31,15,2,PI,false,"ЯМСКАЯ СТАНЦІЯ")
	_cart(214,-181)
	for i in 28:
		_tree(rng.randf_range(206,239),rng.randf_range(-151,-119),i%3==0,false)
	for p in [Vector2(366,-242),Vector2(433,187)]:
		var side := 1 if p.y<0 else -1
		_cart(p.x+10,p.y+side*9)
		for j in 17:
			_tree(p.x+rng.randf_range(-35,35),p.y-side*rng.randf_range(12,21),j%2==0,false)
		for j in 3:
			_site(p.x+16+j*5,p.y+side*7)
			for k in 6:
				_piece("boards",Vector3(k*.8,.58,0),Vector3(.14,1.5,.14))
			for y in [.38,.91]:
				_piece("bark",Vector3(2.4,y,0),Vector3(5,.13,.1))
	for x in [81,137,168,223]:
		for z in [256,263,270,277]:
			_tree(x,z,true,false)
		_site(x,254)
		_piece("boards",Vector3(0,.51,0),Vector3(3,.13,.7),true)
		for side in [-1,1]:
			_piece("iron",Vector3(side,.25,0),Vector3(.14,.5,.61))
	frame = Transform3D.IDENTITY


# Follow the grade in short spans, leaving each existing district gate clear.
func _limits() -> void:
	for edge in [[202,-177,202,-81],
			[202,-290,521,-290,521,-234,585,-234,585,-224,946,-224,946,154,
			585,154,585,242,254,242,254,302,62,302,62,90],
			[90,90,90,140,202,140,202,71]]:
		for i in range(2,edge.size(),2):
			var a := Vector2(edge[i-2],edge[i-1])
			var b := Vector2(edge[i],edge[i+1])
			var steps := ceili(a.distance_to(b)/9)
			for j in steps:
				var p := a.lerp(b,float(j)/steps)
				var q := a.lerp(b,float(j+1)/steps)
				var rural := (p.x+q.x)*.5>265 and (p.x+q.x)*.5<585
				var start := _point(p.x,p.y)
				var end := _point(q.x,q.y)
				var height := 1.86 if rural else 2.85
				_beam(start+Vector3.UP*(height*.5-.3),end+Vector3.UP*(height*.5-.3),
						.41,height+.6,"boards" if rural else "ash",true)
				_beam(start+Vector3.UP*height,end+Vector3.UP*height,.58,.17,"bark" if rural else "flags")


func _clear_for_trees(point: Vector2) -> bool:
	if absf(point.x-CROSSROAD)<5 or absf(point.x-504)<7 or (point.x>521 and absf(point.y+27)<30):
		return false
	for center: Vector2 in PARISHES:
		if absf(point.x-center.x)<39 and absf(point.y-center.y)<19:
			return false
	for origin: Vector2 in FIELDS:
		if Rect2(origin,Vector2(39,18)).grow(2).has_point(point):
			return false
	for route: Array in [NORTH,SOUTH]:
		for i in range(1,route.size()):
			if point.distance_squared_to(Geometry2D.get_closest_point_to_segment(point,route[i-1],route[i]))<36:
				return false
	return true


func _parishes() -> void:
	for center: Vector2 in PARISHES:
		var north := center.y<0
		var direction := 1 if north else -1
		_road([center-Vector2.RIGHT*32,center+Vector2.RIGHT*32],4.8,true)
		for side in [-1,1]:
			for lot in [-28,-15,14,28]:
				if lot==28 and side==-1:
					continue
				var x: float = center.x+lot*direction
				var z: float = center.y+side*(10 if lot==-15 else 11)
				_cottage(x,z,side,lot==-28 and side==1)
				for offset in [-5,5]:
					_tree(x+offset,z+side*4,true,false)
				_fence(Vector3(x-5,0,z-side*5),Vector3(x-1,0,z-side*5))
		_church(center.x+28*direction,center.y-11,north)
		_site(center.x-5,center.y-4)
		_piece("boards",Vector3.UP*1.25,Vector3(.2,3,.2),true)
		_sign("БЕРЕЗОВКА" if north else "СОСНОВКА",Vector3(0,2.4,.15),4)
		_cart(center.x-21,center.y+8)
	_plant_stands()


func _plant_stands() -> void:
	# Plant in staggered stands, leaving the fields, mill and village yards open.
	for area: Rect2 in [Rect2(272,-288,244,170),Rect2(524,-230,57,108),
			Rect2(206,82,289,54),Rect2(258,138,237,100),Rect2(514,82,66,156),
			Rect2(526,-16,53,90)]:
		for x in range(int(area.position.x),int(area.end.x),5):
			for z in range(int(area.position.y),int(area.end.y),5):
				var point := Vector2(x,z)+Vector2(rng.randf(),rng.randf())*3
				if not _clear_for_trees(point):
					continue
				if Rect2(323,-267,87,56).has_point(point) or Rect2(392,172,78,38).has_point(point):
					continue
				if point.distance_to(Vector2(324,-192))<13 or point.distance_to(Vector2(504,193))<14:
					continue
				var density := .62+.23*sin(x*.073+z*.13)+.14*cos(z*.19)
				if rng.randf()<density:
					_tree(point.x,point.y,rng.randf()<.26,rng.randf()<.71)
					if rng.randf()<.36:
						_site(point.x+1,point.y-1)
						_piece("leaves",Vector3.DOWN*.15,Vector3.ONE*1.65,false,Vector3.ZERO,"bush",85)
	# Birch avenues mark the change from street paving to the two rural tracts.
	for x in range(261,286,8):
		for side in [-1,1]:
			_tree(x,-251.4+side*7,true,false)
			_tree(x,161+(x-244)*.158+side*7,true,false)
	frame = Transform3D.IDENTITY


func _church(x: float,z: float,north: bool) -> void:
	_site(x,z)
	footprints.append(frame.scaled_local(Vector3(10,1,12)))
	var walls := "white" if north else "ochre"
	var roof := "green" if north else "slate"
	_piece("stone",Vector3.DOWN*.4,Vector3(10,2.4,12),true)
	_piece(walls,Vector3.UP*3.5,Vector3(9,6,11),true)
	for side in [-1,1]:
		_piece(roof,Vector3(side*2.35,7.65,0),Vector3(5.8,.35,12.4),false,Vector3(0,0,-side*.48))
		for j in 10:
			_piece(walls,Vector3(0,6.6+j*.24,side*5.4),Vector3(9-j*.88,.25,.2))
		for y in [1,6.4]:
			_piece("lime",Vector3(0,y,0),Vector3(9.5,.32,11.5))
		for offset in [-3,0,3]:
			_piece("glass",Vector3(side*4.53,3.8,offset),Vector3(.14,3,1.35))
			_piece("white",Vector3(side*4.65,3.8,offset),Vector3(.14,3,.12))
			_piece("white",Vector3(side*4.65,4.2,offset),Vector3(.14,.14,1.5))
	_piece("boards",Vector3(0,2,5.6),Vector3(2.4,3.8,.3))
	for i in 4:
		_piece("stone",Vector3(0,.15,5.9+i*.42),Vector3(3.4,1.35-i*.3,.47),true)
	_piece(walls,Vector3.UP*9,Vector3(4,4,4),false,Vector3.ZERO,"tube",250)
	_piece(roof,Vector3.UP*11.7,Vector3(5,4,5),false,Vector3.ZERO,"sack",250)
	_piece(roof,Vector3.UP*13.4,Vector3(2.6,2.1,2.6),false,Vector3.ZERO,"stack",250)
	_piece("lit",Vector3.UP*15,Vector3(.16,2.6,.16))
	_piece("lit",Vector3.UP*15.4,Vector3(1.5,.16,.16))
