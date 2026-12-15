extends "res://scripts/world/birmenburg_approach.gd"

## World-space survey. Existing landmark nodes keep their original paths and local doors.
const Survey = preload("res://scripts/world/capital1899/plan.json")
const Map = preload("res://scripts/ui/district_map_plan.gd")
const Finish = preload("res://scripts/world/district_surfaces.gd")
const Water = preload("res://scripts/world/water_death_zone.gd")
const G = preload("res://scripts/world/district_geometry.gd")
const DESTINATIONS := {
	"Адмиралтейство":Vector2(-208,-513), "Зимний дворец":Vector2(-125,-584),
	"Главный штаб":Vector2(-102,-503), "Медный всадник":Vector2(-307,-461),
	"Казанский собор":Vector2(-43,-406), "Гостиный двор":Vector2(36,-397),
	"Аничков мост":Vector2(104,-415), "Биржа":Vector2(-289,-597),
	"Петропавловский собор":Vector2(-151,-725), "Николаевский вокзал":Vector2(170,-360),
	"Сенная площадь":Vector2(-59,-316), "Летний сад":Vector2(25,-588)
}
const POSITIONS := {"WinterPalace":Vector2(-125,-584),"GeneralStaff":Vector2(-102,-503),
			"PalaceSquare":Vector2(-113,-535),"NewHermitage":Vector2(-59,-605),
			"Admiralty":Vector2(-208,-513),"AlexanderGarden":Vector2(-208,-500),
			"SaintIsaacsCathedral":Vector2(-270,-405),"SaintIsaacGarden":Vector2(-269,-354)}
const SHELLS := ["ochre","celadon","rose","chalk","pearl","cream"]
var survey: Dictionary = Survey.data
var southern_roads: Array[Transform3D] = []
const Agent = preload("res://scripts/systems/traffic_agent.gd")
const Coach = preload("res://scripts/vehicles/horse_carriage.gd")


func _height(_x: float,_z: float) -> float:
	return 0.0


func _ready() -> void:
	rng.seed = 189705
	add_child(solid)
	_palette()
	for spec in [["ochre","d3ae77"],["celadon","92a69a"],["rose","c39580"],["chalk","dfd6bf"],
			["pearl","a7ada9"],["cream","e2ca95"]]:
		finishes[spec[0]] = Finish.make(Color(spec[1]),Finish.Finish.PLASTER)
	finishes.trim = Finish.make(Color("e5dac0"),Finish.Finish.CUT_STONE)
	finishes.gold = G.solid_material(Color("d3a449"))
	finishes.copper = G.solid_material(Color("486960"))
	finishes.panes = Finish.glazing()
	finishes.gravel = Finish.make(Color("918577"),Finish.Finish.GRAVEL)
	finishes.lawn = Finish.make(Color("687654"),Finish.Finish.LAWN)
	finishes.bark = finishes.boards
	finishes.white = finishes.lime
	finishes.far_bark = finishes.boards
	Foliage.new().populate(shapes,finishes)
	_relocate()
	_ground_plan()
	for lot in survey.lots:
		_house(lot)
	_monuments()
	_southern_links()
	_street_life()
	frame = Transform3D.IDENTITY
	_flush()


func _relocate() -> void:
	var city := get_parent()
	var group := city.get_node("Landmarks")
	for entry in [["SaintIsaacsCathedral",39,42],["Admiralty",44,9]]:
		var center: Vector2 = POSITIONS[entry[0]]
		_site(center.x,center.y)
		footprints.append(frame.scaled_local(Vector3(entry[1],1,entry[2])))
	for entry in POSITIONS.keys():
		var target: Vector2 = POSITIONS[entry]
		group.get_node(entry).position = _point(target.x,target.y)
	city.get_node("PalaceSquarePopulation").position = group.get_node("PalaceSquare").position
	# These borders were authored in global coordinates under a shared detail node.
	for node in group.get_node("SquareDetails").get_children():
		if node is Node3D:
			node.position += Vector3(-130,0,-313) if node.position.z < -180 else Vector3(-221.8,0,-259.4)


func _ground_plan() -> void:
	var river := MeshInstance3D.new()
	river.name = "NevaBasin"
	river.mesh = PlaneMesh.new()
	river.mesh.size = Vector2(768,585)
	river.position = Vector3(-181,-2.65,-582.5)
	var water := ShaderMaterial.new()
	water.shader = preload("res://materials/canal_water.gdshader")
	water.set_shader_parameter("river_exposure",.78)
	river.material_override = water
	river.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(river)
	Water.add_at_surface(self,river.position,river.mesh.size)
	_sheet("land",-.018,finishes.gravel,Map.Ink.LAND)
	_sheet("quays",.008,finishes.flags,Map.Ink.SQUARE)
	_sheet("plazas",.004,finishes.flags,Map.Ink.SQUARE)
	_sheet("streets",.026,get_parent().paving,Map.Ink.STREET)
	_sheet("walks",.105,finishes.flags,Map.Ink.STREET)
	for line in survey.banks:
		_edge(line,false)
	for line in survey.rails:
		_edge(line,true)


func _sheet(key: String,y: float,mat: Material,ink: int) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for polygon in survey[key]:
		var points := PackedVector2Array()
		for p in polygon:
			points.append(Vector2(p[0],p[1]))
		for i in Geometry2D.triangulate_polygon(points):
			var p := points[i]
			st.set_uv(p)
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(p.x,y,p.y))
	var part := MeshInstance3D.new()
	part.name = key.capitalize()
	part.mesh = st.commit()
	part.material_override = mat
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	part.set_meta(&"map_ink",ink)
	add_child(part)
	var hit := CollisionShape3D.new()
	hit.shape = part.mesh.create_trimesh_shape()
	solid.add_child(hit)


func _edge(line: Array,bridge: bool) -> void:
	for i in range(1,line.size()):
		var a := Vector3(line[i-1][0],0,line[i-1][1])
		var b := Vector3(line[i][0],0,line[i][1])
		var span := a.distance_to(b)
		if span < .18:
			continue
		frame = Transform3D(Basis.looking_at(b-a),(a+b)*.5)
		var lower := .58 if bridge else 3.25
		_piece("stone",Vector3.DOWN*lower*.5,Vector3(.54,lower,span+.18),true)
		_piece("flags",Vector3.UP*.13,Vector3(.66,.27,span+.12))
		_piece("iron",Vector3.UP*.92,Vector3(.14,.11,span+.05),true)
		var count := ceili(span/2.5)
		for j in count:
			var z := span*(float(j)/count-.5)
			_piece("stone",Vector3(0,.52,z),Vector3(.41,1.08,.41),false,Vector3.ZERO,"box",110)
			for k in range(1,5):
				_piece("iron",Vector3(0,.58,z+span*k/(count*5.)),Vector3(.047,.69,.047),false,Vector3.ZERO,"box",62)
		if bridge and span>13:
			for j in range(1,ceili(span/14)):
				_piece("stone",Vector3(0,-1.7,j*14-span*.5),Vector3(1.7,3.2,2.4))
	frame = Transform3D.IDENTITY


func _house(lot: Array) -> void:
	var x: float = lot[0]
	var z: float = lot[1]
	var w: float = lot[2]
	var d: float = lot[3]
	var floors := int(lot[5])
	var h := 3.23*floors+.52
	_site(x,z,lot[4])
	var base := frame
	footprints.append(frame.scaled_local(Vector3(w,1,d)))
	var wall: String = SHELLS[rng.randi()%SHELLS.size()]
	if (z > -352 or x>145 or z < -740) and rng.randf()<.58:
		wall = "burnt" if rng.randf()<.5 else "brick"
	_piece(wall,Vector3.UP*(h*.5-.09),Vector3(w,h+.27,d),true,Vector3.ZERO,"box",310)
	_piece("stone",Vector3.UP*.36,Vector3(w+.14,.81,d+.15))
	_piece("trim",Vector3.UP*(h-.29),Vector3(w+.44,.32,d+.48))
	_piece("slate",Vector3.UP*h,Vector3(w+.47,.27,d+.55),false,Vector3.ZERO,"box",300)
	for side in [-1,1]:
		_piece("slate",Vector3(0,h+d*.088,side*d*.25),Vector3(w+.43,.19,d*.54),false,Vector3(side*.31,0,0),"box",250)
	_piece("brick",Vector3(.29*w,h+1.14,0),Vector3(.88,2.8,.72))
	for side in 4:
		frame = base.rotated_local(Vector3.UP,side*PI/2)
		var length := w if side%2==0 else d
		var face := (d if side%2==0 else w)*.5
		var bays := maxi(2,roundi(length/2.85))
		for j in bays:
			var u := (float(j)+.5)*length/bays-length*.5
			for floor_no in floors:
				var entry := side==0 and floor_no==0 and j==bays/2
				var y := 1.94+floor_no*3.23
				if entry:
					_piece("boards",Vector3(u,1.36,face+.08),Vector3(1.67,2.79,.15))
					_piece("iron",Vector3(u,1.4,face+.17),Vector3(.07,2.69,.06),false,Vector3.ZERO,"box",72)
				else:
					_piece("trim",Vector3(u,y,face+.045),Vector3(1.44,2.1,.12),false,Vector3.ZERO,"box",122)
					_piece("panes",Vector3(u,y,face+.125),Vector3(1.17,1.88,.07),false,Vector3.ZERO,"box",163)
					_piece("boards",Vector3(u,y,face+.18),Vector3(.055,1.94,.04),false,Vector3.ZERO,"box",76)
					_piece("boards",Vector3(u,y+.32,face+.18),Vector3(1.22,.067,.04),false,Vector3.ZERO,"box",76)
				if side==0:
					_piece("trim",Vector3(u,y+1.12,face+.16),Vector3(1.7,.14,.35),false,Vector3.ZERO,"box",95)
		if side==0:
			_piece("trim",Vector3(0,3.51,face+.14),Vector3(w,.2,.3))
			if floors>=3 and w>14 and not wall in ["brick","burnt"]:
				var cx := (float(bays/2)+.5)*length/bays-length*.5
				_piece("trim",Vector3(cx,3.98,face+.72),Vector3(4.4,.21,1.56),false,Vector3.ZERO,"box",103)
				_piece("iron",Vector3(cx,4.99,face+1.4),Vector3(4.35,.09,.09),false,Vector3.ZERO,"box",85)
				for k in 15:
					_piece("iron",Vector3(cx-2.1+k*.3,4.51,face+1.4),Vector3(.06,.98,.06),false,Vector3.ZERO,"box",64)
				for s in [-1,1]:
					_piece("iron",Vector3(cx+s*2.08,4.99,face+.7),Vector3(.09,.09,1.44),false,Vector3.ZERO,"box",85)
					_piece("stone",Vector3(cx+s*1.52,3.62,face+.68),Vector3(.31,.28,1.3),false,Vector3(-.44,0,0),"box",85)
			if w>15 and rng.randf()<.32:
				_sign(["КНИГИ","ЧАЙ И КОФЕ","БУЛОЧНАЯ","МОДЫ","СУКНА","АПТЕКА"][rng.randi()%6],Vector3(0,3.37,face+.37),6)
			if not wall in ["brick","burnt"]:
				for s in [-1,1]:
					_piece("trim",Vector3(s*(w*.5-.23),h*.5,face+.13),Vector3(.42,h,.25))
	frame = Transform3D.IDENTITY


func _column(at: Vector3,h: float,r: float) -> void:
	_piece("trim",at+Vector3.UP*h*.5,Vector3(r,h,r),true,Vector3.ZERO,"tube")
	for y in [.21,h-.24]:
		_piece("chalk",at+Vector3.UP*y,Vector3(r*1.54,.48,r*1.54))


func _pediment(width: float,h: float,z: float) -> void:
	for i in 12:
		_piece("trim",Vector3(0,h+i*.19,z),Vector3(width*(1.-i/12.),.22,.42))
	for side in [-1,1]:
		_piece("chalk",Vector3(side*width*.25,h+1.23,z),Vector3(width*.54,.32,1.02),false,Vector3(0,0,-side*atan(4.6/width)))


func _spire(at: Vector3,h: float) -> void:
	for i in 12:
		var r := 2.45-i*.195
		_piece("gold",at+Vector3.UP*(i+.5)*h/12.,Vector3(r,h/12.+.02,r),false,Vector3.ZERO,"stack",430)
	_piece("gold",at+Vector3.UP*(h+.78),Vector3(.12,2,.12))
	_piece("gold",at+Vector3.UP*(h+1),Vector3(1.23,.12,.12))


func _monuments() -> void:
	var sculpture := preload("res://scripts/world/landmark_sculpture.gd").new()
	var peter := G.group(self,"Peter",Vector3(-307,0,-461))
	var rider := G.mesh_part(peter,"Horseman",Vector3(0,3.8,0),sculpture.horse_and_rider(),finishes.copper)
	rider.scale = Vector3.ONE*1.88
	rider.rotation.y = 2.65
	_site(-307,-461,.45)
	_piece("stone",Vector3.UP*1.45,Vector3(7,4.84,4.9),true,Vector3(0,0,.24),"sack")
	# Kazan Cathedral: a shallow concave colonnade opens north onto Nevsky.
	_house([-43,-405,28,16,PI,3])
	_site(-43,-405,PI)
	_piece("chalk",Vector3.UP*14,Vector3(12,10,12),false,Vector3.ZERO,"tube",310)
	for i in 16:
		var a := i*TAU/16
		_piece("trim",Vector3(5.96*cos(a),14,5.96*sin(a)),Vector3(.56,9,.56),false,Vector3.ZERO,"tube")
	_piece("copper",Vector3.UP*19,Vector3(13.6,15,13.6),false,Vector3.ZERO,"sack",350)
	_piece("gold",Vector3.UP*27,Vector3(.95,1.5,.95),false,Vector3.ZERO,"tube")
	_piece("gold",Vector3.UP*28.6,Vector3(.15,2.4,.15))
	_piece("gold",Vector3.UP*29,Vector3(1.34,.14,.14))
	for y in [10.8,18.3,19.1]:
		_piece("trim",Vector3.UP*y,Vector3(13.45,.42,13.45),false,Vector3.ZERO,"tube")
	_pediment(13,9.1,10.5)
	for i in range(-10,11):
		var angle := i*.118
		var point := Vector3(sin(angle)*22,0,31-cos(angle)*21)
		_column(point,8.5,.8)
		footprints.append(frame.translated_local(point).rotated_local(Vector3.UP,-angle).scaled_local(Vector3(3,1,2)))
		_piece("cream",point+Vector3.UP*8.7,Vector3(2.94,1.08,2),false,Vector3(0,-angle,0))
		_piece("trim",point+Vector3.UP*9.38,Vector3(3,.3,2.3),false,Vector3(0,-angle,0))
	# Gostiny Dvor has a walkable two-storey gallery.
	_house([36,-397,43,21,PI,2])
	_site(36,-397,PI)
	for i in range(-7,8):
		var x := i*3.
		_column(Vector3(x,0,14.4),6.6,.6)
		for y in [3.23,6.6]:
			_piece("cream",Vector3(x,y,12.58),Vector3(3.04,.34,4.85))
		for j in 9:
			var a := (j+.5)*PI/9
			_piece("trim",Vector3(x-1.5+cos(a)*1.48,1.79+sin(a)*1.42,14.4),Vector3(.58,.36,.63),false,Vector3(0,0,a+PI/2))
	_sign("ГОСТИНЫЙ ДВОРЪ",Vector3(0,6.84,15.1),11)
	# Exchange and paired rostral columns.
	_house([-289,-597,27,17,PI/2,3])
	_site(-289,-597,PI/2)
	for i in range(-5,6):
		_column(Vector3(i*2.52,0,11),10.7,.92)
	_pediment(28,10.8,11)
	for z in [-611,-584]:
		_site(-278,z)
		footprints.append(frame.scaled_local(Vector3(3.5,1,3.5)))
		_piece("stone",Vector3.UP*1.26,Vector3(3.5,2.52,3.5),true)
		_piece("burnt",Vector3.UP*8,Vector3(2.45,12,2.45),false,Vector3.ZERO,"stack",300)
		for y in [4,7,10]:
			_piece("copper",Vector3.UP*y,Vector3(5,.83,1.2),false,Vector3(0,y,0),"sack")
		_piece("iron",Vector3.UP*14.25,Vector3(2.6,.7,2.6),false,Vector3.ZERO,"tube")
	# Bastions of the island fortress, with a gap at the eastern bridge.
	_house([-151,-725,35,12,0,3])
	_site(-163,-725)
	_piece("ochre",Vector3.UP*12,Vector3(8,24,8),true)
	for y in [12,18,24]:
		_piece("trim",Vector3.UP*y,Vector3(9,.62,9))
	_piece("chalk",Vector3.UP*27,Vector3(5.6,6,5.6))
	_spire(Vector3.UP*30,23)
	var forts := [Vector2(-92,-742),Vector2(-112,-758),Vector2(-206,-732),Vector2(-234,-702),Vector2(-192,-691),Vector2(-95,-722)]
	for i in forts.size():
		var a: Vector2 = forts[i]
		var b: Vector2 = forts[(i+1)%forts.size()]
		_site(a.x,a.y)
		_piece("burnt",Vector3.UP*3.4,Vector3(12,7,12),true,Vector3.ZERO,"tube")
		footprints.append(frame.scaled_local(Vector3(10,1,10)))
		if i<5:
			frame = Transform3D(Basis.looking_at(_point(b.x,b.y)-_point(a.x,a.y)),_point((a.x+b.x)/2,(a.y+b.y)/2))
			footprints.append(frame.scaled_local(Vector3(3.8,1,a.distance_to(b))))
			_piece("brick",Vector3.UP*2.74,Vector3(3.8,5.6,a.distance_to(b)),true)
			_piece("stone",Vector3.UP*5.61,Vector3(4.2,.35,a.distance_to(b)))
	_house([170,-360,28,13,PI,3])
	_site(170,-360,PI)
	_piece("ochre",Vector3.UP*11,Vector3(5,9,5),true)
	_piece("slate",Vector3.UP*15.61,Vector3(6,.5,6))
	_piece("trim",Vector3(0,13,2.54),Vector3(2.8,.22,2.8),false,Vector3(PI/2,0,0),"tube")
	_piece("iron",Vector3(.27,13.26,2.7),Vector3(.13,1.34,.08),false,Vector3(0,0,-.7))
	_sign("НИКОЛАЕВСКІЙ ВОКЗАЛЪ",Vector3(0,4,6.86),13)
	for s in [-1,1]:
		for t in [-1,1]:
			var p: Vector3 = Vector3(104,0,-415)+Vector3(1,0,.231).normalized()*s*13+Vector3(-.231,0,1).normalized()*t*8
			_site(p.x,p.z)
			_piece("stone",Vector3.UP*1.28,Vector3(2.3,2.65,1.82),true)
			var horse := Horse.new()
			horse.position = p+Vector3.UP*2.64
			horse.rotation.y = s*PI/2
			add_child(horse)
			for mesh in horse.find_children("*","MeshInstance3D",true,false):
				mesh.material_override = finishes.copper
			horse.process_mode = Node.PROCESS_MODE_DISABLED
	frame = Transform3D.IDENTITY


func _southern_links() -> void:
	# Keep the old campaign passages and stable yard open.
	for rect in [[-39,-275,8,30],[-9,-283,61,8],[20,-241,10,98],[13,-221,95,9],[7,-251,105,8],[-48,-145,63,10]]:
		_site(rect[0],rect[1])
		var size := Vector3(rect[2],.18,rect[3])
		southern_roads.append(frame.scaled_local(size))
		_piece("setts",Vector3(0,-.06,0),size,true)
	for lot in [[-49,-163,39,13,0,3],[-48,-128,35,12,PI,2],[-11,-271,35,14,0,3],[46,-271,33,14,0,3],
			[-8,-237,27,11,0,2],[43,-236,21,12,PI,2],[-9,-203,25,11,0,2],[45,-204,24,10,0,3]]:
		_house(lot)
	for x in [-77,-67,-57]:
		_site(x,-307)
		_piece("boards",Vector3.UP*.56,Vector3(5,1.14,1.7),true)
		_piece("green",Vector3.UP*2.72,Vector3(5.8,.2,3.23),false,Vector3(.19,0,0))
		for side in [-1,1]:
			_piece("bark",Vector3(side*2.33,1.6,0),Vector3(.12,2.86,.13))
		for j in 6:
			_piece("boards",Vector3(j*.76-1.9,1.33,0),Vector3(.72,.47,1.33))
	for bed in [[14,-581,23,36],[44,-581,17,36]]:
		G.box(self,"Lawn",Vector3(bed[0],-.05,bed[1]),Vector3(bed[2],.15,bed[3]),finishes.lawn)
	for x in [9,20,42,49]:
		for z in range(-603,-564,6):
			if abs(z+601)>4 and abs(z+610)>3:
				_tree(x,z,true,false)
	frame = Transform3D.IDENTITY


func _street_life() -> void:
	for pair in survey.lights:
		var lamp := LAMP.instantiate()
		lamp.position = _point(pair[0],pair[1])
		add_child(lamp)
	var lines := [[-198,-478,-157,-469],[-151,-468,-119,-460],[-88,-466,-55,-458],
		[-40,-442,-20,-437],[0,-446,35,-438],[41,-423,83,-413],[123,-417,154,-410],
		[-222,-450,-220,-413],[-144,-420,-116,-389],[-232,-366,-269,-366],
		[25,-574,25,-597],[143,-518,143,-547],[-403,-558,-356,-578],[-179,-813,-134,-813],
		[-72,-311,-53,-311],[162,-372,179,-376]]
	for i in lines.size():
		var pair: Array = lines[i]
		var path := Path3D.new()
		path.curve = Curve3D.new()
		path.curve.add_point(_point(pair[0],pair[1]))
		path.curve.add_point(_point(pair[2],pair[3]))
		add_child(path)
		var citizen := CITIZEN.instantiate()
		citizen.route = path
		citizen.position = path.curve.get_point_position(0)+Vector3.UP*.19
		citizen.outfit = [Outfit.VENDOR,Outfit.CLERK,Outfit.ELDER,Outfit.TOWNSWOMAN,Outfit.OVERCOAT][i%5]
		citizen.variation_seed = 4100+i
		citizen.crowd_lod = true
		citizen.activity_radius = 92
		citizen.add_to_group(&"capital_residents")
		add_child(citizen)
	var circuit := Path3D.new()
	circuit.curve = Curve3D.new()
	for p in [[-194,-484],[100,-416],[104,-412],[81,-369],[76,-366],[22,-350],[15,-356],
			[-35,-359],[-96,-383],[-154,-423],[-201,-479],[-201,-485],[-194,-484]]:
		circuit.curve.add_point(_point(p[0],p[1])+Vector3.UP*.036)
	add_child(circuit)
	var coach := Agent.new()
	coach.name = "NevskyCoach"
	add_child(coach)
	coach.setup(circuit,Agent.Profile.CARRIAGE,33,true)
	coach.add_child(Coach.new())
