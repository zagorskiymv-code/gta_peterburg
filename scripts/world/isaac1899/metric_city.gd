extends RefCounted

const G = preload("res://scripts/world/district_geometry.gd")
const S = preload("res://scripts/world/district_surfaces.gd")
const F = preload("res://scripts/world/isaac1899/frontages.gd")
const Ink = preload("res://scripts/ui/district_map_plan.gd").Ink
const COLORS := ["c59779","e2ca95","93aea0","ccb8a7","c7a882","c39580","dfd6bf"]
var passages: Dictionary
const STREETS = preload("res://scripts/world/isaac1899/streets.json")
var directory := {"Исаакиевский собор · Исаакиевская площадь 4": Vector2.ZERO}
var labels := {}
var addresses := {}
var sites := {}
var buildings := 0
var walls := SurfaceTool.new()
var roofs := SurfaceTool.new()
var host: Node3D


func build(world: Node3D) -> void:
	host = world
	_kerbs()
	var cuts := Marshalls.base64_to_raw(preload("res://scripts/world/isaac1899/passages.json").data.gzip)
	passages = JSON.parse_string(cuts.decompress_dynamic(10000000,FileAccess.COMPRESSION_GZIP).get_string_from_utf8())
	for street in STREETS.data.labels:
		var xy: Array = STREETS.data.labels[street]
		labels[street] = Vector2(xy[0],xy[1])
	directory.merge(labels)
	var first: Dictionary = preload("res://scripts/world/isaac1899/centre_0.json").data
	var chunks := PackedStringArray([first.gzip])
	for i in range(1,int(first.count)):
		chunks.append(load("res://scripts/world/isaac1899/centre_%d.json"%i).data.gzip)
	var packed := Marshalls.base64_to_raw("".join(chunks))
	var data: Dictionary = JSON.parse_string(packed.decompress_dynamic(100000000,FileAccess.COMPRESSION_GZIP).get_string_from_utf8())
	var water := ShaderMaterial.new()
	water.shader = preload("res://materials/canal_water.gdshader")
	var river := PlaneMesh.new()
	river.size = Vector2(7000,7000)
	G.mesh_part(world,"Rivers",Vector3(900,-2.6,600),river,water)
	preload("res://scripts/world/water_death_zone.gd").add_at_surface(world,Vector3(900,-2.6,600),river.size)
	var ground := F.sheet(world,"CityGround",F.points(data.land),0,S.make(Color("ab9b85"),S.Finish.GRAVEL))
	ground.create_trimesh_collision()
	var road := ShaderMaterial.new()
	road.shader = preload("res://materials/cobblestone.gdshader")
	F.sheet(world,"Roads",F.points(data.roads),.022,road).set_meta("map_ink",Ink.STREET)
	F.sheet(world,"Walks",F.points(data.walks),.036,S.make(Color("a59b90"),S.Finish.PAVEMENT)).set_meta("map_ink",Ink.WALK)
	F.sheet(world,"Lawn",F.points(data.green),.012,S.make(Color("788252"),S.Finish.LAWN))
	var edge := F.points(data.edge)
	for i in edge.size():
		var a := edge[i-1]
		var b := edge[i]
		var mid := (a+b)*.5
		G.collider(world,"Limit",Vector3(mid.x,3,mid.y),Vector3(a.distance_to(b)+1,10,.5)).rotation.y = -(b-a).angle()
	walls.begin(Mesh.PRIMITIVE_TRIANGLES)
	roofs.begin(Mesh.PRIMITIVE_TRIANGLES)
	roofs.set_normal(Vector3.UP)
	for lot in data.lots:
		_building(lot)
	passages.clear()
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://materials/metric_street.gdshader")
	var facade := G.mesh_part(host,"StreetWalls",Vector3.ZERO,walls.commit(),mat)
	facade.create_trimesh_collision()
	var shape := facade.get_child(0).get_child(0) as CollisionShape3D
	shape.shape.backface_collision = true
	var roof := G.mesh_part(host,"RoofPlan",Vector3.ZERO,roofs.commit(),S.make(Color("516260"),S.Finish.SHEET_METAL))
	roof.set_meta("map_ink",Ink.BUILDING)


func _building(lot: Array) -> void:
	var key: String = lot[0]
	var title: String = lot[1]
	var address: String = lot[2]
	var label := address if title.is_empty() else title + (" · "+address if address else "")
	var floors: int = lot[3]
	var h: float = lot[4]
	var tint := Color(COLORS[key.hash()%COLORS.size()])
	if key == "69424":
		tint = Color("7db9a4")
		h = 23.5
		floors = 3
	var bottom: float = STREETS.data.raised.get(key,0)
	var existing := F.HOUSES.has(key) or key in ["11763697","357241749","2000648","2594681"]
	var outline := F.points(lot[5][0])
	var bounds := Rect2(outline[0],Vector2.ZERO)
	for pt in outline:
		bounds = bounds.expand(pt)
	if label and not directory.has(label):
		directory[label] = bounds.get_center()
	if key == "28966446":
		tint = Color("ac6141")
		h = 25
	if key in ["227969","2594690","2594679"]:
		h = 10.5
		floors = 0
		tint = Color("a65d44")
	if key in ["11763697","2594681","2000648"]:
		var plan := F.sheet(host,"MonumentPlan"+key,F.points(lot[6]),-.2,S.make(tint,S.Finish.PLASTER))
		plan.visible = false
		plan.set_meta("map_ink",Ink.BUILDING)
	if not existing:
		for point in F.points(lot[6]):
			roofs.add_vertex(Vector3(point.x,h,point.y))
	for ring in lot[5]:
		var points := F.points(ring)
		for i in points.size():
			var a := points[i-1]
			var b := points[i]
			if label:
				var count := maxi(1,ceili(a.distance_to(b)/25))
				for j in count:
					var mid := a.lerp(b,(j+.5)/count)
					var cell := Vector2i((mid/50).floor())
					if not addresses.has(cell):
						addresses[cell] = []
					addresses[cell].append([a,b,label])
			if not existing:
				var id := "%s/%.1f/%.1f/%d"%[key,points[0].x,points[0].y,i]
				if passages.has(id):
					for part in passages[id]:
						var sill := maxf(bottom,minf(4.5,h-.25)) if part[4] else bottom
						_wall(Vector2(part[0],part[1]),Vector2(part[2],part[3]),h,floors,tint,sill)
				else:
					_wall(a,b,h,floors,tint,bottom)
	if title and key in ["69424","11763697","1147588","1202918","1453436","2612859","102305449","2000648","2594681","28966446","1067948","1084724"]:
		sites[title] = bounds.get_center()
	buildings += 1


func _wall(a: Vector2,b: Vector2,h: float,floors: int,tint: Color,bottom: float) -> void:
	var length := a.distance_to(b)
	if length < .01 or h <= bottom:
		return
	var bays := maxf(1,roundf(length/3.6))
	var normal := (b-a).normalized()
	walls.set_normal(Vector3(normal.y,0,-normal.x))
	walls.set_color(tint)
	walls.set_uv2(Vector2(bays,floors))
	for corner in [0,1,2,2,1,3]:
		var p := a if corner<2 else b
		walls.set_uv(Vector2(0 if corner<2 else bays, maxi(1,floors) if corner%2 else 0))
		walls.add_vertex(Vector3(p.x,h if corner%2 else bottom,p.y))


func nearest(point: Vector2) -> String:
	var cell := Vector2i((point/50).floor())
	var best := 25.0
	var result := ""
	for x in range(-1,2):
		for z in range(-1,2):
			for row in addresses.get(cell+Vector2i(x,z),[]):
				var gap := point.distance_to(Geometry2D.get_closest_point_to_segment(point,row[0],row[1]))
				if gap < best:
					result = row[2]
					best = gap
	return result


func _kerbs() -> void:
	var poses: Array[Transform3D] = []
	for row in preload("res://scripts/world/isaac1899/curbs.json").data:
		var path := F.points(row)
		for i in range(1,path.size()):
			var delta := path[i]-path[i-1]
			if delta.length() < .05:
				continue
			var mid := path[i-1]+delta*.5
			var frame := Basis(Vector3.UP,-delta.angle())
			poses.append(Transform3D(frame.scaled_local(Vector3(delta.length()+.04,.16,.22)),Vector3(mid.x,.07,mid.y)))
	G.batch(host,"GraniteKerbs",BoxMesh.new(),S.make(Color("95867c"),S.Finish.QUAY_STONE),poses)


func _silhouettes() -> void:
	var sculpt := preload("res://scripts/world/landmark_sculpture.gd").new()
	var profiles := preload("res://scripts/world/capital1899/historic_architecture.gd").new(host.get_node("Kazan"))
	var granite := S.make(Color("945444"),S.Finish.QUAY_STONE)
	var bronze := G.solid_material(Color("43584d"))
	var gold := G.solid_material(Color("dca63a"))
	var column := G.group(host,"AlexanderColumn",Vector3(768.65,0,-87.4))
	G.box(column,"Base",Vector3.UP*1.1,Vector3(10,2.2,10),granite,true)
	G.box(column,"Plinth",Vector3.UP*6,Vector3(6,8,6),bronze,true)
	G.mesh_part(column,"Shaft",Vector3.UP*10,profiles._turned([
		[2.45,0],[2.45,.8],[1.84,1],[1.59,26.6],[2.15,27],[2.15,28]],48),granite)
	G.mesh_part(column,"Crown",Vector3.UP*38,profiles._turned([
		[2.3,0],[2.3,.55],[1.4,.75],[1.4,2.8],[1.55,3],[.58,4.2]],32),bronze)
	G.mesh_part(column,"Angel",Vector3.UP*42.2,sculpt.angel(),bronze).scale = Vector3.ONE*2.2
	var church := G.group(host,"ResurrectionChurch",Vector3(1405,25,281))
	church.rotation.y = -.95
	var onion := profiles._turned([[3,0],[4,1],[4.3,3],[4,4.4],[2.6,6],[1,7.5],[.12,9]],32)
	var drum := profiles._turned([[3.5,0],[3.5,10],[4,11],[4,12]],32)
	var red := S.make(Color("ad684a"),S.Finish.PLASTER)
	var blue := G.solid_material(Color("32899a"))
	for offset: Vector3 in [Vector3(-19,4,0),Vector3(0,0,9),Vector3(0,0,-9),Vector3(16,0,8),Vector3(16,0,-8)]:
		var tower := G.group(church,"Tower",offset)
		G.mesh_part(tower,"Drum",Vector3(0,-5,0),drum,red)
		G.mesh_part(tower,"Dome",Vector3.UP*7,onion,gold if offset.x<0 else blue)
		G.box(tower,"Finial",Vector3.UP*17,Vector3(.2,3,.2),gold)
		G.box(tower,"Cross",Vector3.UP*17.6,Vector3(1.7,.2,.2),gold)
	G.mesh_part(church,"Tent",Vector3(7,0,0),profiles._turned([
		[7,0],[7,10],[8,11],[7,14],[7.3,15],[2.2,42],[2.4,43]],8),bronze)
	G.mesh_part(church,"Dome",Vector3(7,43,0),onion,gold)
	G.box(church,"Finial",Vector3(7,53.8,0),Vector3(.25,4.4,.25),gold)
	G.box(church,"Cross",Vector3(7,54.3,0),Vector3(2,.25,.25),gold)
