@tool
extends RefCounted

## Select *authored surfaces*, not geometry in a bounding box. Shared meshes
## and their material resources stay immutable. Never style bridges, plazas,
## lawns, gardens, water, or an entire slab touching a protected ensemble.
const Geometry := preload("res://scripts/world/district_geometry.gd")
const Zones := preload("res://scripts/world/protected_zones.gd")
const Paving := preload("res://materials/period_street.gdshader")
# id: original nineteenth-century paving recipe, stone/wood dimensions in metres.
# Retain the actual surveyed street width and gate-mouth exceptions at all grades.
const SPECS := {
	&"avenue": [2, Vector2(.18,.12), "77644d"],
	&"trade": [2, Vector2(.16,.11), "786653"],
	&"residential": [4, Vector2(.25,.19), "85796b"],
	&"alley": [4, Vector2(.21,.16), "7a7164"],
	&"canal": [1, Vector2(.25,.15), "857f76"],
	&"embankment": [1, Vector2(.29,.17), "88827a"],
	&"artisan": [0, Vector2(.27,.20), "867763"],
	&"industrial": [1, Vector2(.30,.20), "797267"],
	&"service": [0, Vector2(.21,.17), "746b5f"],
}
const KINDS := {
	"NevskyRoad":&"avenue", "MainSouth":&"trade", "CrossStreet":&"trade", "CrossStreetContinuation":&"trade", "OuterBankStreet":&"trade", "MarketPassage":&"trade",
	"WestStreet":&"residential", "SouthernCrossStreet":&"residential", "SouthQuarterStreet":&"residential", "GardenLane":&"residential", "LaneToMain":&"residential",
	"Lane":&"alley", "WestLaneLink":&"alley", "CanalGardenLane":&"alley", "EastQuayLane":&"canal", "InnerQuayLane":&"canal", "NorthernQuayStreet":&"canal",
	"SouthernEmbankmentRoad":&"embankment", "WorkshopLane":&"artisan", "WorkshopCourtFloor":&"artisan", "CanalLoadingLane":&"industrial", "CanalServiceSpur":&"industrial",
	"MerchantServiceLane":&"service", "MainStreetServicingCourt":&"service", "CanalServiceCourt":&"service",
}
# The avenue, its original main block, the two seams and the canal bridge
# project the same setts in world XZ. Keep that material through the junction
# and its four approach slabs. End-grain still belongs in the market passages.
const THROUGH_STREETS := ["MainSouth", "CrossStreet", "OuterBankStreet", "CrossStreetContinuation"]
const STREET_NAMES := {"EastQuayLane":"НАБЕРЕЖНЫЙ ПЕР.","GardenLane":"САДОВЫЙ ПЕР.","WorkshopLane":"РЕМЕСЛЕННЫЙ ПЕР.","CrossStreetContinuation":"ПОПЕРЕЧНАЯ УЛ.","SouthQuarterStreet":"ЮЖНАЯ УЛ.","MerchantServiceLane":"КУПЕЧЕСКІЙ ПЕР.","CanalLoadingLane":"СКЛАДСКОЙ ПЕР.","LaneToMain":"ПРОѢЗДНОЙ ПЕР.","WestLaneLink":"ЗАПАДНЫЙ ПЕР."}
const WALKS := ["WorkshopFootway","SouthWalkWest","SouthWalkEast","CrossStreetFlagstones","Sidewalk","SouthStreetWalk","InlandFootway","SouthernEmbankmentFootway","WestBlockFootway","LaneWestFootway","LaneEastFootway","SouthBlockFootway","LinkStreetFootway"]
const ROOTS := ["NevskyProspekt/Avenue", "Streets", "Infill/SideStreets", "Infill/UrbanBlocks/WesternResidentialBlock", "Infill/UrbanBlocks/MainStreetWesternBlock", "Infill/SouthernPerimeterBlocks", "Infill/CompletedStreetBlocks", "QuayAndCourtyardRoutes/NevaPromenade", "EastBankQuarter", "EastBankQuarter/CraftCourtyard", "EastBankQuarter/EastMarket", "Infill/UrbanBlocks/StoneMarket"]
var _materials: Dictionary = {}

func build(city: Node3D, batches: RefCounted) -> Dictionary:
	var survey := {"surfaces":{}, "street_names":{}, "retained":{}, "profiles":{}, "walks":0, "gutter_metres":0.0}
	var roads: Array[Dictionary] = []
	var walks: Array[Dictionary] = []
	for path: String in ROOTS:
		var district := city.get_node_or_null(NodePath(path))
		if not district: continue
		for child in district.get_children():
			var shape := child as MeshInstance3D
			if not shape or not shape.mesh: continue
			var title := String(shape.name).rstrip("0123456789")
			var walk := title in WALKS
			if not walk and not KINDS.has(title): continue
			var bounds := shape.global_transform * shape.get_aabb()
			var rect := Rect2(Vector2(bounds.position.x,bounds.position.z),Vector2(bounds.size.x,bounds.size.z))
			var key := String(city.get_path_to(shape))
			var kind: StringName = &"walk" if walk else KINDS[title]
			if not Zones.allows_polygon(rectangle(rect)):
				survey.retained[key] = kind # original paving, no writes even to metadata
				continue
			if title in THROUGH_STREETS:
				# Still participates in the public gutter and address survey below.
				survey.retained[key] = kind
			else:
				shape.material_override = material(kind)
				survey.surfaces[key] = kind
				survey.profiles[kind] = int(survey.profiles.get(kind, 0))+1
			if STREET_NAMES.has(title):survey.street_names[key]={"name":STREET_NAMES[title],"rect":rect}
			# Drains sit at the edge, below the centre of a crowned road.
			var grade := bounds.position.y if shape.mesh.has_meta(&"rectangular_road") else bounds.end.y
			var site := {"rect":rect, "grade":grade, "kind":kind}
			if walk:
				survey.walks += 1
				walks.append(site)
			else: roads.append(site)
	# Only matching, touching road/walk edges gain a shallow granite lip and an
	# open runnel; never stripe across a junction or alter a single wheel collider.
	for walk in walks:
		for road in roads:
			var a: Rect2=walk.rect; var b: Rect2=road.rect
			for axis in 2:
				var other := 1-axis
				var low:=maxf(a.position[other], b.position[other])+.14
				var high:=minf(a.end[other], b.end[other])-.14
				if high-low < 1.0: continue
				for side: int in [-1,1]:
					var edge:=a.position[axis] if side<0 else a.end[axis]
					var opposite:=b.end[axis] if side<0 else b.position[axis]
					if absf(edge-opposite)>.021: continue
					var center:=Vector2.ZERO; center[axis]=edge; center[other]=(low+high)*.5
					var direction:=Vector2.ZERO; direction[axis]=side
					batches.runnel(center, direction, low, high, float(walk.grade), float(road.grade))
					survey.gutter_metres += high-low
	_frontage_walks(city, survey)
	return survey


func _frontage_walks(city: Node3D, survey: Dictionary) -> void:
	# Surveyed gaps between existing kerbs and street walls. Bounds are
	# west/north/east/south in metres; stop at each road mouth, gate and ramp.
	# Every group shares one visible mesh and a compound of matching boxes.
	var streets := city.get_node("Streets") as Node3D
	_walk_batch(streets, survey, "SouthFrontageFootway", 0.065, [
		Vector4(-8, 32.5, -7, 49.8), Vector4(-7.8, 49.8, -7, 65),
		Vector4(7, 25.1, 8.5, 45.9), Vector4(7, 45.9, 7.825, 53.9),
		# The SouthernCornerCourt threshold already slopes from x=7 to 7.825.
		Vector4(7, 55.9, 7.825, 64.9),
	])
	_walk_batch(streets, survey, "WestFrontageFootway", 0.044, [
		Vector4(-54, 31, -53, 65), Vector4(-53, 63.5, -42, 65),
		Vector4(-42, 64.3, -34.3, 65), Vector4(-34.3, 63.5, -17.8, 65),
		Vector4(-17.8, 64.3, -7.8, 65),
		Vector4(-30.45, 31, -8, 32.5), Vector4(-8, 31, -7, 32.5),
	])
	# Join the Linden and Orangery frontage stone to the existing lane edges.
	# Preserve the grass verges and the separate returns across the gates.
	var east := city.get_node("EastBankQuarter") as Node3D
	_walk_batch(east, survey, "LindenFootway", 0.025, [
		Vector4(102, -79.5, 104, -35), Vector4(141.4, -79.5, 145, -35),
		Vector4(153, -75, 155.5, -35),
	])
	_walk_batch(east, survey, "OrangeryFootway", 0.025, [
		Vector4(102, -19, 103, 45.05), Vector4(142, -19, 145, 45.05),
		Vector4(153, -19, 155, 45.05),
	])


func _walk_batch(parent: Node3D, survey: Dictionary, label: String, grade: float,
		rects: Array[Vector4]) -> void:
	var body := StaticBody3D.new()
	body.name = label + "Collision"
	body.collision_mask = 0
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for edges in rects:
		var rect := Rect2(edges.x, edges.y, edges.z - edges.x, edges.w - edges.y)
		if not Zones.allows_polygon(rectangle(rect)):
			continue
		var center := rect.get_center()
		var at := parent.to_local(Vector3(center.x, grade - 0.08, center.y))
		var slab := BoxMesh.new()
		slab.size = Vector3(rect.size.x, 0.16, rect.size.y)
		surface.append_from(slab, 0, Transform3D(Basis.IDENTITY, at))
		var collision := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = slab.size
		collision.shape = shape
		collision.position = at
		body.add_child(collision)
	if body.get_child_count() == 0:
		body.free()
		return
	parent.add_child(body)
	var walk := Geometry.mesh_part(parent, label, Vector3.ZERO, surface.commit(), material(&"walk"))
	walk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	survey.surfaces[String(parent.get_parent().get_path_to(walk))] = &"walk"
	survey.profiles[&"walk"] = int(survey.profiles.get(&"walk", 0)) + 1
	survey.walks += 1


static func rectangle(r: Rect2) -> PackedVector2Array:
	return PackedVector2Array([r.position, Vector2(r.end.x,r.position.y), r.end, Vector2(r.position.x,r.end.y)])

func material(kind: StringName) -> ShaderMaterial:
	if _materials.has(kind): return _materials[kind]
	var row: Array = [3,Vector2(.81,.52),"a49b89"] if kind==&"walk" else SPECS[kind]
	var mat:=ShaderMaterial.new(); mat.shader=Paving
	mat.set_shader_parameter(&"pattern", row[0]); mat.set_shader_parameter(&"module", row[1]); mat.set_shader_parameter(&"stone",Color(row[2])); _materials[kind]=mat
	return mat
