extends Node2D

const Period = preload("res://scripts/ui/period_theme.gd")

enum Ink { WATER, LAND, GARDEN, SQUARE, STREET, BUILDING, WALK, TRUNK, AVENUE, PARK }
const COLORS := Period.MAP_INKS + [Color("e4cd9d"),Color("fff1ca"),Color("fff3d3"),Color("899972")]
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

# HUD-only batches keep stock triangles; the shared full sheets also serve
# the pause atlas, so atlas zoom, order and resource identity are unchanged.
const HUD_TILE_SIZE := 256.0
const HUD_TILE_SLACK := 24.0
const HUD_SPLIT_MIN_VERTS := 6000
const HUD_ALPHA_VERTS := 1536 * 3

class HudBucket:
	var vertices := PackedVector3Array()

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
var _closed_spans := {}
var _closed_bridge := Vector2.INF
var _objective := Vector2.INF

var _hud_ink: Node2D
var _hud_meshes: Array[ArrayMesh] = []
var _hud_bounds: Array[Rect2] = []
var _hud_draws := PackedInt32Array()
var _hud_retained_rect: Rect2


func _process(_delta: float) -> void:
	var target := get_tree().get_first_node_in_group(&"map_objective") as Node3D
	var point := project(target.global_position).round() if target and target.is_visible_in_tree() else Vector2.INF
	if point != _objective:
		_objective = point
		queue_redraw()


func _watch_bridge(world: Node3D) -> void:
	for lift in world.get_tree().get_nodes_in_group(&"neva_crossings"):
		var center := project(lift.get_parent().to_global(Vector3(0,0,-66)))
		var update := func(blocked: bool) -> void:
			if blocked:
				_closed_spans[center] = true
			else:
				_closed_spans.erase(center)
			_closed_bridge = Vector2.INF if _closed_spans.is_empty() else _closed_spans.keys()[0]
			queue_redraw()
		lift.crossing_changed.connect(update)
		update.call(lift.progress>0)


func build(world: Node3D, font: Font, clip_hud_ink := false) -> void:
	_watch_bridge(world)
	var capital := world.get_node_or_null("Capital1899")
	var west: float = capital.survey.basin_west if capital else -565.
	_font = font
	if clip_hud_ink:
		_hud_ink = Node2D.new()
		_hud_ink.name = "StaticInk"
		_hud_ink.show_behind_parent = true
		_hud_ink.draw.connect(_draw_hud_ink)
		add_child(_hud_ink)
	var layers: Array[PackedVector3Array] = []
	for color in COLORS:
		layers.append(PackedVector3Array())
	for mesh: MeshInstance3D in world.find_children("*", "MeshInstance3D", true, false):
		if capital and mesh.name == &"WinterPalaceMasonry":
			continue # Replaced by the surveyed outline with six inner rings below.
		var layer := _ink(mesh)
		if mesh.name == &"DistantNeva" and capital:
			# The background plane stretches beyond the chart, including under the islands.
			_project_footprint(PackedVector2Array([Vector2(west,-290),Vector2(-90,-290),
					Vector2(-90,320),Vector2(west,320)]),Transform3D.IDENTITY,layers,Ink.WATER)
			continue
		if mesh.name == &"WestBankGround":
			# Crop the distant ground, which extends a kilometre beyond the map frame.
			var bank := PackedVector2Array([Vector2(west,-290),Vector2(-405,-290),Vector2(-366,-254),Vector2(-315,-218)])
			var shore: PackedVector2Array = mesh.get_parent().get_meta("west_shore")
			for point in shore.slice(8):
				if point.y > 320:
					break
				bank.append(point)
			bank.append(Vector2(-312.2,320))
			bank.append(Vector2(west,320))
			_project_footprint(bank,Transform3D.IDENTITY,layers,Ink.LAND)
			continue
		if mesh.name.begins_with("CityGround") and (mesh.position.z < -290 or mesh.position.z > 320):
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
	if capital:
		map_bounds = Rect2(west,capital.survey.basin_north,963-west,320-capital.survey.basin_north)
		var unit := BoxMesh.new()
		for landmark in capital.survey.landmark_chart:
			for triangle in landmark[1]:
				for p in triangle:
					layers[Ink.BUILDING].append(Vector3(p[0]*SCALE,p[1]*SCALE,0))
		for kind in ["trunk","avenue"]:
			for polygon in capital.survey[kind]:
				var ring := PackedVector2Array()
				for pt in polygon:
					ring.append(Vector2(pt[0],pt[1]))
				_project_footprint(ring,Transform3D.IDENTITY,layers,Ink.AVENUE if kind=="avenue" else Ink.TRUNK)
		for pose: Transform3D in capital.southern_roads:
			_project(unit,pose,layers,Ink.STREET)
		for pose: Transform3D in capital.court_floors:
			_project(unit,pose,layers,Ink.SQUARE)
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
		var vertices := layers[index]
		var ink: Color = inks[index]
		var surface := _ink_mesh(vertices, ink)
		_layers.append(surface)
		if _hud_ink:
			_build_hud_ink(index, vertices, ink, surface)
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
		_labels = capital.STREET_LABELS.duplicate()
		# Reuse the same period names as the HUD. Exclude modern search aliases.
		var streets := {}
		for section in capital.survey.street_names:
			streets[section[0]] = true
		for pin in capital.survey.expansion_destinations:
			if streets.has(pin[0]):
				_labels[pin[0]] = Vector2(pin[1][0],pin[1][1])
		for section in [capital.AddressBook.data.sites,capital.AddressBook.data.nevsky]:
			for site in section.values():
				if site.title:
					_sites.append(Vector2(site.center[0],site.center[1])*SCALE)
					_site_names.append(site.title)
		for title in capital.DESTINATIONS:
			_sites.append(capital.DESTINATIONS[title]*SCALE)
			_site_names.append(title)
	if region:
		for title in region.PLACES:
			_sites.append(region.PLACES[title]*SCALE)
			_site_names.append(title)
	queue_redraw()


static func _ink_mesh(vertices: PackedVector3Array, ink: Color) -> ArrayMesh:
	var colors := PackedColorArray()
	colors.resize(vertices.size())
	colors.fill(ink)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_COLOR] = colors
	var surface := ArrayMesh.new()
	surface.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return surface


func _add_hud_mesh(mesh: ArrayMesh) -> void:
	var box := mesh.get_aabb()
	_hud_bounds.append(Rect2(box.position.x, box.position.y, box.size.x, box.size.y))
	_hud_meshes.append(mesh)


func _build_hud_ink(index: int, vertices: PackedVector3Array, ink: Color, complete: ArrayMesh) -> void:
	if vertices.size() < HUD_SPLIT_MIN_VERTS:
		_add_hud_mesh(complete)
		return
	if ink.a < 1.0:
		# Restrict translucent ink by contiguous runs, without changing its
		# triangle order or the number of overlapping crown stamps.
		for start in range(0, vertices.size(), HUD_ALPHA_VERTS):
			_add_hud_mesh(_ink_mesh(vertices.slice(start, start + HUD_ALPHA_VERTS), ink))
		return
	if index != Ink.LAND and index != Ink.STREET:
		_add_hud_mesh(complete)
		return
	# These two inks are flat and opaque. Spatial grouping changes neither
	# their fill nor their position in the painter stack. Keep large triangles
	# in a single batch rather than duplicating them across tiles.
	var grid: Dictionary[Vector2i, HudBucket] = {}
	var broad := HudBucket.new()
	for i in range(0, vertices.size(), 3):
		var a := vertices[i]
		var b := vertices[i + 1]
		var c := vertices[i + 2]
		var lo := a.min(b).min(c)
		var hi := a.max(b).max(c)
		var bucket: HudBucket
		if hi.x - lo.x > HUD_TILE_SIZE * 0.4 or hi.y - lo.y > HUD_TILE_SIZE * 0.4:
			bucket = broad
		else:
			var center := (lo + hi) / (2.0 * HUD_TILE_SIZE)
			var tile := Vector2i(floori(center.x), floori(center.y))
			bucket = grid.get(tile)
			if not bucket:
				bucket = HudBucket.new()
				grid[tile] = bucket
		bucket.vertices.append(a)
		bucket.vertices.append(b)
		bucket.vertices.append(c)
	if not broad.vertices.is_empty():
		_add_hud_mesh(_ink_mesh(broad.vertices, ink))
	for bucket in grid.values():
		_add_hud_mesh(_ink_mesh(bucket.vertices, ink))


func limit_hud_ink(sheet_rect: Rect2) -> void:
	if not _hud_ink or sheet_rect.size.x <= 0.0 or sheet_rect.size.y <= 0.0:
		return
	var view := transform.affine_inverse() * sheet_rect
	if _hud_retained_rect.encloses(view):
		return
	# Retain a padded selection between nearby player updates. The parent
	# Control still scissors the exact glass edge, including fractional
	# offsets, so crossing a bucket edge cannot change the image.
	_hud_retained_rect = view.grow(HUD_TILE_SLACK)
	var draws := PackedInt32Array()
	for i in _hud_bounds.size():
		if _hud_bounds[i].intersects(_hud_retained_rect, true):
			draws.append(i)
	if draws != _hud_draws:
		_hud_draws = draws
		_hud_ink.queue_redraw()


func _draw_hud_ink() -> void:
	for i in _hud_draws:
		_hud_ink.draw_mesh(_hud_meshes[i], null)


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
	if label=="BridgeRoad":
		return Ink.TRUNK
	if label in ["Lawn", "PlantingBed", "GravelGarden", "GravelWalk"]:
		return Ink.PARK if mesh.global_position.z < -290 else Ink.GARDEN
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
	var crossing := Rect2(road.TURN-3,road.NORTH_EDGE,6,road.SOUTH_EDGE-road.NORTH_EDGE)
	_project_footprint(PackedVector2Array([crossing.position, crossing.position+Vector2.RIGHT*6,
			crossing.end, crossing.end-Vector2.RIGHT*6]),road.global_transform,layers,Ink.STREET)
	for x in range(0, road.LENGTH, 4):
		var a := Vector2(x,road.bend(x))
		var b := Vector2(x+4,road.bend(x+4))
		var near_edge: Vector2 = Vector2.DOWN*road.boundary(x)
		var far_edge: Vector2 = Vector2.DOWN*road.boundary(x+4)
		var plot := PackedVector2Array([a-near_edge,b-far_edge,b+far_edge,a+near_edge])
		_project_footprint(plot,road.global_transform,layers,Ink.LAND)
		for side: int in [-1,1]:
			var edge_z: float = road.NORTH_EDGE if side<0 else road.SOUTH_EDGE
			var margin := Vector2(x,edge_z)
			var belt := PackedVector2Array([a+near_edge*side,b+far_edge*side,margin+Vector2.RIGHT*4,margin])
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


func _place_label(used: Array[Rect2], box: Rect2) -> bool:
	for other in used:
		if other.intersects(box):
			return false
	used.append(box.grow(2))
	return true


func _draw() -> void:
	if not _hud_ink:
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
	for closed: Vector2 in _closed_spans:
		var extent := clampf(7./scale.x,5.,14.)
		draw_circle(closed,extent,Period.BURGUNDY)
		draw_line(closed-Vector2.RIGHT*extent*.7,closed+Vector2.RIGHT*extent*.7,Period.CREAM,extent*.38)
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
	var used: Array[Rect2] = []
	if scale.x>.36 and not _regions.is_empty():
		draw_set_transform(Vector2(-4,-440)*SCALE,.227)
		used.append(Rect2(Vector2(-4,-440)*SCALE-Vector2(76,19),Vector2(152,38)))
		var font_size := clampi(roundi(15/scale.x),12,26)
		draw_string_outline(_font,Vector2(-180,5),"Невский проспект",HORIZONTAL_ALIGNMENT_CENTER,360,font_size,4,Period.CREAM)
		draw_string(_font,Vector2(-180,5),"Невский проспект",HORIZONTAL_ALIGNMENT_CENTER,360,font_size,Period.INK)
		draw_set_transform(Vector2.ZERO)
	if scale.x>.80 and not _regions.is_empty():
		for label in [["Гороховая ул.",-147,-421,.835],["Вознесенский пр.",-186,-395,1.336],
				["Кирилловская ул.",490,-525,-1.15],["Старорусская ул.",446,-444,-.26],
				["10-я Рождественская",466,-565,.55],["Новгородская ул.",535,-530,-1.27],
				["Дворцовый мост",-246,-588,.40],["Троицкий мост",-27,-708,1.41],
				["Садовая ул.",53,-394,-1.36],["1-я и Кадетская линии",-399,-599,1.177],["Кронверкский пролив",-173,-802,-.34],["Аничков мост",105,-432,.23],["Мойка",-160,-389,-.61],["Фонтанка",88,-536,1.1],
				["Садовая ул.",68,-454,-1.34],["Зимняя канавка",-45.4,-613,-PI/2],
				["Екатерининский канал",1,-502,-1.34],["Николаевский мост",-364,-475,.498],["Большая Нева",-324,-509,-.67],
				["Тучков мост",-439,-765,-1.33],["Биржевой мост",-306,-715,1.52],
				["Александровский мост",128,-717,1.47],["Большая Невка",45,-795,1.11],
				["Ватный о.",-346,-744,.16],["Тучков буян",-404,-760,.265],
				["Петровский о.",-481,-819,.44],["Малая Нева",-348,-712,.38],["Дворцовая наб.",-101,-617,-.29]]:
			var middle := Vector2(label[1],label[2])*SCALE
			var axis := Vector2.RIGHT.rotated(label[3])
			var extent := axis.abs()*_font.get_string_size(label[0],HORIZONTAL_ALIGNMENT_LEFT,-1,12).x*.5+Vector2(6,7)
			if not _place_label(used,Rect2(middle-extent,extent*2)):
				continue
			draw_set_transform(middle,label[3])
			draw_string_outline(_font,Vector2(-100,4),label[0],HORIZONTAL_ALIGNMENT_CENTER,200,12,3,Period.CREAM)
			draw_string(_font,Vector2(-100,4),label[0],HORIZONTAL_ALIGNMENT_CENTER,200,12,Period.INK)
		draw_set_transform(Vector2.ZERO)
	var region_font := clampi(roundi(14.0/scale.x),12,34)
	for title in _regions:
		if scale.x < .37 and title in ["Невский проспект","Адмиралтейская часть","Сенная пл.","Нева","Бирменбургский тоннель","Ижора"]:
			continue
		var origin: Vector2 = _regions[title]*SCALE - Vector2(180,0)
		var bounds := _font.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,region_font)
		if not _place_label(used,Rect2(origin+Vector2(180-bounds.x*.5,-region_font),bounds)):
			continue
		draw_string_outline(_font,origin,title,HORIZONTAL_ALIGNMENT_CENTER,360,region_font,5,Period.CREAM)
		draw_string(_font,origin,title,HORIZONTAL_ALIGNMENT_CENTER,360,region_font,Period.INK)
	if scale.x >= .65:
		for title in _labels:
			var middle: Vector2 = _labels[title]*SCALE
			var extent := _font.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,13)
			if not _place_label(used,Rect2(middle-extent*.5,extent)):
				continue
			var origin := middle + Vector2(-190,4)
			draw_string_outline(_font,origin,title,HORIZONTAL_ALIGNMENT_CENTER,380,13,4,Period.CREAM)
			draw_string(_font,origin,title,HORIZONTAL_ALIGNMENT_CENTER,380,13,Period.INK)
	for index in _sites.size():
		var at := _sites[index]
		var radius := clampf(5./scale.x,3.,10.)
		draw_circle(at,radius,Period.CREAM)
		draw_colored_polygon(PackedVector2Array([at+Vector2.UP*radius,at+Vector2.RIGHT*radius,
			at+Vector2.DOWN*radius,at+Vector2.LEFT*radius]),Period.BURGUNDY)
		if scale.x<.88 and _site_names[index]!="Литейный завод":
			continue
		var origin := at + Vector2(7, 4)
		if _site_names[index] in ["Александровский сад","Исаакиевский сквер"]:
			origin += Vector2(-74,11)
		if _site_names[index]=="Адмиралтейство":
			origin += Vector2(-44,-6)
		var size := _font.get_string_size(_site_names[index],HORIZONTAL_ALIGNMENT_LEFT,-1,12)
		var placed := false
		for delta in [Vector2.ZERO,Vector2(0,16),Vector2(0,-16),Vector2(-size.x-15,0)]:
			if _place_label(used,Rect2(origin+delta-Vector2(0,12),size)):
				origin += delta
				placed = true
				break
		if not placed:
			continue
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
	_watch_bridge(world)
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
			"Петербургская сторона": Vector2(-227,-849),
			"Выборгская сторона": Vector2(90,-824),
			"Васильевский остров": Vector2(-410,-610),
			"Адмиралтейская часть": Vector2(-261,-474),
			"Сенная пл.": Vector2(-57,-334.8),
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
		if site and not _site_names.has(extra[path]):
			_sites.append(project(site.global_position))
			_site_names.append(extra[path])
	queue_redraw()
