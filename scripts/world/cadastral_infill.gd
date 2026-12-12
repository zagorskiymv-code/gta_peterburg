@tool
extends RefCounted
## Two dead slits between *existing* private party walls. Baseline 9 x 7
## physical samples per site hit only NorthernGround; no garden, gate,
## road, public pavement, quay or saved entrance. Other near wall pairs
## are active streets, alleys, gates, existing solids or historic reserves.
const Cad:=preload("res://scripts/world/cadastral_blocks.gd")
const P:=preload("res://scripts/world/courtyard_partition.gd")
const Guard:=preload("res://scripts/world/protected_zones.gd")
const F:=preload("res://scripts/world/district_facades.gd")
const G:=preload("res://scripts/world/district_geometry.gd")
const PAIRS:=[
	["GardenRearReturn","Infill/UrbanBlocks/EastPalaceCourt/GardenSouthReturn","Infill/ConnectedWellCourtyards/NorthEastWing"],
	["MuseumPartyReturn","Infill/AdditionalFrontages/MuseumLaneHouse","Infill/UrbanBlocks/QuayEastHouse"],
]
static func _bounds(poly:PackedVector2Array)->Rect2:
	var r:=Rect2(poly[0],Vector2.ZERO)
	for v in poly:r=r.expand(v)
	return r

static func build(world:Node3D)->void:
	var lots:Array[Dictionary]=[]
	for house:Node3D in world.get_tree().get_nodes_in_group(&"registered_city_buildings"):
		if not world.is_ancestor_of(house):continue
		var rec=house.get_meta(&"city_building")
		if rec.footprint.size()<3:continue
		var poly:=Cad.outline(house,rec.footprint)
		lots.append({"owner":house,"record":rec,"poly":poly,"bounds":_bounds(poly)})
	var root:Node3D
	for pair:Array in PAIRS:
		var first:=world.get_node_or_null(NodePath(pair[1])) as Node3D
		var second:=world.get_node_or_null(NodePath(pair[2])) as Node3D
		if not first or not second:continue
		var a=first.get_meta(&"city_building")
		var b=second.get_meta(&"city_building")
		var ba:=_bounds(Cad.outline(first,a.footprint))
		var bb:=_bounds(Cad.outline(second,b.footprint))
		# Skin follows the surveyed depth of both neighbours. Both frontage
		# lines are preserved; never extend farther outward than either house.
		var left:=maxf(ba.position.x,bb.position.x)
		var right:=minf(ba.end.x,bb.end.x)
		var north:=minf(ba.end.y,bb.end.y)
		var south:=maxf(ba.position.y,bb.position.y)
		var bounds:=Rect2(left,north,right-left,south-north)
		if bounds.size.y<1.6 or bounds.size.y>3.5 or bounds.size.x<6 or bounds.size.x>12:continue
		var poly:=PackedVector2Array([Vector2(right,north),Vector2(right,south),Vector2(left,south),Vector2(left,north)])
		var padded:=Geometry2D.offset_polygon(poly,1.35,Geometry2D.JOIN_MITER)
		if padded.size()!=1 or not Guard.allows_polygon(padded[0]):continue
		var safe:=true
		for lot in lots:
			var r=lot.record
			if r.has_main_entrance and Cad._distance(poly,Vector2(r.main_entrance.x,r.main_entrance.z))<1.05:
				safe=false
				break
			if lot.owner==first or lot.owner==second or not bounds.intersects(lot.bounds):continue
			for overlap:PackedVector2Array in Geometry2D.intersect_polygons(poly,lot.poly):
				if P.area(overlap)>0.01:safe=false
		if not safe:continue
		if not root:root=G.group(world,"StreetWallReturns")
		# A low secondary wing of the neighbouring address. Long lateral edges
		# are party walls; do not make six square metres into a new apartment
		# entrance. No separate entrance node or NPC address is fabricated.
		var site:=G.group(root,pair[0])
		site.set_meta(&"ap4_frontages",true)
		site.set_meta(&"ap4_character",&"quay")
		F.new().add_polygon_building(site,"HouseholdReturn",poly,5.78,2,Color("#bba894"),Color("#515855"),0.63,[],-0.05,[1,3])
		var wing:=site.get_node("HouseholdReturn")
		wing.set_meta(&"ap4_parent_house_id",a.id)
		wing.add_to_group(&"ap4_party_wall_returns")
