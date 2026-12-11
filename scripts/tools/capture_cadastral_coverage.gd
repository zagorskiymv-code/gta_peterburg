extends SceneTree
## Read-only final city inventory, including rejected parcels and addresses.
## godot --headless --path . --script res://scripts/tools/capture_cadastral_coverage.gd -- /tmp/ledger.json
const Cad:=preload("res://scripts/world/cadastral_blocks.gd")
const I:=preload("res://scripts/world/cadastral_inventory.gd")
const Guard:=preload("res://scripts/world/protected_zones.gd")
const P:=preload("res://scripts/world/courtyard_partition.gd")
const RESERVED:={
	"MainStreetNorthWing":"Street-wing clearance after repair of its former overlap with EastNorth; keep the surveyed side gap rather than undoing the correction.",
	"NorthernTenement":"BasementDetails on its real front, pavement east, established Isaac courtyard and planted garden west. No adjacent vacant entrance-size return.",
	"EastPrintingSupply":"Eastern edge of the original printing/market quarter: public market space in front, less than a courtyard depth behind. Preserve the service yard.",
	"SouthwestCourt":"Opposite WestLaneCorner and PerimeterLink, rear walls already within 0.4 m. Not a second usable courtyard.",
	"GardenMerchantAnnex":"Lane entrance and existing canal garden: the 0.75 m interval also contains LowerCourtNorthRange's door landing.",
	"LowerCourtNorthRange":"Stable northern door opens towards the 0.75 m interval with GardenMerchantAnnex; preserve landing and canal approach.",
	"CanalNorthEnd":"The real door landing is in the 0.75 m interval to InnerCanalCourtyardHouse. Do not infill across it.",
	"GardenFrontage":"Physical lawn/planting on the garden face, quay edge on the opposite face; historic garden is not a housing reserve.",
	"VoznesenskySouthRange":"Bound by the existing InnerCanalCourtyardHouse and Voznesensky garden/paving; no vacant independent residential parcel.",
	"WestAdmiraltyWorkshop":"Working workshop on the west Admiralty edge; preserve its service strip, not a residential courtyard.",
}
var world:Node3D
var houses:Array[Dictionary]=[]
func _initialize()->void:_run.call_deferred()

func _coords(poly:PackedVector2Array)->Array:
	var list:Array=[]
	for p in poly:list.append([snappedf(p.x,0.001),snappedf(p.y,0.001)])
	return list

func _bounds(poly:PackedVector2Array)->Rect2:
	var r:=Rect2(poly[0],Vector2.ZERO)
	for v in poly:r=r.expand(v)
	return r

func _adjacent(a:PackedVector2Array,b:PackedVector2Array)->bool:
	for i in a.size():
		var p:=a[i]
		var q:=a[(i+1)%a.size()]
		var t:=p.direction_to(q)
		var n:=Vector2(-t.y,t.x)
		for j in b.size():
			var c:=b[j]-p
			var d:=b[(j+1)%b.size()]-p
			if maxf(absf(c.dot(n)),absf(d.dot(n)))>0.21:continue
			if minf(p.distance_to(q),maxf(c.dot(t),d.dot(t)))-maxf(0,minf(c.dot(t),d.dot(t)))>0.70:return true
	return false

func _parcel_info(block:Node3D)->Dictionary:
	var before:=2 if block.name==&"ConnectedWellCourtyards" else 1
	var vertices:=PackedVector2Array()
	for h in houses:
		if h.node.get_parent()==block:vertices.append_array(h.poly)
	var hull:=Geometry2D.convex_hull(vertices)
	if hull.size()>2 and hull[0].is_equal_approx(hull[-1]):hull.resize(hull.size()-1)
	var raw:PackedVector2Array=block.get_meta(&"ap4_parcel",hull)
	var pad:=Geometry2D.offset_polygon(raw,1.35,Geometry2D.JOIN_MITER)
	var reason:=Guard.rejection_reason(pad[0]) if pad.size()==1 else "invalid envelope"
	var rows:Array=block.get_meta(&"ap4_courts",[])
	var ids:Array=[]
	var court_data:Array=[]
	var sites:Dictionary={}
	for h in houses:
		if h.node.get_parent()==block: ids.append(h.id)
	for row in rows:
		var gates:Array=[]
		for g in row.gates:
			gates.append(g.id)
			sites[g.id]=true
		court_data.append({"id":row.id,"type":row.archetype,"polygon_xz":_coords(row.polygon),"gates":gates})
	return {"path":str(world.get_path_to(block)),"before":before,"after":rows.size() if not rows.is_empty() else before,
		"status":"reconstructed" if not rows.is_empty() else "preserved","protected_reason":reason,
		"parcel_xz":_coords(raw),"registered_wings":ids,"courts":court_data,"gates":sites.keys()}

func _run()->void:
	change_scene_to_file("res://scenes/world/petersburg_district.tscn")
	await scene_changed
	world=current_scene
	for h:Node3D in get_nodes_in_group(&"registered_city_buildings"):
		if not world.is_ancestor_of(h):continue
		var r=h.get_meta(&"city_building")
		if r.footprint.size()<3:continue
		var poly:=Cad.outline(h,r.footprint)
		houses.append({"id":str(r.id),"record":r,"node":h,"poly":poly,"bounds":_bounds(poly)})
	var blocks:Dictionary={}
	for b in get_nodes_in_group(&"perimeter_courtyards")+world.get_node("Infill/UrbanBlocks/NevaWellCourtyards").get_children()+[world.get_node("Infill/ConnectedWellCourtyards")]:
		if Cad.TYPE.has(String(b.name)):blocks[String(b.name)]=_parcel_info(b)
	for path in I.SITES:
		var b:=world.get_node(NodePath(path))
		blocks[String(b.name)]=_parcel_info(b)
	var book:Dictionary={}
	var counts:Dictionary={}
	for h in houses:
		var neighbors:Array=[]
		var shared:Array=[]
		var node:Node3D=h.node
		var r=h.record
		for other in houses:
			if h.node==other.node or not h.bounds.grow(.22).intersects(other.bounds):continue
			if _adjacent(h.poly,other.poly):neighbors.append(other.id)
			for poly:PackedVector2Array in Geometry2D.intersect_polygons(h.poly,other.poly):
				if P.area(poly)>0.05:shared.append(other.id)
		var transformed:=node.get_parent().is_in_group(&"ap4_city_block")
		var parcel:=String(node.get_parent().name)
		var inflated:=Geometry2D.offset_polygon(h.poly,1.35,Geometry2D.JOIN_MITER)
		var protected:=Guard.rejection_reason(inflated[0]) if inflated.size()==1 else "invalid footprint"
		var status: String
		var detail: String
		if node.is_in_group(&"ap4_party_wall_returns"):
			status="new_ancillary_return"; detail=String(node.get_meta(&"ap4_parent_house_id"))
		elif transformed:
			status="in_cadastral_block"; detail=parcel
		elif not protected.is_empty() or (blocks.has(parcel) and blocks[parcel].status=="preserved"):
			status="protected";detail=protected if not protected.is_empty() else str(blocks[parcel].protected_reason)
		elif str(world.get_path_to(node)).begins_with("Landmarks/"):
			status="landmark_ensemble";detail=str(world.get_path_to(node.get_parent()))
		elif String(r.purpose) in ["civic","shop","warehouse"]:
			status="existing_use";detail=String(r.purpose)
		elif RESERVED.has(String(node.name)):
			status="retained_site";detail=RESERVED[String(node.name)]
		elif not neighbors.is_empty():
			status="existing_shared_frontage";detail="Measured neighbouring party wall >=0.70 m, gap <=0.21 m; not counted as a new well."
		elif not shared.is_empty():
			status="existing_overlap";detail="Existing lot conflict, never classify as vacant ground."
		else:
			status="unclassified_residential";detail="Review; do not assume this land is safe to infill."
		counts[status]=int(counts.get(status,0))+1
		book[h.id]={"path":str(world.get_path_to(node)),"purpose":r.purpose,"status":status,"reason":detail,
			"neighbours":neighbors,"volume_overlaps":shared,"polygon_xz":_coords(h.poly),
			"configuration":str(node.get_meta(&"ap4_configuration",""))}
	var output:=OS.get_cmdline_user_args()
	if output.size()==1:
		var f:=FileAccess.open(output[0],FileAccess.WRITE)
		if f:
			f.store_string(JSON.stringify({"revision_basis":"13d66670256706efc7d32383e308108065831700","counts":counts,"parcels":blocks,"addresses":book},"\t"))
			f.close()
	print("CADASTRAL COVERAGE parcels=",blocks.size()," houses=",book.size()," classes=",counts)
	for k in book:
		if book[k].status=="unclassified_residential":print("REVIEW ",k)
	for k in blocks:
		if blocks[k].status=="preserved":print("PRESERVE ",k," ",blocks[k].protected_reason)
	quit()
