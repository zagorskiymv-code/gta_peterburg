@tool
extends RefCounted
## Rules attach to the existing road-facing lots, not a second city generator.
## Site names resolve to physical footprints at build time. Fractions below
## select a return wing along that particular surveyed plot; no world grid.
const Guard := preload("res://scripts/world/protected_zones.gd")
const G := preload("res://scripts/world/district_geometry.gd")
const P := preload("res://scripts/world/courtyard_partition.gd")
const Returns := preload("res://scripts/world/courtyard_transverse_range.gd")
const TYPE := {
	"LindenFountainCourt":&"garden","OrangeryLodgings":&"garden",
	"EastGardenStreetCourt":&"intimate","CompositorsCourt":&"artisan","CustodiansQuayCourt":&"irregular",
	"OuterRowCourt":&"winged","SouthQuayCourt":&"service","SouthernCornerCourt":&"narrow_well",
	"NorthMerchantCourt":&"merchant","NorthernQuayCourt":&"narrow_well","MillionnayaLaneCourt":&"winged",
	"WestBoundaryCourt":&"narrow_well","AdmiraltyCrossCourt":&"irregular","IsaacGardenLaneCourt":&"intimate",
	"PalaceServiceCourt":&"service","BindersCourt":&"large_rectangular","JoinersCourt":&"artisan",
	"DyersCourt":&"artisan","CartersCourt":&"service","IsaacSquareCourt":&"intimate",
	"MarketTrapezoidCourt":&"trapezoid","NevaHexagonalCourt":&"through","MerchantPentagonalCourt":&"merchant",
	"WorkshopOctagonalCourt":&"through","QuayRentalCourt":&"through","ConnectedWellCourtyards":&"linked",
	"WesternResidentialBlock":&"through","MainStreetWesternBlock":&"narrow_well",
}
# x/y = normal in local survey axes, z = station as a fraction of projected
# length. Different rows form a triangular return, parallel wells, or a skew
# wing along a canal parcel. Don't partition existing gardens or tiny wells.
const TRANSVERSE := {
	"BindersCourt":[Vector3(1,1,0.19)],
	"JoinersCourt":[Vector3(-1,1,0.18)],
	"DyersCourt":[Vector3(1,0,0.18)],
	"CartersCourt":[Vector3(0,1,0.155),Vector3(0,1,0.82)],
	"NorthernQuayCourt":[Vector3(0,1,0.16)],
	"MillionnayaLaneCourt":[Vector3(0,1,0.84)],
	"NorthMerchantCourt":[Vector3(0,1,0.17)],
	"MarketTrapezoidCourt":[Vector3(-0.15,1,0.72)],
	"NevaHexagonalCourt":[Vector3(0,1,0.24),Vector3(0,1,0.53),Vector3(0,1,0.80)],
	"MerchantPentagonalCourt":[Vector3(0,1,0.64)],
	"WorkshopOctagonalCourt":[Vector3(0,1,0.75)],
	"WesternResidentialBlock":[Vector3(0,1,0.27),Vector3(0,1,0.56),Vector3(0,1,0.85)],
}
static func xy(block: Node3D,v: Vector2) -> Vector2:
	var p := block.to_global(Vector3(v.x,0,v.y))
	return Vector2(p.x,p.z)

static func outline(block: Node3D, poly: PackedVector2Array) -> PackedVector2Array:
	var world := PackedVector2Array()
	for p in poly: world.append(xy(block,p))
	return world

static func admit(block: Node3D, outer: PackedVector2Array) -> bool:
	if not TYPE.has(String(block.name)) or not block.is_inside_tree(): return false
	var world := outline(block,outer)
	var inflated := Geometry2D.offset_polygon(world,1.35,Geometry2D.JOIN_MITER)
	if inflated.size()!=1: return false
	var reason := Guard.rejection_reason(inflated[0])
	if not reason.is_empty():
		# Even metadata on an excluded site is left alone.
		return false
	block.set_meta(&"ap4_parcel",world)
	block.set_meta(&"ap4_frontages",true)
	var name_text := String(block.name)
	var character: StringName = &"residential"
	if name_text in ["BindersCourt","JoinersCourt","DyersCourt","WorkshopOctagonalCourt","CompositorsCourt"]: character=&"artisan"
	if name_text.contains("Quay") or name_text.begins_with("Neva"): character=&"quay"
	if name_text.contains("Merchant") or name_text.contains("Market"): character=&"commercial"
	if name_text=="EastGardenStreetCourt":
		character=&"experiment_1899"
		block.set_meta(&"ap4_experiment_1899",true)
	block.set_meta(&"ap4_character",character)
	return true

static func gate(id: String, outer: Vector2, inner: Vector2, width: float, external := true) -> Dictionary:
	return {"id":id,"outer":outer,"inner":inner,"width":width,"external":external}

static func _distance(poly: PackedVector2Array, p: Vector2) -> float:
	if Geometry2D.is_point_in_polygon(p,poly): return 0
	var d := INF
	for i in poly.size():
		d=minf(d,p.distance_to(Geometry2D.get_closest_point_to_segment(p,poly[i],poly[(i+1)%poly.size()])))
	return d

## The subdivider emits disjoint traversable yards and real cross-wings in the
## SAME lot used by the registry. Cut positions are rejected if they would
## bury a saved entry, physical lamp, street gate or original sky-ray sample.
static func make(block: Node3D, inner: PackedVector2Array, gates: Array, grade: float, legacy_probes: bool) -> void:
	if not block.has_meta(&"ap4_parcel"): return
	var key := String(block.name)
	# Exact shared edges between the inherited floor and its threshold leave
	# one ray-width unsupported on these plots. A shallow sill underneath the
	# existing stones bridges the collision seam, with a 2 mm raised crown.
	for g: Dictionary in gates:
		if (key in ["MarketTrapezoidCourt","WorkshopOctagonalCourt"] and g.outer.x<g.inner.x) or key=="CompositorsCourt":
			var lip: Vector2=g.inner if key=="CompositorsCourt" else g.outer
			var dir: Vector2=(g.inner-g.outer).normalized()
			var sill:=G.collider(block,"ThresholdBedding",Vector3(lip.x,grade-0.048,lip.y),Vector3(g.width-0.14,0.10,0.60))
			sill.rotation.y=atan2(dir.x,dir.y)
	var keep := PackedVector2Array()
	var mid := P.center(inner)
	if legacy_probes:
		keep.append(mid)
		for p in inner: keep.append(mid.lerp(p,0.44))
	for g: Dictionary in gates: keep.append(g.inner)
	for child in block.get_children():
		if child.has_meta(&"city_building"):
			var record=child.get_meta(&"city_building")
			if record.has_main_entrance:
				var p := block.to_local(record.main_entrance)
				var landing:=Vector2(p.x,p.z)
				if _distance(inner,landing)<0.80: keep.append(landing)
		elif child is Node3D and String(child.name).to_lower().contains("lamp"):
			keep.append(Vector2(child.position.x,child.position.z))
	var cells: Array[PackedVector2Array]=[inner]
	var built: Array[Dictionary]=[]
	var renderer: RefCounted
	for spec: Vector3 in TRANSVERSE.get(key,[]):
		var n := Vector2(spec.x,spec.y).normalized()
		var s := P.extent(inner,n)
		var d := lerpf(s.x,s.y,spec.z)
		for i in cells.size():
			var split := P.divide(cells[i],n,d,keep)
			if split.is_empty(): continue
			var title := "ServiceReturn%02d"%(built.size()+1)
			if renderer==null: renderer=Returns.new()
			renderer.build(block,title,split)
			split["id"]=title
			built.append(split)
			cells[i]=split.a
			cells.insert(i+1,split.b)
			break
	var cell_gates: Array=[]
	for cell in cells: cell_gates.append([])
	for g: Dictionary in gates: cell_gates[_nearest(cells,g.inner)].append(g)
	for split in built:
		var id := String(split.id)
		var width := float(split.span)*3.6/P.ARCH_SPAN
		cell_gates[_nearest(cells,split.near)].append(gate(id,split.far,split.near,width,false))
		cell_gates[_nearest(cells,split.far)].append(gate(id,split.near,split.far,width,false))
	var rows: Array[Dictionary]=[]
	for i in cells.size():
		var cg: Array=cell_gates[i]
		var role: StringName=TYPE[key] if i==0 else (&"linked" if cg.size()>1 else &"service")
		# Retain a through parcel's actual use even when the external passages
		# happen to open into its central rather than first pocket.
		if cg.filter(func(g: Dictionary)->bool: return g.external).size()>=2: role=&"through"
		var point := P.center(cells[i])
		if role==&"garden" and not cg.is_empty():
			var g: Dictionary = cg[0]
			point=g.inner+(g.inner-g.outer).normalized()*1.25
		var wg: Array[Dictionary]=[]
		var walks: Array[PackedVector2Array]=[]
		for g: Dictionary in cg:
			var a := xy(block,g.outer)
			var b := xy(block,g.inner)
			wg.append(gate(key+"/"+String(g.id),a,b,g.width,g.external))
			walks.append(PackedVector2Array([b,xy(block,point)]))
		var links := PackedVector2Array()
		if not wg.is_empty(): links.append(wg[0].inner)
		links.append(xy(block,point))
		if wg.size()>1: links.append(wg[1].inner)
		rows.append({"id":key+"/court_%02d"%(i+1),"block_id":key,"archetype":role,
			"polygon":outline(block,cells[i]),"walk_point":xy(block,point),"gates":wg,
			"links":links,"walk_edges":walks,"grade":block.global_position.y+grade})
	block.add_to_group(&"ap4_city_block")
	block.set_meta(&"ap4_courts",rows)
	block.set_meta(&"ap4_inner_ranges",built.size())

static func _nearest(cells: Array[PackedVector2Array], p: Vector2) -> int:
	var best := INF
	var answer := 0
	for i in cells.size():
		var d := _distance(cells[i],p)
		if d<best:
			answer=i
			best=d
	return answer
