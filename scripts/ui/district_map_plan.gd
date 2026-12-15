extends Node2D

const Period = preload("res://scripts/ui/period_theme.gd")

enum Ink { WATER, LAND, GARDEN, SQUARE, STREET, BUILDING }
const COLORS := Period.MAP_INKS
const SCALE := 1.43
const PERIOD_PAVING := preload("res://materials/period_street.gdshader")
const COBBLE := preload("res://materials/cobblestone.gdshader")
const WATER := preload("res://materials/canal_water.gdshader")
const STRUCTURES := ["Masonry", "Facade", "MarbleBody", "MuseumBody", "BrickHall", "StableFloor", "SingerMasonry", "CurvedWingBay", "StationMasonry"]

# Mesh classification runs for the entire world once per scene entry.
# Keep lookups immutable; do not rebuild a list of street names per mesh.
const STREET_NAMES := {
	"NorthSidewalkRamp": true, "SouthSidewalkRamp": true, "FrontagePavement": true,
	"WestWalk": true, "EastWalk": true,
	"QuarterFootway": true, "MainSouth": true, "Sidewalk": true,
	"WestSidewalk": true, "EastSidewalk": true, "NevskySidewalks": true,
	"BypassSidewalks": true, "BridgeFootways": true, "PalaceApproach": true,
	"MillionnayaStreet": true, "WestBlockFootway": true, "LaneWestFootway": true,
	"LinkStreetFootway": true, "LaneEastFootway": true, "NevskyWestFootway": true,
	"SouthBlockFootway": true, "MerchantFootway": true, "GardenApproach": true,
	"NorthQuay": true, "SouthQuay": true, "CrossStreetContinuation": true,
	"NorthernLaneContinuation": true, "SouthernAxialStreet": true, "OuterQuayContinuation": true,
	"TimberDeck": true, "IsaacEmbankmentFootway": true, "SouthernEmbankmentFootway": true,
	"InlandFootway": true, "PalaceGardenExit": true, "PalaceQuayFootway": true,
	"QuayArchApproach": true, "QuayArchCrossing": true, "MerchantArchFloor": true,
	"CourtyardExitWalk": true, "WestCrossingApproach": true, "EastCrossingApproach": true,
	"CanalGardenWalk": true, "WestFootbridgeApproach": true, "WestFootbridgeQuay": true,
	"StoneRamp": true, "EastFootbridgeApproach": true,
}

var map_bounds := Rect2(-267, -298, 1040, 452)
var _labels := {}
var _layers: Array[ArrayMesh] = []
var _sites: Array[Vector2] = []
var _site_names := PackedStringArray(["Исаакий", "Дворцовая пл.", "Конюшня"])
var _font: Font
var _walk_stops: Array[Dictionary] = []
var _regions := {}
var _fields := PackedVector2Array()
var _rail := PackedVector2Array()
var _tunnel := PackedVector2Array()
var _objective := Vector2.INF


func _process(_delta: float) -> void:
	var target := get_tree().get_first_node_in_group(&"map_objective") as Node3D
	var point := project(target.global_position).round() if target and target.is_visible_in_tree() else Vector2.INF
	if point != _objective:
		_objective = point
		queue_redraw()


func build(world: Node3D, font: Font) -> void:
	_font = font
	var layers: Array[PackedVector3Array] = []
	for color in COLORS:
		layers.append(PackedVector3Array())
	for mesh: MeshInstance3D in world.find_children("*", "MeshInstance3D", true, false):
		var layer := _ink(mesh)
		if mesh.name == &"DistantNeva" and world.has_node("Capital1899"):
			# The background plane stretches beyond the chart, including under the islands.
			_project_footprint(PackedVector2Array([Vector2(-565,-290),Vector2(-90,-290),
					Vector2(-90,320),Vector2(-565,320)]),Transform3D.IDENTITY,layers,Ink.WATER)
			continue
		if layer != -1:
			if layer == Ink.BUILDING:
				var footprint: PackedVector2Array = mesh.get_parent().get_meta(&"plan_polygon", PackedVector2Array())
				if not footprint.is_empty():
					_project_footprint(footprint, mesh.global_transform, layers)
					continue
			_project(mesh.mesh, mesh.global_transform, layers, layer)
	var region := world.get_node_or_null("Region1899")
	if region:
		map_bounds = region.BOUNDS
		_fields = PackedVector2Array(region.FIELDS)
		var outline := BoxMesh.new()
		for pose: Transform3D in region.footprints:
			_project(outline, region.global_transform * pose, layers, Ink.BUILDING)
		for point: Vector2 in region.RAIL:
			_rail.append(point*SCALE)
	var capital := world.get_node_or_null("Capital1899")
	if capital:
		map_bounds = Rect2(-565,-875,1528,1195)
		var unit := BoxMesh.new()
		for pose: Transform3D in capital.southern_roads:
			_project(unit,pose,layers,Ink.STREET)
		for pose: Transform3D in capital.footprints:
			_project(unit,pose,layers,Ink.BUILDING)
	var east := world.get_node_or_null("EastBirmingham")
	var approach := world.get_node_or_null("BirmenburgApproach")
	if approach:
		_project_approach(approach, layers)
	if east:
		var unit := BoxMesh.new()
		_tunnel = PackedVector2Array([project(east.global_position),project(east.global_position+Vector3.RIGHT*64)])
		for pose: Transform3D in east.footprints:
			_project(unit, east.global_transform * pose, layers, Ink.BUILDING)
		for rect: Rect2 in [Rect2(0,-6,244,12), Rect2(64,40,180,8), Rect2(64,-48,180,8),
				Rect2(82,-90,8,180), Rect2(138,-90,12,180), Rect2(206,-90,8,180)]:
			var center := rect.get_center()
			var pose := Transform3D(Basis.from_scale(Vector3(rect.size.x,1,rect.size.y)), Vector3(center.x,0,center.y))
			_project(unit, east.global_transform * pose, layers, Ink.STREET)
	# The rows across the river and just beyond the district use instancing.
	var near := world.get_node_or_null("BackgroundCity/Near")
	if near:
		for row: MultiMeshInstance3D in near.find_children("Stucco*", "MultiMeshInstance3D", true, false):
			if row.multimesh:
				for index in row.multimesh.instance_count:
					_project(row.multimesh.mesh, row.global_transform * row.multimesh.get_instance_transform(index),
							layers, Ink.BUILDING)
	# Keep all grove symbols in one draw on the minimap and share it with the pause map.
	var inks := COLORS.duplicate()
	if region:
		var crowns := PackedVector3Array()
		for tree: Vector2 in region.groves:
			var center := Vector3(tree.x,tree.y,0)*SCALE
			for i in 6:
				crowns.append(center)
				crowns.append(center+Vector3.RIGHT.rotated(Vector3.BACK,i*TAU/6)*2.8)
				crowns.append(center+Vector3.RIGHT.rotated(Vector3.BACK,(i+1)*TAU/6)*2.8)
		inks.append(Color("38492888"))
		layers.append(crowns)
	for index in layers.size():
		if layers[index].is_empty():
			continue
		var colors := PackedColorArray()
		colors.resize(layers[index].size())
		colors.fill(inks[index])
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = layers[index]
		arrays[Mesh.ARRAY_COLOR] = colors
		var surface := ArrayMesh.new()
		surface.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		_layers.append(surface)
	if world.has_method("map_features"):
		var features: Dictionary = world.map_features()
		map_bounds = features.bounds
		_labels = features.labels
		_site_names.clear()
		for title in features.sites:
			_sites.append(features.sites[title]*SCALE)
			_site_names.append(title)
		queue_redraw()
		return
	for path in ["Landmarks/SaintIsaacsCathedral", "Landmarks/PalaceSquare", "PalaceStables"]:
		var landmark := world.get_node(path) as Node3D
		_sites.append(project(landmark.global_position))
	if capital:
		for title in capital.DESTINATIONS:
			_sites.append(capital.DESTINATIONS[title]*SCALE)
			_site_names.append(title)
	if region:
		for title in region.PLACES:
			_sites.append(region.PLACES[title]*SCALE)
			_site_names.append(title)
	queue_redraw()


static func project(world: Vector3) -> Vector2:
	return Vector2(world.x, world.z) * SCALE


func _ink(mesh: MeshInstance3D) -> int:
	if not mesh.mesh:
		return -1
	if mesh.has_meta(&"map_ink"):
		return mesh.get_meta(&"map_ink")
	var label := String(mesh.name).rstrip("0123456789")
	var material := mesh.material_override as ShaderMaterial
	if material and material.shader == WATER and mesh.mesh is PlaneMesh:
		return Ink.WATER
	if label in ["Lawn", "PlantingBed", "GravelGarden", "GravelWalk"]:
		return Ink.GARDEN
	if label in ["ParadeGround", "PalaceForecourt", "IsaacStoneParvis", "GardenCourt",
			"WarehouseCourt", "MarketPassage"]:
		return Ink.SQUARE
	if label.ends_with("Ground") or label == "IslandQuay":
		return Ink.LAND
	# Period paving also dresses private service yards. Keep the public
	# carriageways and footways on both maps, not the whole material family.
	if material and material.shader == PERIOD_PAVING:
		return -1 if label in ["WorkshopCourtFloor", "CanalServiceCourt"] else Ink.STREET
	if (material and material.shader == COBBLE) or STREET_NAMES.has(label):
		return Ink.STREET
	# Project only public roof outlines of the two batched brick pavilions.
	if label == "HippedRoof" and mesh.get_parent().name in [&"EastCrossRoofs", &"WestCrossRoofs"]:
		return Ink.BUILDING
	if label in STRUCTURES or label.ends_with("Masonry") or label == "MasonryPier":
		return Ink.BUILDING
	return -1


func _project_approach(road: Node3D, layers: Array[PackedVector3Array]) -> void:
	var unit := BoxMesh.new()
	for pose: Transform3D in road.footprints:
		_project(unit, road.global_transform * pose, layers, Ink.BUILDING)
	for x in range(0, road.LENGTH, 4):
		var a := Vector2(x,road.bend(x))
		var b := Vector2(x+4,road.bend(x+4))
		var near_edge: Vector2 = Vector2.DOWN*road.boundary(x)
		var far_edge: Vector2 = Vector2.DOWN*road.boundary(x+4)
		var plot := PackedVector2Array([a-near_edge,b-far_edge,b+far_edge,a+near_edge])
		_project_footprint(plot,road.global_transform,layers,Ink.LAND)
		for side: int in [-1,1]:
			var margin := Vector2.DOWN*side*46
			var belt := PackedVector2Array([a+near_edge*side,b+far_edge*side,b+margin,a+margin])
			_project_footprint(belt,road.global_transform,layers,Ink.GARDEN)
		var edge := Vector2.DOWN*4.5
		var strip := PackedVector2Array([a-edge,b-edge,b+edge,a+edge])
		_project_footprint(strip,road.global_transform,layers,Ink.STREET)


func _project_footprint(outline: PackedVector2Array, pose: Transform3D,
		layers: Array[PackedVector3Array], ink := Ink.BUILDING) -> void:
	var output := layers[ink]
	for index in Geometry2D.triangulate_polygon(outline):
		var point := outline[index]
		var flat := project(pose * Vector3(point.x, 0, point.y))
		output.append(Vector3(flat.x, flat.y, 0))
	layers[ink] = output


func _project(mesh: Mesh, pose: Transform3D, layers: Array[PackedVector3Array], ink: int) -> void:
	var output := layers[ink]
	if mesh is BoxMesh or mesh is PlaneMesh or mesh.has_meta(&"rectangular_road"):
		var flat := PackedVector2Array()
		var bounds := mesh.get_aabb()
		for index in 8:
			flat.append(project(pose * bounds.get_endpoint(index)))
		var hull := Geometry2D.convex_hull(flat)
		for i in range(1, hull.size() - 2):
			output.append(Vector3(hull[0].x, hull[0].y, 0))
			output.append(Vector3(hull[i].x, hull[i].y, 0))
			output.append(Vector3(hull[i + 1].x, hull[i + 1].y, 0))
	else:
		var faces := mesh.get_faces()
		for index in range(0, faces.size(), 3):
			var a := project(pose * faces[index])
			var b := project(pose * faces[index + 1])
			var c := project(pose * faces[index + 2])
			if absf((b - a).cross(c - a)) < 0.01:
				continue
			output.append(Vector3(a.x, a.y, 0))
			output.append(Vector3(b.x, b.y, 0))
			output.append(Vector3(c.x, c.y, 0))
	layers[ink] = output


func _draw() -> void:
	for layer in _layers:
		draw_mesh(layer, null)
	for origin in _fields:
		var plot := Rect2(origin*SCALE,Vector2(38,13)*SCALE)
		draw_rect(plot,Color("be9e60"))
		for i in 9:
			var start := plot.position + Vector2(6*i,0)
			draw_line(start,start+Vector2(4,plot.size.y),Color("8b6a48"),1.)
	if _rail.size() > 1:
		draw_polyline(_rail,Period.INK,3.8,true)
		draw_dashed_line(_rail[0],_rail[-1],Period.CREAM,1.8,5.0)
	if not _font:
		return
	if not _regions.is_empty():
		var line := Color("452f211c")
		for x in range(int(map_bounds.position.x),int(map_bounds.end.x),50):
			draw_line(Vector2(x,map_bounds.position.y)*SCALE,Vector2(x,map_bounds.end.y)*SCALE,line)
		for y in range(int(map_bounds.position.y),int(map_bounds.end.y),50):
			draw_line(Vector2(map_bounds.position.x,y)*SCALE,Vector2(map_bounds.end.x,y)*SCALE,line)
		var scale_at := Vector2(616,260)*SCALE
		draw_line(scale_at,scale_at+Vector2(100*SCALE,0),Period.INK,3)
		for x in [0,50,100]:
			draw_line(scale_at+Vector2(x*SCALE,-6),scale_at+Vector2(x*SCALE,6),Period.INK,2)
		draw_string(_font,scale_at-Vector2(0,11),"100 м",HORIZONTAL_ALIGNMENT_CENTER,100*SCALE,25,Period.INK)
		var north := Vector2(844,-740)*SCALE
		draw_arc(north,29,0,TAU,48,Period.INK,1.3,true)
		draw_arc(north,34,0,TAU,48,Period.BRASS,2,true)
		for i in 8:
			var axis := Vector2.UP.rotated(i*PI/4)
			var side := axis.orthogonal()*5
			var tip := north+axis*(43 if i%2==0 else 21)
			draw_colored_polygon(PackedVector2Array([north-side,tip,north+side]),Period.BURGUNDY if i==0 else Period.INK)
		draw_string(_font,north+Vector2(-10,-48),"С",HORIZONTAL_ALIGNMENT_CENTER,20,20,Period.INK)
	if not _tunnel.is_empty():
		draw_dashed_line(_tunnel[0],_tunnel[1],Period.INK,3,7)
		for portal in _tunnel:
			draw_line(portal-Vector2.DOWN*11,portal+Vector2.DOWN*11,Period.INK,3)
	if scale.x>.68 and not _regions.is_empty():
		for label in [["Гороховая ул.",-147,-421,.835],["Вознесенскій пр.",-186,-395,1.336],
				["Мойка",-160,-389,-.61],["Фонтанка",88,-536,1.1],
				["Екатерининскій каналъ",1,-502,-1.34],["Большая Нева",-341,-496,-.67],
				["Малая Нева",-348,-684,.38],["Дворцовая наб.",-101,-617,-.29]]:
			draw_set_transform(Vector2(label[1],label[2])*SCALE,label[3])
			draw_string_outline(_font,Vector2(-100,4),label[0],HORIZONTAL_ALIGNMENT_CENTER,200,12,3,Period.CREAM)
			draw_string(_font,Vector2(-100,4),label[0],HORIZONTAL_ALIGNMENT_CENTER,200,12,Period.INK)
		draw_set_transform(Vector2.ZERO)
	var region_font := clampi(roundi(14.0/scale.x),12,34)
	for title in _regions:
		if scale.x < .37 and title in ["Невскій проспектъ","Адмиралтейская часть","Сенная пл.","Нева","Бирменбургский тоннель","Ижора"]:
			continue
		var origin: Vector2 = _regions[title]*SCALE - Vector2(180,0)
		draw_string_outline(_font,origin,title,HORIZONTAL_ALIGNMENT_CENTER,360,region_font,5,Period.CREAM)
		draw_string(_font,origin,title,HORIZONTAL_ALIGNMENT_CENTER,360,region_font,Period.INK)
	var overview := not _labels.is_empty() and scale.x < .88
	var street_size := clampi(roundi(13.0/scale.x),12,25)
	if overview:
		var start := Vector2(-344,-152)*SCALE
		var end := start + Vector2(100*SCALE,0)
		draw_line(start,end,Period.INK,3)
		for point: Vector2 in [start,end]:
			draw_line(point-Vector2(0,7),point+Vector2(0,7),Period.INK,3)
		draw_string(_font,start-Vector2(0,12),"100 м",HORIZONTAL_ALIGNMENT_CENTER,100*SCALE,street_size,Period.INK)
	for title in _labels:
		if overview and _labels[title].y > -100:
			continue
		var origin: Vector2 = _labels[title]*SCALE - Vector2(190,0)
		draw_string_outline(_font,origin,title,HORIZONTAL_ALIGNMENT_CENTER,380,street_size,4,Period.CREAM)
		draw_string(_font,origin,title,HORIZONTAL_ALIGNMENT_CENTER,380,street_size,Period.INK)
	for index in _sites.size():
		var at := _sites[index]
		var radius := clampf(5./scale.x,3.,10.)
		draw_circle(at,radius,Period.CREAM)
		draw_colored_polygon(PackedVector2Array([at+Vector2.UP*radius,at+Vector2.RIGHT*radius,
			at+Vector2.DOWN*radius,at+Vector2.LEFT*radius]),Period.BURGUNDY)
		if overview:
			var west := at.x < -50
			var edge := Vector2((-250 if west else 238)*SCALE,at.y)
			if not west and at.y < -300:
				edge.x = 308*SCALE
			if not west and absf(at.y)<10:
				edge.y -= 35
			draw_line(at,edge,Period.BURGUNDY,1.0/scale.x,true)
			var pos := edge + Vector2(-390 if west else 10,8)
			var alignment := HORIZONTAL_ALIGNMENT_RIGHT if west else HORIZONTAL_ALIGNMENT_LEFT
			draw_string_outline(_font,pos,_site_names[index],alignment,380,street_size,5,Period.CREAM)
			draw_string(_font,pos,_site_names[index],alignment,380,street_size,Period.INK)
			continue
		if scale.x<.88 and _site_names[index]!="Литейный завод":
			continue
		var origin := at + Vector2(7, 4)
		draw_string_outline(_font, origin, _site_names[index], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 3, Period.CREAM)
		draw_string(_font, origin, _site_names[index], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Period.INK)
	# Keep the numbers legible in the full-district overview without hiding the two stops on Palace Square.
	var pin_scale := clampf(1.0 / maxf(scale.x, 0.01), 0.6, 2.8)
	if _objective.is_finite():
		var star := PackedVector2Array()
		for i in 10:
			star.append(_objective+Vector2.UP.rotated(PI*i/5)*pin_scale*(12 if i%2==0 else 5))
		draw_circle(_objective,13*pin_scale,Period.INK)
		draw_colored_polygon(star,Period.BRASS_LIGHT)
	for stop in _walk_stops:
		var at := project(stop.position)
		var pin_color := Color("#315746") if stop.visited else Period.BURGUNDY
		draw_circle(at, 10.0 * pin_scale, Period.CREAM, true, -1.0, true)
		draw_circle(at, 8.5 * pin_scale, pin_color, true, -1.0, true)
		draw_string(_font, at + Vector2(-7, 4) * pin_scale, str(stop.number),
				HORIZONTAL_ALIGNMENT_CENTER, 14 * pin_scale, roundi(12 * pin_scale), Period.CREAM)


func set_walk_stops(stops: Array[Dictionary]) -> void:
	_walk_stops = stops
	queue_redraw()


func copy_geometry_from(source: Node2D, world: Node3D) -> void:
	map_bounds = source.map_bounds
	_labels = source._labels
	_layers.assign(source._layers)
	_tunnel = source._tunnel
	_rail = source._rail
	_fields = source._fields
	_sites.assign(source._sites)
	_site_names = source._site_names.duplicate()
	_font = source._font
	if world.has_node("BirmenburgApproach"):
		_regions = {
			"Петербург": Vector2(-103,-660),
			"Петербургская сторона": Vector2(-227,-809),
			"Васильевский остров": Vector2(-410,-610),
			"Адмиралтейская часть": Vector2(-261,-474),
			"Невскій проспектъ": Vector2(17,-447),
			"Сенная пл.": Vector2(-75,-317),
			"Литейная часть": Vector2(133,-535),
			"Нева": Vector2(-9,-683),
			"Восточный пригород": Vector2(294,40),
			"Бирменбургский лес": Vector2(419,-89),
			"Бирменбургский тоннель": Vector2(495,19),
			"Бирменбург": Vector2(675,46),
			"Обводный район": Vector2(145,232),
			"Северный тракт": Vector2(389,-251),
			"Торговый тракт": Vector2(399,203),
			"Заводской район": Vector2(680,-207),
			"Рабочая слобода": Vector2(884,83),
			"Ижора": Vector2(800,121),
		}
		_sites.append(project(Vector3(665,0,-88)))
		_site_names.append("Литейный завод")
	var extra := {
		"Landmarks/AlexanderGarden": "Александровский сад",
		"Landmarks/NewHolland": "Новая Голландия",
		"Landmarks/SingerHouse": "Магазин швейных машин",
		"PalaceEastQuarter/EastPrison": "Тюремный двор",
		"PalaceEastQuarter/JoinersCourt": "Кирпичная слобода",
		"EastBankQuarter/LindenCourt": "Липовый двор",
		"EastBankQuarter/EastMarket": "Восточные ряды",
		"EastBankQuarter/GardenCourt": "Оранжерея",
		"EastBankQuarter/CraftCourtyard": "Мастерские",
		"Infill/UrbanBlocks/HollandMotorYard": "Гараж и мастерская",
	}
	for path in extra:
		var site := world.get_node_or_null(path) as Node3D
		if site:
			_sites.append(project(site.global_position))
			_site_names.append(extra[path])
	queue_redraw()
