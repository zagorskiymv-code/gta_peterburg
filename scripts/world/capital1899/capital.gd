extends "res://scripts/world/birmenburg_approach.gd"

const Residential = preload("res://scripts/world/capital1899/island_residential.gd")
const Vault = preload("res://scripts/world/capital1899/masonry_vault.gd")
## World-space survey. Existing landmark nodes keep their original paths and local doors.
const Survey = preload("res://scripts/world/capital1899/plan.json")
const Map = preload("res://scripts/ui/district_map_plan.gd")
const Finish = preload("res://scripts/world/district_surfaces.gd")
const Water = preload("res://scripts/world/water_death_zone.gd")
const G = preload("res://scripts/world/district_geometry.gd")
const Frontages = preload("res://scripts/world/isaac1899/frontages.gd")
const ChainBridge = preload("res://scripts/world/capital1899/panteleimonovsky.gd")
const IslandLandmarks = preload("res://scripts/world/capital1899/island_landmarks.gd")
const AddressBook = preload("res://scripts/world/capital1899/addresses.json")
const DESTINATIONS := {
	"Александринский приют для женщин · Большой проспект В.О. 49–51":Vector2(-673.487,-483.916),
	"Типография Академии наук":Vector2(-573.026,-499.329),
	"Банный мост":Vector2(-403,-326.2), "Матисов остров":Vector2(-444,-344),
	"Матисовы бани":Vector2(-431,-325), "Франко-Русский завод":Vector2(-484,-349),
	"Николаевский мост":Vector2(-362,-474.5), "Знаменская площадь":Vector2(166,-378),
	"Висячий сад Малого Эрмитажа":Vector2(-74,-613.6),
	"Синий мост":Vector2(-269,-333), "Троицкая площадь":Vector2(-26,-804),
	"Троицкий собор":Vector2(-12,-801), "Домик Петра I":Vector2(6,-773),
	"Петровский парк":Vector2(-483,-826), "Ватный остров":Vector2(-346,-745),
	"Петербургская сторона":Vector2(-218,-848), "Выборгская сторона":Vector2(86,-819),
	"Памятник Николаю I":Vector2(-269,-348), "Сенатская площадь":Vector2(-277,-462),
	"Адмиралтейство":Vector2(-208,-513), "Зимний дворец":Vector2(-125,-584),
	"Главный штаб":Vector2(-102,-503), "Медный всадник":Vector2(-275,-475),
	"Кронверк":Vector2(-151,-829), "Иоанновский мост":Vector2(-67,-792), "Петровские ворота":Vector2(-109,-770),
	"Дворцовый мост":Vector2(-247,-588.25), "Троицкий мост":Vector2(-28,-708),
	"Казанский собор":Vector2(-49,-408), "Гостиный двор":Vector2(30,-399.38),
	"Аничков мост":Vector2(104,-415), "Биржа":Vector2(-289,-597),
	"Петропавловский собор":Vector2(-159.53,-760.51), "Николаевский вокзал":Vector2(166,-360),
	"Исаакиевский сквер":Vector2(-269,-354), "Александровский сад":Vector2(-208,-500),
	"Сенная площадь":Vector2(-57,-334.8), "Летний сад":Vector2(37,-605),
	"Марсово поле":Vector2(-5,-618), "Мраморный дворец":Vector2(-31.5,-615.5),
	"Эрмитажный мост":Vector2(-45.4,-636), "Зимний мост":Vector2(-45.4,-587.22),
	"Полицейский мост":Vector2(-88.58,-459.44), "Казанский мост":Vector2(-12,-441.77),
	"Михайловская площадь":Vector2(18.9,-489),
	"1-й Инженерный мост":Vector2(46.5,-577.37), "Пантелеймоновский мост":Vector2(67.78,-583.22),
	"Верхний Лебяжий мост":Vector2(19,-644),
	"Прачечный мост":Vector2(61,-647), "Симеоновский мост":Vector2(97.07,-519.7),
	"Летний дворец Петра I":Vector2(41,-630), "Инженерный замок":Vector2(49,-540)
}
const POSITIONS := {"WinterPalace":Vector2(-125,-584),"GeneralStaff":Vector2(-102,-503),
			"PalaceSquare":Vector2(-113,-535),"NewHermitage":Vector2(-59,-605),
			"Admiralty":Vector2(-208,-513),"AlexanderGarden":Vector2(-208,-500),
			"SaintIsaacsCathedral":Vector2(-270,-405),"SaintIsaacGarden":Vector2(-269,-354)}
enum Facade { HOUSE, STREET_WING, INNER_WING, MONUMENT }
const SHELLS := ["ochre","celadon","rose","chalk","pearl","cream"]
const STREET_LABELS := {
	"Калашниковский проспект":Vector2(313,-360.99),
	"Матисов переулок":Vector2(-429.5,-332.5), "Заводская улица":Vector2(-453,-346),
	"Перевозная улица":Vector2(-467,-318), "набережная реки Пряжки":Vector2(-418,-336),
	"9-я линия В.О.":Vector2(-563.602,-530.024), "8-я линия В.О.":Vector2(-560.167,-531.398),
	"11-я линия В.О.":Vector2(-607.241,-512.569), "10-я линия В.О.":Vector2(-603.805,-513.943),
	"12-я линия В.О.":Vector2(-653.228,-511.406),
	"13-я линия В.О.":Vector2(-656.979,-509.906),
	"14-я линия В.О.":Vector2(-700.580,-503.236),
	"15-я линия В.О.":Vector2(-704.331,-501.735),
	"Николаевская набережная":Vector2(-647.676,-427.465),
	"Камская улица":Vector2(-721.211,-611.303),
	"16-я линия В.О.":Vector2(-739.326,-473.736),
	"17-я линия В.О.":Vector2(-743.207,-472.184),
	"18-я линия В.О.":Vector2(-786.307,-464.637),
	"19-я линия В.О.":Vector2(-790.188,-463.085),
	"20-я линия В.О.":Vector2(-821.403,-425.827),
	"21-я линия В.О.":Vector2(-825.284,-424.274),
	"Большой проспект В.О.":Vector2(-570.426,-492.829),
	"Средний проспект В.О.":Vector2(-596.840,-558.864),
	"Малый проспект В.О.":Vector2(-620.564,-618.174),
	"Невский проспект · за Знаменской площадью":Vector2(256,-356.5),
	"Гончарная улица":Vector2(276,-320.09), "Полтавская улица":Vector2(311.5,-330),
	"1-я Рождественская улица":Vector2(245,-372.88), "2-я Рождественская улица":Vector2(269,-394.11),
	"Университетская набережная":Vector2(-359,-528), "Биржевая площадь":Vector2(-290,-599),
	"набережная Екатерининского канала":Vector2(3,-545), "Сенатская площадь":Vector2(-275,-467),
	"Галерная улица":Vector2(-324,-420), "Ново-Исакиевская улица":Vector2(-314,-386),
	"Тучкова набережная":Vector2(-330,-650),
	"Пантелеймоновская улица":Vector2(115,-559), "Симеоновская улица":Vector2(122,-521.2),
	"Владимирский проспект":Vector2(143,-381), "Знаменская улица":Vector2(192,-501),
	"Гагаринская набережная":Vector2(102,-642.08), "Литейный проспект":Vector2(136,-581),
	"1-я линия В.О.":Vector2(-392.1,-578), "Кадетская линия В.О.":Vector2(-388.4,-578),
	"Миллионная улица":Vector2(-28,-603), "Думская улица":Vector2(7,-410),
	"Михайловская улица":Vector2(21.85,-460),
	"Почтамтская улица":Vector2(-309,-365), "Малая Морская улица":Vector2(-225,-365),
	"Конногвардейский бульвар":Vector2(-322,-403), "Исаакиевская площадь":Vector2(-269,-369),
	"набережная реки Мойки":Vector2(-248,-337)
}


var address_edges: Array = []
var survey: Dictionary = Survey.data
@onready var island_landmarks := IslandLandmarks.new(self)
@onready var island_residential = Residential.new(survey.get("estate_shores",[]))
var front_doors: Array[Transform3D] = []
var court_floors: Array[Transform3D] = []
var southern_roads: Array[Transform3D] = []
const Agent = preload("res://scripts/systems/traffic_agent.gd")
const Coach = preload("res://scripts/vehicles/horse_carriage.gd")


func _height(_x: float,_z: float) -> float:
	return 0.0


func _ready() -> void:
	_prepare_palette()
	_relocate()
	_ground_plan()
	preload("res://scripts/world/nevsky_avenue.gd").new().island_crossing(self,survey.bridge,get_parent().paving,finishes.flags)
	# Match by plan coordinates, not by the generated order of the lots.
	var addresses := {}
	for key in AddressBook.data.nevsky:
		var point: Array = AddressBook.data.nevsky[key].center
		addresses[Vector2i(roundi(point[0]),roundi(point[1]))] = key
	for i in int(survey.core_lots):
		var lot: Array = survey.lots[i]
		if lot.slice(0,2) == survey.replaced_island_house:
			# Consume the original 15 m non-shop house's palette and
			# sign draws so unrelated facades retain their seeded finishes.
			rng.randi()
			if rng.randf()<.32:
				rng.randi()
			continue
		var osm: String = addresses.get(Vector2i(roundi(lot[0]),roundi(lot[1])),"")
		if osm in ["1028087","1588865"]:
			_house(lot,"rose",Facade.MONUMENT)
		else:
			_house(lot,"",Facade.HOUSE,"АПТЕКА" if osm == "102305449" else "")
	for i in int(survey.core_courts):
		_court(survey.courts[i])
	_summer_quarter()
	_monuments()
	_modern_sites()
	preload("res://scripts/world/capital1899/delta_architecture.gd").new(self).build()
	_southern_links()
	_east_courts()
	_expand_quarters()
	_street_life()
	frame = Transform3D.IDENTITY
	_flush()


# Retain the original RNG sequence through the last campaign courtyard.
# The expanded districts have their own per-coordinate palette: a later
# extension cannot reshuffle either its neighbours or the southern town.
func _expand_quarters() -> void:
	var core_seed := rng.seed
	var core_state := rng.state
	preload("res://scripts/world/capital1899/center_extension.gd").new().build(self)
	preload("res://scripts/world/capital1899/novo_admiralty.gd").new().build(self)
	preload("res://scripts/world/capital1899/salny_buyan.gd").new().build(self)
	rng.seed = core_seed
	rng.state = core_state
	for i in range(int(survey.core_lots),survey.lots.size()):
		var lot: Array = survey.lots[i]
		rng.seed = hash(Vector2i(roundi(lot[0]*1000),roundi(lot[1]*1000)))
		if lot.size()>6 and lot[6] == "academy_press":
			preload("res://scripts/world/capital1899/academy_press.gd").build(self,lot)
			continue
		_house(lot,lot[6] if lot.size()>6 else "",Facade.HOUSE,lot[7] if lot.size()>7 else "")
	for i in range(int(survey.core_courts),survey.courts.size()):
		var lot: Array = survey.courts[i]
		rng.seed = hash(Vector2i(roundi(lot[0]*1000),roundi(lot[1]*1000)))
		if lot.size()>10 and lot[10]=="maslennikov":
			preload("res://scripts/world/capital1899/maslennikov_house.gd").build(self,lot)
		else:
			_court(lot)
	preload("res://scripts/world/capital1899/alexandrinsky.gd").build(self,survey.alexandrinsky)
	preload("res://scripts/world/capital1899/vasily_fire_station.gd").build(self,survey.fire_station)
	preload("res://scripts/world/capital1899/nativity_parish.gd").build(self,survey.peski_church,survey.peski_church_fence)
	rng.seed = core_seed
	rng.state = core_state


func _prepare_palette() -> void:
	rng.seed = 189705
	_begin_compound()
	_palette()
	Residential.prepare_roof(self)
	for spec in [["ochre","d3ae77"],["celadon","92a69a"],["rose","c39580"],["chalk","dfd6bf"],
			["pearl","a7ada9"],["cream","e2ca95"]]:
		finishes[spec[0]] = Finish.make(Color(spec[1]),Finish.Finish.PLASTER)
	finishes.trim = Finish.make(Color("e5dac0"),Finish.Finish.CUT_STONE)
	finishes.gold = G.solid_material(Color("d3a449"))
	finishes.boat_gray = Finish.make(Color("b4b1a7"),Finish.Finish.PLASTER)
	finishes.terracotta = G.solid_material(Color("ae684c"))
	finishes.copper = G.solid_material(Color("486960"))
	finishes.panes = Finish.glazing()
	finishes.gravel = Finish.make(Color("918577"),Finish.Finish.GRAVEL)
	finishes.lawn = Finish.make(Color("687654"),Finish.Finish.LAWN)
	finishes.bark = finishes.boards
	finishes.white = finishes.lime
	finishes.far_bark = finishes.boards
	Foliage.new().populate(shapes,finishes)


func _relocate() -> void:
	var city := get_parent()
	var group := city.get_node("Landmarks")
	var admiralty: Vector2 = POSITIONS.Admiralty
	_site(admiralty.x,admiralty.y)
	footprints.append(frame.scaled_local(Vector3(44,1,9)))
	for entry in POSITIONS.keys():
		var target: Vector2 = POSITIONS[entry]
		group.get_node(entry).position = _point(target.x,target.y)
	# Match the orientation of the west portal on the metric survey.
	group.get_node("SaintIsaacsCathedral").rotation_degrees.y = -92.5
	group.get_node("SaintIsaacsCathedral").scale = Vector3.ONE*.8
	group.get_node("SaintIsaacGarden").scale = Vector3.ONE*.69
	city.get_node("PalaceSquarePopulation").position = group.get_node("PalaceSquare").position
	# These borders were authored in global coordinates under a shared detail node.
	for node in group.get_node("SquareDetails").get_children():
		if node is Node3D:
			node.position += Vector3(-130,0,-313) if node.position.z < -180 else Vector3(-221.8,0,-259.4)


func _ground_plan() -> void:
	var river := MeshInstance3D.new()
	river.name = "NevaBasin"
	river.mesh = PlaneMesh.new()
	var west: float = survey.basin_west
	var north: float = survey.basin_north
	river.mesh.size = Vector2(353-west,-290.-north)
	river.position = Vector3((west+353)*.5,-2.65,(north-290.)*.5)
	var water := ShaderMaterial.new()
	water.shader = preload("res://materials/canal_water.gdshader")
	water.set_shader_parameter("river_exposure",.78)
	river.material_override = water
	river.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(river)
	Water.add_at_surface(self,river.position,river.mesh.size)
	_sheet("horizon",-.11,finishes.lawn,Map.Ink.LAND)
	_sheet("land",-.018,finishes.gravel,Map.Ink.LAND)
	_sheet("fort_grass",.012,finishes.lawn,Map.Ink.PARK)
	_sheet("fort_paving",.018,finishes.setts,Map.Ink.SQUARE)
	_sheet("quays",.008,finishes.flags,Map.Ink.SQUARE)
	_sheet("gardens",.014,finishes.lawn,Map.Ink.PARK)
	_sheet("yardstone",.006,finishes.setts,Map.Ink.SQUARE)
	_sheet("lawns",.011,finishes.lawn,Map.Ink.PARK)
	_sheet("plazas",.004,finishes.flags,Map.Ink.SQUARE)
	_sheet("streets",.026,get_parent().paving,Map.Ink.STREET)
	_sheet("peski_crossings",.029,finishes.setts,Map.Ink.STREET,false)
	_sheet("timber_streets",.026,finishes.boards,Map.Ink.STREET)
	_sheet("timber_walks",.105,finishes.boards,Map.Ink.WALK)
	for pier in survey.piers:
		_site(pier[0],pier[1],pier[2])
		_piece("stone",Vector3.DOWN*1.78,Vector3(14,3.3,3.6),false,Vector3.ZERO,"tube",310)
		_piece("flags",Vector3.DOWN*.64,Vector3(14.5,.4,3.8),false,Vector3.ZERO,"tube",310)
	for span in survey.girders:
		var a := Vector3(span[0],0,span[1])
		var b := Vector3(span[2],0,span[3])
		frame = Transform3D(Basis.looking_at(b-a),(a+b)*.5)
		_piece("iron",Vector3.DOWN*.3,Vector3(12.4,.58,a.distance_to(b)+.4),false,Vector3.ZERO,"box",340)
	frame = Transform3D.IDENTITY
	_sheet("walks",.105,finishes.flags,Map.Ink.WALK)
	_kerbs()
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
	for line in survey.timber_rails:
		_edge(line,true,true)
	ChainBridge.new(self).build()


func _sheet(key: String,y: float,mat: Material,ink: int,collide := true) -> void:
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
	# Preserve the triangle stream and wet world-space shading, but share
	# identical corners within each continuously visible ground surface.
	st.index()
	var part := MeshInstance3D.new()
	part.name = key.capitalize()
	part.mesh = st.commit()
	part.material_override = mat
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	part.set_meta(&"map_ink",ink)
	add_child(part)
	if key == "horizon" or not collide:
		return
	var hit := CollisionShape3D.new()
	hit.shape = part.mesh.create_trimesh_shape()
	solid.add_child(hit)


# The collision surface is the continuous footway. Individual stone joints
# are visual only, so wheels and feet never catch on a block corner.
func _kerbs() -> void:
	for line in survey.kerbs:
		for i in range(1,line.size()):
			var a := Vector3(line[i-1][0],0,line[i-1][1])
			var b := Vector3(line[i][0],0,line[i][1])
			var length := a.distance_to(b)
			if length < .035:
				continue
			var count := maxi(1,roundi(length/1.35))
			frame = Transform3D(Basis.looking_at(b-a),a)
			var span := length/count
			for j in count:
				var z := -(j+.5)*span
				_piece("stone",Vector3(0,.044,z),Vector3(.24,.138,span-.012),false,Vector3.ZERO,"box",66)
	frame = Transform3D.IDENTITY


func _edge(line: Array,bridge: bool,timber := false) -> void:
	for i in range(1,line.size()):
		var a := Vector3(line[i-1][0],0,line[i-1][1])
		var b := Vector3(line[i][0],0,line[i][1])
		var span := a.distance_to(b)
		if span < .18:
			continue
		frame = Transform3D(Basis.looking_at(b-a),(a+b)*.5)
		if timber:
			# A wooden handrail and rub strip, not another masonry quay.
			_piece("boards",Vector3.DOWN*.18,Vector3(.54,.54,span+.18),true)
			for height in [.26,.92]:
				_piece("boards",Vector3.UP*height,Vector3(.18,.16,span+.11),true)
			var posts := ceili(span/2.1)
			for j in posts:
				var pos := span*(float(j)/posts-.5)
				_piece("boards",Vector3(0,.52,pos),Vector3(.21,1.08,.21),false,Vector3.ZERO,"box",115)
			continue
		var chain := bridge and span>13 and ChainBridge.is_chain_rail(survey.garden_spans[1],frame.origin)
		var lower := .58 if bridge else 3.25
		_piece("boards" if chain else "stone",Vector3.DOWN*lower*.5,Vector3(.54,lower,span+.18),true)
		_piece("boards" if chain else "flags",Vector3.UP*.13,Vector3(.66,.27,span+.12))
		_piece("iron",Vector3.UP*.92,Vector3(.14,.11,span+.05),true)
		var count := ceili(span/2.5)
		for j in count:
			var z := span*(float(j)/count-.5)
			_piece("iron" if chain else "stone",Vector3(0,.52,z),Vector3(.41,1.08,.41),false,Vector3.ZERO,"box",110)
			for k in range(1,5):
				_piece("iron",Vector3(0,.58,z+span*k/(count*5.)),Vector3(.047,.69,.047),false,Vector3.ZERO,"box",62)
		if bridge and span>13 and not chain:
			for j in range(1,ceili(span/14)):
				_piece("stone",Vector3(0,-1.7,j*14-span*.5),Vector3(1.7,3.2,2.4))
	frame = Transform3D.IDENTITY


func _court(lot: Array, castle := false) -> void:
	var w: float = lot[2]
	var d: float = lot[3]
	var yaw: float = lot[4]
	var floors := int(lot[5])
	var kind := 3 if castle else int(lot[6])
	var thickness := 4.1
	_site(lot[0],lot[1],yaw)
	var yard := frame
	var tint: String = "rose" if castle else ["pearl","celadon","brick","cream"][kind]
	var gap := 4.4
	var wing := (w-gap)*.5
	# Refit a street wing without changing its seeded sign draw or the
	# finishes of all the following houses in the generation stream.
	var sign_span := (float(lot[7])-gap)*.5 if lot.size()>7 else wing
	var z := (d-thickness)*.5
	var side_floors := int(lot[8]) if lot.size()>8 else floors
	var rear_floors := int(lot[9]) if lot.size()>9 else floors
	var ratkov: bool = lot.size()>10 and lot[10]=="ratkov"
	for signum in [-1,1]:
		var start := yard * Vector3(signum*(w+gap)*.25,0,z)
		var street_lot := [start.x,start.z,wing,thickness,yaw,floors]
		var shop := ""
		if ratkov:
			street_lot.append_array(["ratkov",signum])
			shop = "ПОЛОТНО" if signum<0 else "МОДЫ"
		_house(street_lot,tint,Facade.STREET_WING,shop,sign_span)
		var side := yard * Vector3(signum*(w-thickness)*.5,0,0)
		_house([side.x,side.z,d-2*thickness,thickness,yaw-signum*PI/2,side_floors],tint,Facade.INNER_WING)
	var back := yard * Vector3(0,0,-z)
	_house([back.x,back.z,w,thickness,yaw,rear_floors],tint,Facade.INNER_WING)
	frame = yard
	var h := floors*3.23+.52
	_piece(tint,Vector3(0,(h+3.45)*.5,z),Vector3(gap,h-3.45,thickness),true)
	# The two street wings and the intervening vault share one ridge.
	_piece("slate",Vector3(0,h,z),Vector3(w+.24,.84,thickness+.24),false,Vector3.ZERO,Residential.ROOF,310)
	_piece("trim",Vector3(0,h-.29,z),Vector3(gap,.32,thickness+.3))
	for level in range(1,floors):
		for face in [d*.5+.09,d*.5-thickness-.09]:
			_piece("trim",Vector3(0,1.94+level*3.23,face),Vector3(1.66,2.1,.17),false,Vector3.ZERO,"box",115)
			_piece("panes",Vector3(0,1.94+level*3.23,face),Vector3(1.4,1.88,.21),false,Vector3.ZERO,"box",115)
	Vault.build(self,"court_vault",tint,z,gap,thickness,1.98,1.38,3.45)
	for side in [-1,1]:
		_piece("stone",Vector3(side*2.15,1,z),Vector3(.31,2,thickness+.34),true)
	var floor_pose := yard.scaled_local(Vector3(w-.2,1,d-.2))
	court_floors.append(floor_pose)
	_piece(["setts","soil","boards","flags"][kind],Vector3(0,-.041,0),Vector3(w-.2,.11,d-.2),true)
	if castle:
		frame = Transform3D.IDENTITY
		return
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
				_piece("burnt",Vector3(-corner.x+i*.94,.64,corner.z),Vector3(.88,1.28,.88),true,Vector3.ZERO,"tube")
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
			_piece("stone",Vector3(-corner.x*.48,.44,corner.z),Vector3(1.7,.88,1.7),true,Vector3.ZERO,"tube")
	frame = Transform3D.IDENTITY


# All lots, including the station, advance the same palette stream.
func _register_lot(x: float, z: float, w: float, d: float, angle: float, stamp := true) -> String:
	_site(x,z,angle)
	if stamp:
		footprints.append(frame.scaled_local(Vector3(w,1,d)))
	var wall: String = SHELLS[rng.randi()%SHELLS.size()]
	if (z > -352 or x>145 or z < -740) and rng.randf()<.58:
		wall = "burnt" if rng.randf()<.5 else "brick"
	return wall


func _house(lot: Array, tint := "", facade := Facade.HOUSE, shop_title := "", sign_span := 0.) -> void:
	var monument := facade == Facade.MONUMENT
	var wing := facade == Facade.STREET_WING or facade == Facade.INNER_WING
	var x: float = lot[0]
	var z: float = lot[1]
	var w: float = lot[2]
	var d: float = lot[3]
	var floors := int(lot[5])
	var h := 3.23*floors+.52
	var wall := _register_lot(x,z,w,d,lot[4])
	var base := frame
	if not tint.is_empty():
		wall = tint
	var frontage := facade == Facade.HOUSE or facade == Facade.STREET_WING
	var shop := frontage and absf(z+487-(x+208)*.23077)<27 and x>-190 and x<182 and w>=7 and w<27
	if frontage and lot.size()>7 and not shop_title.is_empty():
		shop = true
	var island: String = "" if monument else island_residential.district(Vector2(x,z))
	if not island.is_empty():
		# Advance the original facade RNG even though the island work is
		# selected by coordinates. Houses beyond the survey stay identical.
		var sign_title := ""
		if shop or (frontage and maxf(w,sign_span)>15 and rng.randf()<.32):
			sign_title = ["КНИГИ","ЧАЙ И КОФЕ","БУЛОЧНАЯ","МОДЫ","СУКНА","АПТЕКА"][rng.randi()%6]
		wall = island_residential.shell(island,lot,wall,not wing)
		_piece(wall,Vector3.UP*(h*.5-.09),Vector3(w,h+.27,d),true,Vector3.ZERO,"box",310)
		island_residential.build(self,lot,island,wall,frontage,wing,shop_title if not shop_title.is_empty() else sign_title,facade==Facade.STREET_WING)
		return
	_piece(wall,Vector3.UP*(h*.5-.09),Vector3(w,h+.27,d),true,Vector3.ZERO,"box",310)
	_piece("stone",Vector3.UP*.36,Vector3(w+.14,.81,d+.15))
	_piece("trim",Vector3.UP*(h-.29),Vector3(w+.44,.32,d+.48))
	if facade!=Facade.STREET_WING:
		var short := minf(w,d)
		var rise := minf(1.95,short*.18)
		var overhang := .19 if wing else .39
		var size := Vector3(maxf(w,d)+overhang,rise,short+overhang)
		var turn := PI*.5 if d>w else 0.
		_piece("slate",Vector3.UP*(h+.01),size,false,Vector3.UP*turn,Residential.ROOF,300)
	_piece("brick",Vector3(.29*w,h+1.14,0),Vector3(.88,2.8,.72))
	for side in 4:
		if wing and side%2: continue
		frame = base.rotated_local(Vector3.UP,side*PI/2)
		var length := w if side%2==0 else d
		var plane := (d if side%2==0 else w)*.5
		var face := plane
		var bays := maxi(2,roundi(length/2.85))
		for j in bays:
			var u := (float(j)+.5)*length/bays-length*.5
			# The bend at the 1874–76 Ratkov-Rozhnov house is flanked
			# by two projecting rectangular bays beside its arch. Carry
			# the actual window meshes with them; no relief over glass.
			var projecting: bool = side==0 and facade==Facade.STREET_WING and lot.size()>7 and lot[6]=="ratkov" and j==(0 if lot[7]>0 else bays-1)
			if projecting:
				_ratkov_bay(u,plane,length/bays,h,wall)
			for floor_no in floors:
				face = plane+.34 if projecting and floor_no>0 else plane
				var entry := side==0 and floor_no==0 and j==bays/2
				var y := 1.94+floor_no*3.23
				if wing and floor_no>0 and (facade == Facade.INNER_WING or side!=0):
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
					front_doors.append(frame.translated_local(Vector3(u,0,face)))
					_piece("boards",Vector3(u,1.36,face+.08),Vector3(1.67,2.79,.15))
					_piece("iron",Vector3(u,1.4,face+.17),Vector3(.07,2.69,.06),false,Vector3.ZERO,"box",72)
				else:
					_piece("trim",Vector3(u,y,face+.045),Vector3(1.44,2.1,.12),false,Vector3.ZERO,"box",122)
					_piece("panes",Vector3(u,y,face+.125),Vector3(1.17,1.88,.07),false,Vector3.ZERO,"box",163)
					_piece("boards",Vector3(u,y,face+.18),Vector3(.055,1.94,.04),false,Vector3.ZERO,"box",76)
					_piece("boards",Vector3(u,y+.32,face+.18),Vector3(1.22,.067,.04),false,Vector3.ZERO,"box",76)
				if side==0:
					_piece("trim",Vector3(u,y+1.12,face+.16),Vector3(1.7,.14,.35),false,Vector3.ZERO,"box",95)
		face = plane
		if side==0:
			_piece("trim",Vector3(0,3.51,face+.14),Vector3(w,.2,.3))
			if not monument and floors>=3 and w>14 and not wall in ["brick","burnt"]:
				var cx := (float(bays/2)+.5)*length/bays-length*.5
				_piece("trim",Vector3(cx,3.98,face+.72),Vector3(4.4,.21,1.56),false,Vector3.ZERO,"box",103)
				_piece("iron",Vector3(cx,4.99,face+1.4),Vector3(4.35,.09,.09),false,Vector3.ZERO,"box",85)
				for k in 15:
					_piece("iron",Vector3(cx-2.1+k*.3,4.51,face+1.4),Vector3(.06,.98,.06),false,Vector3.ZERO,"box",64)
				for s in [-1,1]:
					_piece("iron",Vector3(cx+s*2.08,4.99,face+.7),Vector3(.09,.09,1.44),false,Vector3.ZERO,"box",85)
					_piece("stone",Vector3(cx+s*1.52,3.62,face+.68),Vector3(.31,.28,1.3),false,Vector3(-.44,0,0),"box",85)
			_piece("iron",Vector3(-w*.5+.38,h*.5,face+.29),Vector3(.13,h,.13),false,Vector3.ZERO,"tube",85)
			if shop or (frontage and maxf(w,sign_span)>15 and rng.randf()<.32):
				var title: String = ["КНИГИ","ЧАЙ И КОФЕ","БУЛОЧНАЯ","МОДЫ","СУКНА","АПТЕКА"][rng.randi()%6]
				_sign(title if shop_title.is_empty() else shop_title,Vector3(0,3.37,face+.37),6)
			if not wall in ["brick","burnt"]:
				for s in [-1,1]:
					_piece("trim",Vector3(s*(w*.5-.23),h*.5,face+.13),Vector3(.42,h,.25))
	frame = Transform3D.IDENTITY


func _ratkov_bay(x: float, z: float, width: float, height: float, wall: String) -> void:
	var span := width-.82
	_piece(wall,Vector3(x,(height+3.62)*.5,z+.155),Vector3(span,height-3.62,.37))
	_piece("trim",Vector3(x,height-.29,z+.39),Vector3(span+.23,.32,.5))
	_piece("slate",Vector3(x,height,z+.36),Vector3(span+.3,.27,.54))
	for side in [-1,1]:
		_piece("trim",Vector3(x+side*(span*.5-.09),(height+3.62)*.5,z+.38),Vector3(.17,height-3.62,.13))
	for level in [1,2]:
		var sill: float = level*3.23+.72
		_piece("stone",Vector3(x,sill,z+.81),Vector3(span,.16,1.14),false,Vector3.ZERO,"box",106)
		_piece("iron",Vector3(x,sill+1,z+1.33),Vector3(span,.065,.09),false,Vector3.ZERO,"box",87)
		for edge in [-1,1]:
			_piece("iron",Vector3(x+edge*span*.48,sill+1,z+.85),Vector3(.06,.07,1),false,Vector3.ZERO,"box",87)
		for j in 9:
			_piece("iron",Vector3(x+(j-4)*span*.12,sill+.5,z+1.33),Vector3(.047,1,.047),false,Vector3.ZERO,"box",64)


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


func _summer_quarter() -> void:
	var marble: Array = survey.palaces[0]
	_house(marble,"pearl",Facade.MONUMENT)
	_site(marble[0],marble[1],marble[4])
	# Fit the order to the narrower plot, clear of the Winter Canal.
	var width: float = marble[2]
	var bays := roundi(width/2.85)
	for side in [-1,1]:
		var face: float = side*(marble[3]*.5+.25)
		_piece("stone",Vector3(0,.53,face),Vector3(width+.4,1.1,.38))
		_piece("trim",Vector3(0,3.38,face),Vector3(width+.6,.38,.55))
		for i in bays+1:
			var x := (float(i)/bays-.5)*(width-.45)
			_piece("rose",Vector3(x,6.52,face),Vector3(.56,5.94,.39))
			_piece("trim",Vector3(x,9.42,face),Vector3(.84,.34,.64))
		for i in int(width)+1:
			_piece("trim",Vector3(i-width*.5,10.64,face),Vector3(.18,1,.18))
		_piece("trim",Vector3(0,11.1,face),Vector3(width+.5,.18,.31))
	var palace: Array = survey.palaces[1]
	_house(palace,"cream",Facade.MONUMENT)
	_site(palace[0],palace[1])
	for side in [-1,1]:
		for i in 4:
			_piece("ochre",Vector3((i-1.5)*2.75,3.58,side*4.68),Vector3(1.38,.73,.19),false,Vector3.ZERO,"sack")
	_piece("gold",Vector3.UP*9,Vector3(.09,3,.09))
	_piece("gold",Vector3(.39,10.12,0),Vector3(.83,.41,.09))
	# Benches face the cross alleys, clear of the long paths.
	for x in [33,41]:
		for z in [-607,-594]:
			_site(x,z)
			for leg in [-.78,.78]:
				_piece("iron",Vector3(leg,.27,0),Vector3(.1,.54,.48))
			_piece("boards",Vector3(0,.52,0),Vector3(2.2,.11,.52),true)
			_piece("boards",Vector3(0,.84,-.23),Vector3(2.2,.47,.09),false,Vector3(-.12,0,0))
	# North grille, with an opening on the long alley.
	_site(25.8,-637)
	for i in 11:
		var x := i*2.15
		_piece("stone",Vector3(x,1.35,0),Vector3(.46,2.7,.46),true,Vector3.ZERO,"tube")
		_piece("gold",Vector3(x,2.87,0),Vector3(.4,.55,.4),false,Vector3.ZERO,"sack")
		if i == 1 or i == 10:
			continue
		_piece("stone",Vector3(x+1.075,.18,0),Vector3(2.15,.36,.38),true)
		for y in [.48,2.2]:
			_piece("iron",Vector3(x+1.075,y,0),Vector3(2.15,.09,.09),y>2)
		for j in range(1,9):
			var u := x+j*2.15/9
			_piece("iron",Vector3(u,1.41,0),Vector3(.047,2.15,.047),false,Vector3.ZERO,"box",65)
			_piece("gold",Vector3(u,2.52,0),Vector3(.1,.23,.1),false,Vector3.ZERO,"stack",65)
	# Engineers' Castle, south gate and the church spire on the west wing.
	var castle: Array = survey.palaces[2]
	_court(castle,true)
	_site(castle[0],castle[1])
	for x in [-5.4,-3.15,3.15,5.4]:
		_column(Vector3(x,0,11.52),9.78,.74)
	_pediment(13,9.98,11.52)
	_piece("rose",Vector3(-9.95,11,0),Vector3(4.4,4,5))
	_piece("copper",Vector3(-9.95,13,0),Vector3(5,5,5),false,Vector3.ZERO,"sack")
	_spire(Vector3(-9.95,15,0),8)
	frame = Transform3D.IDENTITY


func _monuments() -> void:
	var sculpture := preload("res://scripts/world/landmark_sculpture.gd").new()
	var peter := G.group(self,"Peter",Vector3(-275,0,-475))
	var rider := G.mesh_part(peter,"Horseman",Vector3(0,3.8,0),sculpture.horse_and_rider(),finishes.copper)
	rider.scale = Vector3.ONE*1.88
	rider.rotation.y = 2.65
	_site(-275,-475,.45)
	_piece("stone",Vector3.UP*1.45,Vector3(7,4.84,4.9),true,Vector3(0,0,.24),"sack")
	shapes.angel = sculpture.angel()
	shapes.statue = sculpture.roof_figure()
	var profiles := preload("res://scripts/world/capital1899/elevation_profiles.gd").new()
	shapes.nevsky_arch = profiles.arcade()
	shapes.baroque_attic = profiles.attic()
	shapes.rostrum = profiles.prow()
	shapes.river_figure = profiles.river_figure()
	preload("res://scripts/world/capital1899/historic_architecture.gd").new(self).build()
	# Two tiers over the walkable Sukhonnaya Line.
	_house([30,-399.38,34,21,PI-atan(3.0/13),2],"",Facade.MONUMENT)
	_site(30,-399.38,PI-atan(3.0/13))
	preload("res://scripts/world/capital1899/central_places.gd").new(self).build_gostiny(2.4)
	# Exchange and paired rostral columns.
	# Keep the original monument wall-colour draw in the city seed stream.
	rng.randi()
	island_landmarks.build_exchange()
	# Stand clear of the terminal portico shafts and the two warehouses.
	for z in [-610,-587]:
		_site(-273,z)
		footprints.append(frame.scaled_local(Vector3(3.5,1,3.5)))
		island_landmarks.build_rostral_column()
	preload("res://scripts/world/capital1899/nikolaevsky_station.gd").new(self).build()
	for s in [-1,1]:
		for t in [-1,1]:
			var p: Vector3 = Vector3(104,0,-415)+Vector3(1,0,.231).normalized()*s*10.8+Vector3(-.231,0,1).normalized()*t*11.85
			_site(p.x,p.z,-atan(.231))
			_piece("stone",Vector3.UP*1.28,Vector3(2.3,2.65,1.62),true)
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
	for z in [-349.,-345.6,-342.2]:
		_site(-59.6,z)
		_piece("boards",Vector3.UP*.56,Vector3(5,1.14,1.7),true)
		# A compact market row: paired sheet-metal pitches and a glazed
		# transom above the open stalls, not copies of Kitner's full halls.
		for side in [-1,1]:
			_piece("iron",Vector3(side*2.33,1.43,0),Vector3(.12,2.86,.13))
			_piece("green",Vector3(0,2.99,side*.77),Vector3(5.8,.12,1.63),false,Vector3(side*.27,0,0))
			_piece("panes",Vector3(0,2.52,side*1.18),Vector3(5.14,.6,.04))
			for y in [2.21,2.84]:
				_piece("iron",Vector3(0,y,side*1.18),Vector3(5.36,.1,.11))
			for j in range(-4,5):
				_piece("iron",Vector3(j*.645,2.52,side*1.18),Vector3(.055,.65,.085),false,Vector3.ZERO,"box",85)
		for j in 6:
			_piece("boards",Vector3(j*.76-1.9,1.33,0),Vector3(.72,.47,1.33))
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
		var lamp := GasFixture.instantiate()
		lamp.position = _point(pt[0],pt[1])
		add_child(lamp)
	for point in survey.trees:
		_tree(point[0],point[1],true,false,205 if point[1]<-700 else 145)
	frame = Transform3D.IDENTITY


func _street_life() -> void:
	for pair in survey.lights + survey.expanded_lights:
		var lamp := GasFixture.instantiate()
		lamp.position = _point(pair[0],pair[1])
		add_child(lamp)
	var lines := [[-198,-478,-157,-469],[-151,-468,-119,-460],[-88,-466,-55,-458],
		[-40,-442,-20,-437],[0,-446,35,-438],[41,-423,83,-413],[123,-417,154,-410],
		[-222,-450,-220,-413],[-144,-420,-116,-389],[-232,-365,-269,-365],
		[-6,-604,-6,-628],[143,-518,143,-547],[-403,-558,-356,-578],
		[-63.4,-347.9,-63.4,-338.5],[162,-372,179,-376]]
	lines.append_array(survey.pedestrians)
	lines.append_array([[125,-168,125,-137],[130,-127,157,-127],[193,-98,193,-135],
		[150,-88,182,-88],[148,-99,148,-124],[130,-151,157,-151],[-268,-359,-270,-368],
		[165,-151,191,-151],[196,-178,196,-154],[97,-144,97,-176],[168,-126,187,-126]])
	# Append after the eleven original campaign routes, not between them.
	lines.append_array(survey.expanded_walks)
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
	for p in [[-194,-484],[82,-421],[84,-418],[66,-378],[40,-354],[22,-350],[15,-356],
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


func map_directory() -> Dictionary:
	var entries := DESTINATIONS.duplicate()
	for spec in survey.fort_buildings:
		var lot: Array = survey.fort_houses[spec[0]]
		entries[spec[2]] = Vector2(lot[0],lot[1])
	var depot: Array = survey.fort_houses[7]
	entries["Артиллерийский цейхгауз · манеж"] = Vector2(depot[0],depot[1])
	for span in survey.north_links:
		if not entries.has(span[0]):
			entries[span[0]] = Vector2(span[1]+span[3],span[2]+span[4])*.5
	for section in [AddressBook.data.sites, AddressBook.data.nevsky, AddressBook.data.peski]:
		for key in section:
			var record: Dictionary = section[key]
			if record.address.is_empty():
				continue
			var point := Vector2(record.center[0],record.center[1])
			var title: String = record.title
			if key == "102305449":
				title += " (с 1904 г. Дом Зингера)"
			var prefix := "" if title.is_empty() else title+" · "
			var period := _period_address(record.address)
			entries[prefix+period] = point
			# Search favours the shortest matching address. Qualify modern
			# aliases so title-only searches return the period address.
			if period != record.address:
				entries[prefix+"современный адрес: "+record.address] = point
			if key == "3107676":
				entries["Позднее «Астория» · "+record.address] = point
			elif key == "49861780":
				entries["Позднее «Англетер» · "+record.address] = point
	entries.merge({
		"Дом Ратьковых-Рожновых · Невский проспект 97":Vector2(264.55,-347.46),
		"Дом Ратьковых-Рожновых · современный адрес: Невский проспект 95":Vector2(264.55,-347.46),
		"проспект Бакунина":STREET_LABELS["Калашниковский проспект"],
		"1-я Советская улица":STREET_LABELS["1-я Рождественская улица"],
		"2-я Советская улица":STREET_LABELS["2-я Рождественская улица"],
		"Невский проспект":Vector2(-59,-453), "Садовая улица":Vector2(69,-457),
		"Екатерининский канал":Vector2(1,-502), "Зимняя канавка":Vector2(-45.4,-613),
		"Зелёный мост":Vector2(-88.58,-459.44), "улица Якубовича":Vector2(-314,-386),
		"Гороховая улица":Vector2(-152,-425), "Вознесенский проспект":Vector2(-184,-387),
		"Дворцовая набережная":Vector2(-92,-626), "Московский вокзал":Vector2(166,-360),
		"Наплавной Дворцовый мост":entries["Дворцовый мост"],"Площадь Восстания":Vector2(166,-378),
		"Благовещенский мост":Vector2(-362,-474.5), "Канал Грибоедова":Vector2(1,-502),
		"Набережная реки Фонтанки":Vector2(89,-539),
		"Литейный мост":entries["Александровский мост"],
		"улица Восстания":STREET_LABELS["Знаменская улица"],
		"набережная Кутузова":STREET_LABELS["Гагаринская набережная"],
		"улица Пестеля":STREET_LABELS["Пантелеймоновская улица"],
		"улица Белинского":STREET_LABELS["Симеоновская улица"],
		"мост Белинского":entries["Симеоновский мост"],
		"Петровский остров":Vector2(-483,-826), "Артиллерийский остров":Vector2(-150,-825),
		"Тучков буян":Vector2(-404,-759), "Заячий остров":Vector2(-154,-754),
		"Васильевский остров":Vector2(-408,-611), "Петербургский остров":Vector2(-224,-844),
		"1-й Адмиралтейский остров":Vector2(-6,-616), "2-й Адмиралтейский остров":Vector2(-113,-535),
		"Казанский остров":Vector2(-49,-430), "Спасский остров":Vector2(18.9,-489),
		"остров Летний Сад":Vector2(37,-605)
	})
	entries["Николаевский вокзал · современный адрес: Невский проспект 85"] = entries["Николаевский вокзал"]
	for title in STREET_LABELS:
		entries[title] = STREET_LABELS[title]
	for label in survey.expansion_destinations:
		entries[label[0]] = Vector2(label[1][0],label[1][1])
	var addresses := {"Зимний дворец":"Дворцовая набережная 38", "Адмиралтейство":"Адмиралтейский проезд 1",
			"Главный штаб":"Дворцовая площадь 10","Казанский собор":"Казанская площадь 2",
			"Гостиный двор":"Невский проспект 35",
			"Петропавловский собор":"Петропавловская крепость 3 литЖ","Биржа":"Биржевая площадь 4",
			"Инженерный замок":"Садовая улица 2","Мраморный дворец":"Миллионная улица 5А"}
	for title in addresses:
		entries[title+" · "+addresses[title]] = entries[title]
		entries.erase(title)
	entries["Исаакиевский собор · Исаакиевская площадь 4"] = POSITIONS.SaintIsaacsCathedral
	entries["Новый Эрмитаж · Дворцовая набережная 34"] = POSITIONS.NewHermitage
	return entries


func _period_address(address: String) -> String:
	return address.replace("Советская улица","Рождественская улица").replace("проспект Бакунина","Калашниковский проспект") \
			.replace("канала Грибоедова","Екатерининского канала") \
			.replace("улица Якубовича","Ново-Исакиевская улица") \
			.replace("набережная Макарова","Тучкова набережная")


func _modern_sites() -> void:
	var builder := Frontages.new()
	var quarter := G.group(self,"CentralFrontages")
	# Keep the new quarter in local coordinates inside the frontage renderer's
	# detail bounds. Addresses and the atlas still use global X/Z.
	var east := G.group(quarter,"EastPeski",Vector3(450,0,-480))
	for key in AddressBook.data.peski:
		var house: Dictionary = AddressBook.data.peski[key]
		var local := house.duplicate(true)
		var rings: Array = local.walls.duplicate()
		rings.append(local.roof)
		for ring in rings:
			for i in range(0,ring.size(),2):
				ring[i] -= east.position.x
				ring[i+1] -= east.position.z
		builder.build_house(east,"Peski"+key,local,2.75*house.levels+.6,house.levels,Color(house.color),true)
		if not house.address.is_empty():
			_address_outline(Frontages.points(house.walls[0]),_period_address(house.address))
	for key in AddressBook.data.sites:
		var record: Dictionary = AddressBook.data.sites[key]
		var height := 3.2*float(record.levels)+.6
		if key == "11284410":
			height = 8.0
		elif key in ["3107676","284113","69741370"]:
			height = 2.25*float(record.levels)+.6
		if record.has("quay_yaw"):
			island_landmarks.build(quarter,key,record)
		else:
			builder.build_house(quarter,"Site"+key,record,height,record.levels,Color(record.color),true)
		var outline := Frontages.points(record.walls[0])
		_address_outline(outline,_period_address(record.address))
	for record in AddressBook.data.nevsky.values():
		var center := Vector2(record.center[0],record.center[1])
		var outline := PackedVector2Array()
		for sign_pair: Vector2 in [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1)]:
			var corner := sign_pair*Vector2(record.width,record.depth)*.5
			outline.append(center+corner.rotated(-record.yaw))
		_address_outline(outline,_period_address(record.address))
	var profiles := preload("res://scripts/world/capital1899/historic_architecture.gd").new(self)
	profiles.resurrection_domes(self,Vector3(17.45,10.2,-537.5),Vector3(.208,.31,.208))
	# Galernaya runs through the Senate and Synod arch on the local Z axis.
	_site(-312,-420,PI/2)
	Vault.build(self,"senate_vault","ochre",0,11.4,6,3.2,3.15,9.95)
	for side in [-1,1]:
		_piece("ochre",Vector3(side*6.13,4.975,0),Vector3(.86,9.95,6),true)
		for face in [-1,1]:
			_piece("trim",Vector3(side*6.13,1.58,face*3.06),Vector3(.86,3.16,.22))
		# Pilasters flank the opening without narrowing the footways.
		_piece("trim",Vector3(side*6.13,6.36,3.12),Vector3(.65,6.3,.32))
		_piece("chalk",Vector3(side*6.13,9.43,3.17),Vector3(.9,.35,.55))
		_piece("copper",Vector3(side*1.04,10.94,2.1),Vector3.ONE*1.16,false,Vector3(0,-side*.38,0),"statue")
	_piece("trim",Vector3.UP*10.1,Vector3(13.45,.42,6.45))
	_piece("trim",Vector3(0,10.61,2.14),Vector3(5.1,.64,1.64))
	_piece("chalk",Vector3(0,9.57,3.09),Vector3(13.1,.18,.38))
	_piece("trim",Vector3(0,6.62,3.16),Vector3(.64,.56,.24))
	for i in 23:
		_piece("chalk",Vector3((i-11)*.54,9.78,3.12),Vector3(.28,.26,.28))
	for i in 5:
		var x := (i-2)*2.12
		_piece("trim",Vector3(x,8.15,3.04),Vector3(1.7,1.86,.19))
		_piece("panes",Vector3(x,8.15,3.15),Vector3(1.36,1.57,.08))
		_piece("chalk",Vector3(x,8.15,3.21),Vector3(.065,1.58,.08))
		_piece("chalk",Vector3(x,8.4,3.21),Vector3(1.39,.07,.08))
	# Follow the oblique eastern end of the riding hall.
	_site(-307.55,-393.49,PI/2+.12)
	for i in 8:
		_column(Vector3((i-3.5)*.51,0,0),7.8,.26)
	_piece("trim",Vector3(0,7.88,-.36),Vector3(4.3,.36,1.32))
	_pediment(4.25,8.05,0)
	_site(-269,-318.5,PI)
	for i in 8:
		_column(Vector3((i-3.5)*1.44,0,0),9.8,.72)
	_piece("trim",Vector3.UP*10,Vector3(12,.6,1.4))
	_hanging_garden()
	preload("res://scripts/world/capital1899/central_places.gd").new(self).build()


# OSM way 67548566 shares the four corners of the Small Hermitage court.
# The planted terrace spans the lower gallery, below the surrounding roofs.
func _hanging_garden() -> void:
	var record: Dictionary = AddressBook.data.sites["1067948"]
	var ring := Frontages.points(record.walls[1])
	var ends := [Vector2.ZERO,Vector2.ZERO]
	for pt in ring:
		ends[0 if pt.y < record.center[1] else 1] += pt*.5
	var south: Vector2 = ends[1]-ends[0]
	var center: Vector2 = (ends[0]+ends[1])*.5
	_site(center.x,center.y,atan2(south.x,south.y))
	var span := south.length()
	_piece("flags",Vector3(0,4.1,0),Vector3(2.58,.36,span+.06),true)
	for side in [-1,1]:
		for i in 4:
			var z := (i-1.5)*span/4
			_piece("lawn",Vector3(side*.62,4.32,z),Vector3(.73,.09,span/4-.42))
			for j in 3:
				_piece("lawn",Vector3(side*.62,4.57,z+j-.99),Vector3(.52,.56,.52),false,Vector3.ZERO,"tube")
	frame = Transform3D.IDENTITY


func _address_outline(outline: PackedVector2Array, address: String) -> void:
	var bounds := Rect2(outline[0],Vector2.ZERO)
	for point in outline:
		bounds = bounds.expand(point)
	address_edges.append([bounds.grow(4),outline,address])


func address_at(point: Vector2) -> String:
	var nearest := 4.
	var label := ""
	for row in address_edges:
		if not row[0].has_point(point):
			continue
		var outline: PackedVector2Array = row[1]
		for i in outline.size():
			var distance := point.distance_to(Geometry2D.get_closest_point_to_segment(point,outline[i-1],outline[i]))
			if distance < nearest:
				label = row[2]
				nearest = distance
	return label
