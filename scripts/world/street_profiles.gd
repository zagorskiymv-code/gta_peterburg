@tool
extends RefCounted

## Select *authored surfaces*, not geometry in a bounding box. Shared meshes
## and their material resources stay immutable. Never style bridges, plazas,
## lawns, gardens, water, or an entire slab touching a protected ensemble.
const Zones := preload("res://scripts/world/protected_zones.gd")
const Paving := preload("res://materials/period_street.gdshader")
# id: original nineteenth-century paving recipe, stone/wood dimensions in metres.
# Retain the actual surveyed street width and gate-mouth exceptions at all grades.
const SPECS := {
	&"avenue": [2, Vector2(.18,.12), "77644d"],
	&"trade": [2, Vector2(.16,.11), "786653"],
	&"residential": [0, Vector2(.25,.19), "85796b"],
	&"alley": [0, Vector2(.21,.16), "7a7164"],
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
const STREET_NAMES := {"EastQuayLane":"НАБЕРЕЖНЫЙ ПЕР.","GardenLane":"САДОВЫЙ ПЕР.","WorkshopLane":"РЕМЕСЛЕННЫЙ ПЕР.","CrossStreetContinuation":"ПОПЕРЕЧНАЯ УЛ.","SouthQuarterStreet":"ЮЖНАЯ УЛ.","MerchantServiceLane":"КУПЕЧЕСКІЙ ПЕР.","CanalLoadingLane":"СКЛАДСКОЙ ПЕР.","LaneToMain":"ПРОѢЗДНОЙ ПЕР.","WestLaneLink":"ЗАПАДНЫЙ ПЕР."}
const WALKS := ["SouthWalkWest","SouthWalkEast","CrossStreetFlagstones","Sidewalk","SouthStreetWalk","InlandFootway","SouthernEmbankmentFootway","WestBlockFootway","LaneWestFootway","LaneEastFootway","SouthBlockFootway","LinkStreetFootway"]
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
			shape.material_override = material(kind)
			survey.surfaces[key] = kind
			survey.profiles[kind] = int(survey.profiles.get(kind, 0))+1
			if STREET_NAMES.has(title):survey.street_names[key]={"name":STREET_NAMES[title],"rect":rect}
			var site := {"rect":rect, "grade":bounds.end.y, "kind":kind}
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
	return survey

static func rectangle(r: Rect2) -> PackedVector2Array:
	return PackedVector2Array([r.position, Vector2(r.end.x,r.position.y), r.end, Vector2(r.position.x,r.end.y)])

func material(kind: StringName) -> ShaderMaterial:
	if _materials.has(kind): return _materials[kind]
	var row: Array = [3,Vector2(.81,.52),"a49b89"] if kind==&"walk" else SPECS[kind]
	var mat:=ShaderMaterial.new(); mat.shader=Paving
	mat.set_shader_parameter(&"pattern", row[0]); mat.set_shader_parameter(&"module", row[1]); mat.set_shader_parameter(&"stone",Color(row[2])); _materials[kind]=mat
	return mat
