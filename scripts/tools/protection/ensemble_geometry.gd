extends RefCounted
## Survey the actual constructed map, never infer a sanctuary from an arbitrary
## landmark radius. The live survey is used only by tests/capture, not per frame.
const LAND := {
	"IsaacCathedral":"Landmarks/SaintIsaacsCathedral",
	"IsaacSquare":"Landmarks/SaintIsaacGarden",
	"IsaacParvis":"Landmarks/IsaacStoneParvis",
	"IsaacNorthWalk":"Landmarks/IsaacNorthWalk",
	"IsaacEastWalk":"Landmarks/IsaacEastWalk",
	"IsaacCrossStreet":"Landmarks/IsaacCrossStreet",
	"IsaacGardenFront":"Infill/UrbanBlocks/IsaacSouthCourtyard",
	"IsaacWestGarden":"Infill/UrbanBlocks/IsaacWestGarden",
	"IsaacGardenLaneCourt":"ResidentialCourts/IsaacGardenLaneCourt",
	"IsaacBypass":"NevskyProspekt/IsaacBypass",
	"AdmiraltyForecourt":"Landmarks/AdmiraltyForecourt",
	"AdmiraltyForecourt2":"Landmarks/AdmiraltyForecourt2",
	"PalaceSquare":"Landmarks/PalaceSquare",
	"AlexanderColumn":"Landmarks/PalaceSquare/AlexanderColumn",
	"WinterPalace":"Landmarks/WinterPalace",
	"GeneralStaff":"Landmarks/GeneralStaff",
	"PalaceApproach":"Landmarks/PalaceApproach",
	"PalacePromenade":"Infill/UrbanBlocks/PalaceSidePromenade",
	"Kresty":"PalaceEastQuarter/EastPrison",
	"KrestyLimeWalk":"PalaceEastQuarter/PlantingBed",
}
const VIEWS := { "IsaacSquare":"IsaacCathedral", "NevskyIsaac":"IsaacCathedral",
	"IsaacBypassWest":"IsaacCathedral", "GeneralStaffArch":"GeneralStaff",
	"PalaceTurn":"PalaceSquare" }
const PrisonSurvey := preload("res://scripts/tools/protection/prison_instance_survey.gd")
const EAST := preload("res://scripts/world/palace_east_quarter.gd")

static func vertices(n: Node3D) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var nodes: Array[Node] = [n]
	nodes.append_array(n.find_children("*","Node3D",true,false))
	for child in nodes:
		var b: AABB
		if child is MeshInstance3D and child.mesh:
			b = child.mesh.get_aabb()
		elif child is CollisionShape3D and child.shape:
			# Includes the actual cold prison floor/walls; MM extents on a
			# dummy renderer are not authoritative. No renderer-derived AABBs.
			var m: ArrayMesh = child.shape.get_debug_mesh()
			if m == null: continue
			b = m.get_aabb()
		else: continue
		var t: Transform3D = child.global_transform
		for i in 8:
			var p := t * b.get_endpoint(i)
			pts.append(Vector2(p.x,p.z).snapped(Vector2(0.001,0.001)))
	return pts

static func hull(pts: PackedVector2Array) -> Array:
	var result := []
	var h := Geometry2D.convex_hull(pts)
	for i in maxi(0,h.size()-1):
		result.append([snappedf(h[i].x,0.001),snappedf(h[i].y,0.001)])
	return result

static func survey(world: Node3D) -> Array:
	var list := []
	var by_id := {}
	for id: String in LAND:
		var n := world.get_node_or_null(LAND[id]) as Node3D
		if not n:
			push_error("Missing protected group: "+LAND[id])
			return []
		var pts := vertices(n)
		if id=="Kresty":
			var probe:=PrisonSurvey.new()
			# Test-only constructor instrumentation; no physics/process frame
			# ticks before removal, and the original landmark is never edited.
			probe.position=Vector3(10000,-10000,0)
			world.add_child(probe)
			for xy in probe.flat_corners:
				var v:=n.to_global(Vector3(xy.x,0,xy.y))
				pts.append(Vector2(v.x,v.z).snapped(Vector2(0.001,0.001)))
			probe.free()
		var p := hull(pts)
		if p.size() < 3:
			push_error("Empty protected footprint: "+LAND[id])
			return []
		by_id[id] = pts
		list.append({"id":id,"kind":"land","source":LAND[id],"polygon":p})
	# Land between the compound and its original lime-tree walk is part of
	# the estate too. Four specific trees, not the entire eastern neighbourhood.
	var grounds := PackedVector2Array(by_id.Kresty)
	grounds.append_array(by_id.KrestyLimeWalk)
	for i in 4:
		var tree_name := "Linden" if i == 0 else "Linden"+str(i+1)
		grounds.append_array(vertices(world.get_node("PalaceEastQuarter/"+tree_name)))
	list.append({"id":"KrestyEstate","kind":"land","source":"PalaceEastQuarter/{EastPrison,PlantingBed,Linden..Linden4}","polygon":hull(grounds)})
	for tag: String in VIEWS:
		var path := "ReviewViews/"+tag
		var eye: Vector3 = world.get_node(path).global_position
		var pts := PackedVector2Array(by_id[VIEWS[tag]])
		pts.append(Vector2(eye.x,eye.z))
		list.append({"id":tag+"Sight","kind":"view","source":path+" to "+LAND[VIEWS[tag]],"polygon":hull(pts)})
	# Centre of the public street serving the actual gate, not a fictional
	# camera/radius. Preserve approach to outer wall silhouette in both directions.
	var pts := PackedVector2Array(by_id.Kresty)
	var street: Rect2 = EAST.STREETS[1]
	pts.append(Vector2(EAST.GATE.x,street.end.y))
	list.append({"id":"KrestyGateApproach","kind":"view","source":"PalaceEastQuarter/EastPrison + PalaceEast.STREETS[1]","polygon":hull(pts)})
	return list
