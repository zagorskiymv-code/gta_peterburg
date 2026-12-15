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
	"Исаакиевский сквер":Vector2(-269,-350), "Александровский сад":Vector2(-208,-500),
	"Сенная площадь":Vector2(-59,-316), "Летний сад":Vector2(25,-588)
}
const POSITIONS := {"WinterPalace":Vector2(-125,-584),"GeneralStaff":Vector2(-102,-503),
			"PalaceSquare":Vector2(-113,-535),"NewHermitage":Vector2(-59,-605),
			"Admiralty":Vector2(-208,-513),"AlexanderGarden":Vector2(-208,-500),
			"SaintIsaacsCathedral":Vector2(-270,-405),"SaintIsaacGarden":Vector2(-269,-350)}
const SHELLS := ["ochre","celadon","rose","chalk","pearl","cream"]
var survey: Dictionary = Survey.data
var court_floors: Array[Transform3D] = []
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
	preload("res://scripts/world/nevsky_avenue.gd").new().island_crossing(self,survey.bridge,get_parent().paving,finishes.flags)
	for lot in survey.lots:
		_house(lot)
	for lot in survey.courts:
		_court(lot)
	_monuments()
	_southern_links()
	_east_courts()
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
	river.mesh.size = Vector2(918,585)
	river.position = Vector3(-106,-2.65,-582.5)
	var water := ShaderMaterial.new()
	water.shader = preload("res://materials/canal_water.gdshader")
	water.set_shader_parameter("river_exposure",.78)
	river.material_override = water
	river.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(river)
	Water.add_at_surface(self,river.position,river.mesh.size)
	_sheet("horizon",-.11,finishes.lawn,Map.Ink.LAND)
	_sheet("land",-.018,finishes.gravel,Map.Ink.LAND)
	_sheet("quays",.008,finishes.flags,Map.Ink.SQUARE)
	_sheet("gardens",.014,finishes.lawn,Map.Ink.PARK)
	_sheet("yardstone",.006,finishes.setts,Map.Ink.SQUARE)
	_sheet("lawns",.011,finishes.lawn,Map.Ink.PARK)
	_sheet("plazas",.004,finishes.flags,Map.Ink.SQUARE)
	_sheet("streets",.026,get_parent().paving,Map.Ink.STREET)
	_sheet("walks",.105,finishes.flags,Map.Ink.WALK)
	for line in survey.banks:
		_edge(line,false)
	for landing in survey.stairs:
		_site(landing[0],landing[1],landing[2])
		for step in 13:
			var y := -.165*step
			var z := .18+.36*step
			_piece("flags",Vector3(0,y-.12,z),Vector3(3.55,.24,.36),true)
			for side in [-1,1]:
				_piece("stone",Vector3(side*1.95,y-.52,z),Vector3(.38,1.66,.36),true)
		_piece("flags",Vector3(0,-2.16,5.04),Vector3(4.2,.36,.72),true)
		court_floors.append(frame.translated_local(Vector3(0,0,2.7)).scaled_local(Vector3(4.2,1,5.4)))
	frame = Transform3D.IDENTITY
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
	if key == "horizon":
		return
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


func _court(lot: Array) -> void:
	var w: float = lot[2]
	var d: float = lot[3]
	var yaw: float = lot[4]
	var floors := int(lot[5])
	var kind := int(lot[6])
	var thickness := 4.1
	_site(lot[0],lot[1],yaw)
	var yard := frame
	var tint: String = ["pearl","celadon","brick","cream"][kind]
	var gap := 4.4
	var wing := (w-gap)*.5
	var z := (d-thickness)*.5
	for signum in [-1,1]:
		var start := yard * Vector3(signum*(w+gap)*.25,0,z)
		_house([start.x,start.z,wing,thickness,yaw,floors],tint,true)
		var side := yard * Vector3(signum*(w-thickness)*.5,0,0)
		_house([side.x,side.z,d-2*thickness,thickness,yaw-signum*PI/2,floors],tint)
	var back := yard * Vector3(0,0,-z)
	_house([back.x,back.z,w,thickness,yaw,floors],tint)
	frame = yard
	var h := floors*3.23+.52
	_piece(tint,Vector3(0,(h+3.45)*.5,z),Vector3(gap,h-3.45,thickness),true)
	_piece("slate",Vector3(0,h+.25,z),Vector3(gap,.55,thickness+.2))
	_piece("trim",Vector3(0,h-.29,z),Vector3(gap,.32,thickness+.3))
	for level in range(1,floors):
		for face in [d*.5+.09,d*.5-thickness-.09]:
			_piece("trim",Vector3(0,1.94+level*3.23,face),Vector3(1.66,2.1,.17),false,Vector3.ZERO,"box",115)
			_piece("panes",Vector3(0,1.94+level*3.23,face),Vector3(1.4,1.88,.21),false,Vector3.ZERO,"box",115)
	# Segmental arch with an unobstructed central passage.
	for i in 15:
		var a := PI*(i+.5)/15.
		var top := 1.94+1.52*sin(a)
		var x := 2.19*cos(a)
		_piece("stone",Vector3(x,top,z),Vector3(.52,.3,thickness+.48),false,Vector3(0,0,a-PI*.5),"box",110)
		_piece(tint,Vector3(x,(top+3.61)*.5,z),Vector3(.49,3.62-top,thickness),false,Vector3.ZERO,"box",130)
	for side in [-1,1]:
		_piece("stone",Vector3(side*2.15,1,z),Vector3(.31,2,thickness+.34),true)
	var floor_pose := yard.scaled_local(Vector3(w-.2,1,d-.2))
	court_floors.append(floor_pose)
	_piece(["setts","soil","boards","flags"][kind],Vector3(0,-.041,0),Vector3(w-.2,.11,d-.2),true)
	var corner := Vector3((w*.5-thickness)*.69,0,(d*.5-thickness)*-.64)
	# Keep the axis of the gateway clear of furniture.
	for side in [-1,1]:
		var seat := Vector3(side*corner.x,.5,-corner.z*.68)
		if kind in [1,3]:
			_piece("boards",seat,Vector3(1.95,.13,.53),true)
			for foot in [-.76,.76]:
				_piece("iron",seat+Vector3(foot,-.24,0),Vector3(.11,.47,.42),false,Vector3.ZERO,"box",56)
			_piece("boards",seat+Vector3(0,.35,.23),Vector3(1.95,.44,.12),false,Vector3(-.14,0,0),"box",65)
		else:
			_piece("boards",seat,Vector3(.91,.99,.91),true,Vector3.ZERO,"tube")
			for band in [-.34,.34]:
				_piece("iron",seat+Vector3.UP*band,Vector3(.96,.078,.96),false,Vector3.ZERO,"tube",72)
	match kind:
		0:
			for side in [-1,1]:
				for i in 4:
					_piece("boards",Vector3(side*corner.x,.15+i*.26,corner.z),Vector3(1.9,.23,.69),false,Vector3.ZERO,"box",65)
			_piece("iron",Vector3(0,.034,corner.z),Vector3(1.5,.04,.68),false,Vector3.ZERO,"box",65)
		1:
			_piece("iron",Vector3(0,3.7,corner.z),Vector3(w-8.1,.028,.03),false,Vector3.ZERO,"box",62)
			for i in 5:
				_piece("white" if i%2 else "rose",Vector3((i-2)*1.1,3.17,corner.z),Vector3(.89,1.1,.05),false,Vector3(.13,.05*i,0),"box",62)
			_piece("boards",corner+Vector3.UP*.43,Vector3(2,.86,.61),true)
		2:
			for i in 4:
				_piece("boards",corner+Vector3(-i%2,.48+floori(i/2.)*.96,0),Vector3(.94,.94,.98),true)
			for i in 3:
				_piece("burnt",Vector3(-corner.x,.64,corner.z+i),Vector3(.88,1.28,.88),true,Vector3.ZERO,"tube")
			if w>21 and d>=21:
				var cart := Vector3(-corner.x,.55,1.3)
				_piece("boards",cart,Vector3(1.48,.21,2.1),true)
				for side in [-1,1]:
					_piece("boards",cart+Vector3(side*.7,.28,0),Vector3(.09,.49,2.1),false)
					_piece("boards",cart+Vector3(side*.51,-.08,1.57),Vector3(.1,.11,1.5),false,Vector3(.19,0,0))
					var hub := cart+Vector3(side*.81,-.04,0)
					_piece("iron",hub,Vector3.ONE,false,Vector3(0,0,PI/2),"wheel",74)
					for i in 5:
						_piece("boards",hub,Vector3(.08,.07,.95),false,Vector3(i*PI/5.,0,0),"box",50)
					_piece("lime",cart+Vector3(0,.35,side*.44),Vector3(1.14,.59,.79),false,Vector3.ZERO,"sack",74)
			_sign("СКЛАДЪ",Vector3(0,3.6,-d*.5+thickness+.14),4)
		3:
			for side in [-1,1]:
				var bed := Vector3(side*corner.x,.08,corner.z)
				_piece("lawn",bed,Vector3(2,.13,3))
				_piece("far_bark",bed+Vector3.UP*2,Vector3(.24,4,.24),false,Vector3.ZERO,"tube")
				_piece("leaves",bed+Vector3.UP*2.9,Vector3.ONE*.72,false,Vector3.ZERO,"birch",110)
				for k in [-1,1]:
					_piece("leaves",bed+Vector3(0,0,k),Vector3.ONE*.65,false,Vector3.ZERO,"bush",75)
					_piece("iron",bed+Vector3(k,.38,0),Vector3(.05,.06,3),false,Vector3.ZERO,"box",65)
					for j in [-1.46,0.,1.46]:
						_piece("iron",bed+Vector3(k,.2,j),Vector3(.055,.5,.055),false,Vector3.ZERO,"box",65)
			_piece("stone",Vector3(0,.44,corner.z),Vector3(1.7,.88,1.7),true,Vector3.ZERO,"tube")
	frame = Transform3D.IDENTITY


func _house(lot: Array, wing_tint := "", street_wing := false) -> void:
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
	if not wing_tint.is_empty():
		wall = wing_tint
	var frontage := wing_tint.is_empty() or street_wing
	var shop := frontage and absf(z+487-(x+208)*.23077)<27 and x>-190 and x<182 and w>=7 and w<27
	_piece(wall,Vector3.UP*(h*.5-.09),Vector3(w,h+.27,d),true,Vector3.ZERO,"box",310)
	_piece("stone",Vector3.UP*.36,Vector3(w+.14,.81,d+.15))
	_piece("trim",Vector3.UP*(h-.29),Vector3(w+.44,.32,d+.48))
	_piece("slate",Vector3.UP*h,Vector3(w+.47,.27,d+.55),false,Vector3.ZERO,"box",300)
	for side in [-1,1]:
		_piece("slate",Vector3(0,h+d*.088,side*d*.25),Vector3(w+.43,.19,d*.54),false,Vector3(side*.31,0,0),"box",250)
	_piece("brick",Vector3(.29*w,h+1.14,0),Vector3(.88,2.8,.72))
	for side in 4:
		if not wing_tint.is_empty() and side%2: continue
		frame = base.rotated_local(Vector3.UP,side*PI/2)
		var length := w if side%2==0 else d
		var face := (d if side%2==0 else w)*.5
		var bays := maxi(2,roundi(length/2.85))
		for j in bays:
			var u := (float(j)+.5)*length/bays-length*.5
			for floor_no in floors:
				var entry := side==0 and floor_no==0 and j==bays/2
				var y := 1.94+floor_no*3.23
				if not wing_tint.is_empty() and floor_no>0 and (not street_wing or side!=0):
					_piece("panes",Vector3(u,y,face+.06),Vector3(1.28,1.92,.1),false,Vector3.ZERO,"box",112)
					_piece("trim",Vector3(u,y-.98,face+.11),Vector3(1.46,.11,.26),false,Vector3.ZERO,"box",62)
					_piece("boards",Vector3(u,y,face+.125),Vector3(.062,1.94,.04),false,Vector3.ZERO,"box",56)
					_piece("boards",Vector3(u,y+.32,face+.125),Vector3(1.3,.063,.04),false,Vector3.ZERO,"box",56)
					continue
				if shop and side==0 and floor_no==0 and not entry:
					_piece("boards",Vector3(u,1.65,face+.09),Vector3(2.36,2.8,.18))
					if int(absf(x))%3!=0:
						for strip in 7:
							var canvas := "cream" if strip%2 else "green"
							_piece(canvas,Vector3(u+(strip-3)*.33,2.74,face+.85),Vector3(.33,.06,1.52),false,Vector3(.3,0,0),"box",86)
							_piece(canvas,Vector3(u+(strip-3)*.33,2.43,face+1.57),Vector3(.33,.18,.04),false,Vector3.ZERO,"box",86)
					_piece("glass",Vector3(u,1.7,face+.21),Vector3(2.1,2.19,.1))
					_piece("trim",Vector3(u,2.36,face+.29),Vector3(2.1,.08,.08))
					_piece("boards",Vector3(u,1.68,face+.28),Vector3(.07,2.18,.08))
					continue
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
			_piece("iron",Vector3(-w*.5+.38,h*.5,face+.29),Vector3(.13,h,.13),false,Vector3.ZERO,"tube",85)
			if shop or (frontage and w>15 and rng.randf()<.32):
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
	for rect in [[-72,-271,7,39],[-55,-251,40,9],[68,-271,10,39],[51,-251,43,9],[-39,-275,10,30],[-9,-283,61,8],[20,-241,10,98],[13,-221,95,9],[7,-251,105,8],[-48,-145,63,10]]:
		_site(rect[0],rect[1])
		var size := Vector3(rect[2],.18,rect[3])
		southern_roads.append(frame.scaled_local(size))
		_piece("setts",Vector3(0,-.06,0),size,true)
	for lot in [[-59,-235.8,20,6.6,PI,3],[76,-269,5,14,0,2],[-49,-163,39,13,0,3],[-48,-128,35,12,PI,2],[-11,-271,35,14,0,3],[46,-271,33,14,0,3],
			[-8,-237,27,11,0,2],[43,-236,21,12,PI,2],[-9,-203,25,11,0,2],[45,-204,24,10,0,3]]:
		_house(lot)
	for x in [-87,-79,-71]:
		_site(x,-310)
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


func _east_courts() -> void:
	# Continue the existing prison quarter lanes to the rear of the print shops.
	G.box(self,"QuarterGround",Vector3(146,-.52,-129),Vector3(112,1,97),finishes.gravel,true)
	var paving: Material = get_parent().paving
	for r in [[97,-155,8,62],[125.5,-155,7,62],[193,-155,8,62],[145,-126,104,8],
			[158,-151,67,6],[223,-188,62,6],[97,-102,8,47],[149,-102,8,47],[193,-102,6,47],
			[145,-87,96,6]]:
		G.box(self,"MerchantLane",Vector3(r[0],-.055,r[1]),Vector3(r[2],.18,r[3]),paving,true)
	var courts := preload("res://scripts/world/perimeter_court.gd").new()
	for c in [[111,-152,16,40,1],[145,-164,27,17,2],[176,-164,23,17,2],
			[176,-139,23,16,0],[114,-106,22,27,0],[171,-106,31,27,0]]:
		courts.build(self,"MerchantCourt",Vector2(c[0],c[1]),Vector2(c[2],c[3]),&"rectangle",c[4],
			3 if c[0]<202 else 2,Color("c8ac89") if c[4]%2 else Color("ad8571"),finishes.flags)
	for lot in [[136,-95,14,7,0,2],[251,-232,18,14,PI,3],[258,-210,12,13,0,2]]:
		_house(lot)
	# Signs face the pavement on either side of the open carriage arches.
	for shop in [[161,-119.5,"СУКНА"],[181,-119.5,"ЧАЙНАЯ"],[108,-119.5,"КНИГИ"]]:
		_site(shop[0],shop[1],PI)
		_sign(shop[2],Vector3(0,3.55,.18),5.4)
	for pos in [[145,-139],[136,-110]]:
		var x: float = pos[0]
		var z: float = pos[1]
		G.box(self,"GardenCourt",Vector3(x,-.05,z),Vector3(16,.15,12),finishes.flags,true)
		for side in [-1,1]:
			var px: float = x+side*5
			G.box(self,"Lawn",Vector3(px,.025,z),Vector3(5,.12,10),finishes.lawn)
			for dz in [-3,3]:
				_tree(px,z+dz,true,false)
			var seat := preload("res://scenes/world/props/wooden_bench.tscn").instantiate()
			seat.position = Vector3(x+side*2,.03,z)
			seat.rotation.y = -side*PI/2
			add_child(seat)
	for pt in [[101,-173],[130,-147],[186,-155],[221,-181],[154,-118],[161,-145],[102,-96]]:
		var lamp := LAMP.instantiate()
		lamp.position = _point(pt[0],pt[1])
		add_child(lamp)
	for point in survey.trees:
		_tree(point[0],point[1],true,false)
	frame = Transform3D.IDENTITY


func _street_life() -> void:
	for pair in survey.lights:
		var lamp := LAMP.instantiate()
		lamp.position = _point(pair[0],pair[1])
		add_child(lamp)
	var lines := [[-198,-478,-157,-469],[-151,-468,-119,-460],[-88,-466,-55,-458],
		[-40,-442,-20,-437],[0,-446,35,-438],[41,-423,83,-413],[123,-417,154,-410],
		[-222,-450,-220,-413],[-144,-420,-116,-389],[-232,-365,-269,-365],
		[25,-574,25,-597],[143,-518,143,-547],[-403,-558,-356,-578],[-179,-809,-134,-808],
		[-90,-307,-69,-307],[162,-372,179,-376]]
	lines.append_array(survey.pedestrians)
	lines.append_array([[125,-168,125,-137],[130,-127,157,-127],[193,-98,193,-135],
		[150,-88,182,-88],[148,-99,148,-124],[130,-151,157,-151],[-268,-359,-270,-368],
		[165,-151,191,-151],[196,-178,196,-154],[97,-144,97,-176],[168,-126,187,-126]])
	for i in lines.size():
		var pair: Array = lines[i]
		var path := Path3D.new()
		path.curve = Curve3D.new()
		path.curve.add_point(_point(pair[0],pair[1]))
		path.curve.add_point(_point(pair[2],pair[3]))
		add_child(path)
		var citizen := CITIZEN.instantiate()
		citizen.name = "CapitalWalker%03d"%i
		citizen.route = path
		citizen.open_itinerary = true
		citizen.working_round = i%4 != 0
		citizen.walk_speed = 1.14+.09*(i%7)
		citizen.wait_time = .65+.43*(i%8)
		citizen.position = path.curve.get_point_position(0)+Vector3.UP*.19
		citizen.outfit = [Outfit.VENDOR,Outfit.CLERK,Outfit.ELDER,Outfit.TOWNSWOMAN,Outfit.OVERCOAT,
			Outfit.MERCHANT,Outfit.LADY_IN_DRESS,Outfit.WORKER,Outfit.PATROLMAN][i%9]
		if pair[1]>-200:
			citizen.outfit = [Outfit.VENDOR,Outfit.MERCHANT,Outfit.WORKER,Outfit.TOWNSWOMAN][i%4]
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
	for i in 4:
		var coach := Agent.new()
		coach.name = "NevskyCoach" if i == 0 else "NevskyCoach%d"%i
		add_child(coach)
		coach.setup(circuit,Agent.Profile.CARRIAGE,33+i*circuit.curve.get_baked_length()/4.,true)
		var carriage := Coach.new()
		carriage.livery = i
		coach.add_child(carriage)
