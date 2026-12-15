extends Node3D
## Separate metric district. Never starts the story or writes a city record.

const G = preload("res://scripts/world/district_geometry.gd")
const S = preload("res://scripts/world/district_surfaces.gd")
const Vegetation = preload("res://scripts/world/district_vegetation.gd")
const Frontages = preload("res://scripts/world/isaac1899/frontages.gd")
const Plan = preload("res://scripts/ui/district_map_plan.gd")
const Period = preload("res://scripts/ui/period_theme.gd")
const Horse = preload("res://scripts/vehicles/riding_horse.gd")
const LAMP = preload("res://scenes/world/props/gas_lamp.tscn")
const BENCH = preload("res://scenes/world/props/wooden_bench.tscn")
const DATA = preload("res://scripts/world/isaac1899/plan.json")
const BOUNDS := Rect2(-145,-422,275,518)

var granite := S.make(Color("a39586"), S.Finish.QUAY_STONE)
var brass := S.make(Color("43584d"), S.Finish.BRONZE)
var preferences := preload("res://scripts/ui/game_preferences.gd").new()
var driving := preload("res://scripts/vehicles/district_driving.gd").new()
var riding := preload("res://scripts/vehicles/district_riding.gd").new()
var hint := Label.new()
@onready var player := $PlayerSpawn/Player


func _ready() -> void:
	preferences.load_values()
	preferences.prepare_render_features(get_tree().root)
	if RenderingServer.get_current_rendering_method() == "gl_compatibility":
		# The GLES renderer does not supply the half-resolution cloud pass.
		var env: Environment = $Lighting/WorldEnvironment.environment
		var sky := env.sky.sky_material as ShaderMaterial
		sky.shader = preload("res://scripts/world/isaac1899/sky.gdshader")
		env.tonemap_exposure = .78
	_ground()
	Frontages.new().build(G.group(self,"Houses"), DATA.data.buildings)
	_landmarks()
	_garden()
	$Lighting.index_street_lamps(self)
	_exploration()
	_interface()


func map_features() -> Dictionary:
	return {
		"bounds": BOUNDS,
		"sites": {
			"Исаакий": Vector2(1,2), "Медный всадник": Vector2(DATA.data.peter[0], DATA.data.peter[1]),
			"Сенат": Vector2(-119,-329), "Синод": Vector2(-115,-227),
			"Манеж": Vector2(-136,-112), "Дом Мятлевых": Vector2(-117,85),
			"Дом Зубова": Vector2(-118,-6), "Дом Лобанова-Ростовского": Vector2(105,18)
		},
		"labels": {
			"Адмиралтейская наб.": Vector2(36,-387), "Галерная": Vector2(-119,-280),
			"Площадь Петра Первого": Vector2(21,-305), "Александровский сад": Vector2(32,-178),
			"Новая Исаакиевская": Vector2(-114,-70), "Адмиралтейский пр.": Vector2(24,-74),
			"Малая Морская": Vector2(29,82), "Почтамтская": Vector2(-113,59)
		}
	}


func _ground() -> void:
	var bank := G.group(self,"Quay",Vector3(0,0,-410))
	bank.rotation.y = -.056
	G.box(bank,"SquareGround",Vector3(0,-1.7,370),Vector3(1450,3.4,740),
			S.make(Color("ab9b85"),S.Finish.GRAVEL),true)
	G.box(bank,"Parapet",Vector3(0,.52,.45),Vector3(530,1.04,.8),granite,true)
	G.box(bank,"Coping",Vector3(0,1.07,.45),Vector3(530,.14,.94),granite)
	var water := ShaderMaterial.new()
	water.shader = preload("res://materials/canal_water.gdshader")
	water.set_shader_parameter("river_exposure",1.0)
	var river := PlaneMesh.new()
	river.size = Vector2(1800,410)
	G.mesh_part(bank,"Neva",Vector3(0,-2.6,-205),river,water)
	preload("res://scripts/world/water_death_zone.gd").add_at_surface(bank,Vector3(0,-2.6,-205),river.size)
	var university := G.group(self,"University",Vector3(0,0,-699))
	university.rotation.y = -.16
	G.box(university,"UniversityGround",Vector3(0,-1.8,-210),Vector3(1300,3.6,420),granite)
	var cobble := ShaderMaterial.new()
	cobble.shader = preload("res://materials/cobblestone.gdshader")
	Frontages.sheet(self,"Roads",Frontages.points(DATA.data.paving),.022,cobble)
	Frontages.sheet(self,"Walks",Frontages.points(DATA.data.walks),.036,
			S.make(Color("a59b90"),S.Finish.PAVEMENT))
	G.box(self,"IsaacStoneParvis",Vector3(1,-.011,2),Vector3(118,.12,115),
			S.make(Color("b2aba0"),S.Finish.PAVEMENT))
	# Keep all modes of transport inside the surveyed patch.
	for x in [BOUNDS.position.x, BOUNDS.end.x]:
		G.collider(self,"Limit",Vector3(x,3,-160),Vector3(.4,10,530))
	G.collider(self,"SouthLimit",Vector3(0,3,BOUNDS.end.y),Vector3(310,10,.4))


func _landmarks() -> void:
	var church := preload("res://scenes/world/landmarks/isaac/cathedral.tscn").instantiate() as Node3D
	# Original mesh bounds 57.00 × 49.61 × 69.72, asymmetric west portico.
	church.position = Vector3(3.55,0,2.2)
	church.rotation_degrees.y = -92.5
	church.scale = Vector3(97.6/57,101.5/49.61,111.3/69.72)
	$Landmarks.add_child(church)
	var footprint := Frontages.sheet(self,"CathedralPlan",Frontages.points(DATA.data.cathedral),-.15,granite)
	footprint.visible = false
	footprint.set_meta(&"map_ink",Plan.Ink.BUILDING)
	var peter := G.group($Landmarks,"Peter",Vector3(DATA.data.peter[0],0,DATA.data.peter[1]))
	peter.rotation_degrees.y = 153
	_thunder_stone(peter)
	var sculpture := preload("res://scripts/world/landmark_sculpture.gd").new()
	var rider := G.mesh_part(peter,"Horseman",Vector3(3,4.52,0),sculpture.horse_and_rider(),brass)
	rider.scale = Vector3.ONE*2.2
	for at: Vector3 in [Vector3(-92,0,-166),Vector3(-96,0,-145)]:
		var column := CylinderMesh.new()
		column.height = 9
		column.top_radius = .53
		column.bottom_radius = .72
		G.box(self,"Pedestal",at+Vector3.UP*1.35,Vector3(2.5,2.7,2.5),granite,true)
		G.mesh_part(self,"GloryColumn",at+Vector3.UP*7.2,column,granite)
		G.mesh_part(self,"Victory",at+Vector3.UP*11.7,sculpture.angel(),brass)


func _thunder_stone(peter: Node3D) -> void:
	# Cross-sections along the rising crest. Flatten the contact under the hind hooves.
	var sections := [
		Vector3(-6.7,.45,.65), Vector3(-5.4,1.3,1.85), Vector3(-2,2.77,2.75),
		Vector3(.5,4.1,3.1), Vector3(1.3,4.55,3.1), Vector3(2.4,4.55,2.94),
		Vector3(4.7,4.24,2.55), Vector3(6.6,3.6,1.0)]
	var vertices := PackedVector3Array()
	for section: Vector3 in sections:
		for side in [-1,1]:
			vertices.append(Vector3(section.x,section.y,section.z*side*.73))
			vertices.append(Vector3(section.x,section.y*.66,section.z*side))
			vertices.append(Vector3(section.x*.89,0,section.z*side*.86))
	var hull := ConvexPolygonShape3D.new()
	hull.points = vertices
	var body := StaticBody3D.new()
	peter.add_child(body)
	var collision := CollisionShape3D.new()
	collision.shape = hull
	body.add_child(collision)
	var rock := SurfaceTool.new()
	rock.begin(Mesh.PRIMITIVE_TRIANGLES)
	rock.set_smooth_group(-1)
	var ring := [0,3,4,5,2,1]
	for i in ring.size():
		var a: int = ring[i-1]
		var b: int = ring[i]
		var end := vertices.size()-6
		if i >= 2:
			for index in [0,a,b,end,end+b,end+a]:
				rock.add_vertex(vertices[index])
		for j in range(0,end,6):
			for index in [a,a+6,b+6,a,b+6,b]:
				rock.add_vertex(vertices[j+index])
	rock.generate_normals()
	G.mesh_part(peter,"ThunderStone",Vector3.ZERO,rock.commit(),granite)
	for side in [-1,1]:
		var inscription := Label3D.new()
		inscription.text = "ПЕТРУ перьвому
ЕКАТЕРИНА вторая
лѣта 1782" if side == 1 else "PETRO primo
CATHARINA secunda
MDCCLXXXII"
		inscription.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		inscription.font = Period.typeface()
		inscription.modulate = Color("372e24")
		inscription.outline_size = 0
		inscription.font_size = 58
		inscription.pixel_size = .006
		inscription.position = Vector3(.94,1.97,side*3.07)
		inscription.rotation = Vector3(-.14,0 if side == 1 else PI,0)
		peter.add_child(inscription)


func _garden() -> void:
	var garden := G.group(self,"AlexanderGarden")
	var grass := S.make(Color("788252"), S.Finish.LAWN)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1899
	for raw in DATA.data.grass:
		var polygon := Frontages.points(raw)
		var triangles := PackedVector2Array()
		var bounds := Rect2(polygon[0],Vector2.ZERO)
		for index in Geometry2D.triangulate_polygon(polygon):
			triangles.append(polygon[index])
			bounds = bounds.expand(polygon[index])
		Frontages.sheet(garden,"Lawn",triangles,.035,grass)
		for x in range(int(bounds.position.x)+3,int(bounds.end.x),11):
			for z in range(int(bounds.position.y)+3,int(bounds.end.y),11):
				var at := Vector2(x+rng.randf_range(-2,2),z+rng.randf_range(-2,2))
				if not Geometry2D.is_point_in_polygon(at,polygon):
					continue
				Vegetation.tree(garden,Vector3(at.x,0,at.y),rng.randf_range(7,13),Vector3(.66,3,.66))
	for i in 12:
		var z := -375.0+25*i
		_prop(LAMP,Vector3(-46-(z+375)*.059,0,z))
		_prop(LAMP,Vector3(-76-(z+375)*.059,0,z))
	for x in range(-48,65,24):
		_prop(LAMP,Vector3(x,0,-61))
		_prop(LAMP,Vector3(x,0,62))
		_prop(BENCH,Vector3(x,0,-89))
	for x in range(-130,128,26):
		_prop(LAMP,Vector3(x,0,-406+.056*x))


func _prop(scene: PackedScene, at: Vector3) -> void:
	var prop := scene.instantiate() as Node3D
	prop.position = at
	add_child(prop)


func _exploration() -> void:
	driving.name = "DistrictDriving"
	add_child(driving)
	driving.configure(player,$BenzVictoria,null,null)
	var hitch := G.group(self,"Hitch",Vector3(7,0,61))
	riding.name = "DistrictRiding"
	add_child(riding)
	riding.configure(player,hitch,PackedVector2Array([Vector2(4,69),Vector2(-45,-345),Vector2(66,-54)]))
	var mount := Horse.new()
	mount.horse = Horse.Horse.new()
	mount.add_child(mount.horse)
	mount.horse.equip_saddle()
	mount.position = Vector3(7,.04,68)
	add_child(mount)
	mount.rider_lost.connect(player.die)
	var interiors := preload("res://scripts/world/district_interiors.gd").new()
	interiors.name = "DistrictInteriors"
	add_child(interiors)
	interiors.configure(self,player,true)
	for x in [-57,63]:
		_walk(Vector2(x,-53),Vector2(x,55))
	for z in [-87,60,-378,-321]:
		_walk(Vector2(-40,z),Vector2(64,z))
	_walk(Vector2(-40,-362),Vector2(-42,-293))
	_walk(Vector2(70,-360),Vector2(70,-286))


func _walk(a: Vector2, b: Vector2) -> void:
	var route := Path3D.new()
	route.curve = Curve3D.new()
	for at: Vector2 in [a,b]:
		route.curve.add_point(Vector3(at.x,0,at.y))
	add_child(route)
	for i in 3:
		var citizen := preload("res://scenes/npc/citizen_npc.tscn").instantiate()
		citizen.route = route
		citizen.citizen_type = i
		citizen.position = route.curve.sample(0,(i+.2)/3.0)
		citizen.activity_radius = 85
		add_child(citizen)


func _interface() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var mini := preload("res://scripts/ui/district_minimap.gd").new()
	mini.name = "Minimap"
	layer.add_child(mini)
	mini.position = Vector2(20,20)
	mini.size = Vector2(235,192)
	mini.configure(self,player,Period.typeface())
	var credit := Label.new()
	credit.text = "© OpenStreetMap contributors · ODbL 1.0"
	credit.add_theme_font_size_override("font_size",12)
	credit.add_theme_constant_override("outline_size",4)
	credit.position = Vector2(20,215)
	layer.add_child(credit)
	layer.add_child(hint)
	hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	hint.offset_top = -54
	hint.offset_bottom = -18
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_constant_override("outline_size",6)
	var menu := preload("res://scenes/ui/pause_menu.tscn").instantiate()
	menu.configure(self,player,mini._plan,preferences)
	add_child(menu)


func _process(_delta: float) -> void:
	var message := driving.hud_hint if driving.hud_hint else riding.hud_hint
	if not message and player.global_position.distance_to($PlayerSpawn.position)<12:
		message = "Исаакиевская площадь · 1899   /   E — транспорт   /   Esc — карта"
	hint.text = message
