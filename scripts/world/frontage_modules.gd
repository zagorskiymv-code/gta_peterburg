@tool
extends RefCounted

const Geometry := preload("res://scripts/world/district_geometry.gd")
const Surfaces := preload("res://scripts/world/district_surfaces.gd")
const Design := preload("res://scripts/world/facade_composition.gd")
const Protected := preload("res://scripts/world/protected_zones.gd")
const Returns := preload("res://scripts/world/frontage_returns.gd")
const PLINTH_OUTSET := 0.065
const FANLIGHT_RADIUS := 0.43
const ROOFS := ["#505954","#475554","#67564d","#5a605b"]
static var _finishes := {}
static var _fanlight: ArrayMesh


static func material(kind: String, seed_value: int) -> Material:
	var hues: Array
	match kind:
		"street": hues = Design.PALETTES
		"street_brick": hues = ["#996e58","#997462","#8f6755"]
		"court": hues = ["#918d7e","#9f967f","#9b998a","#aea18b"]
		"brick": hues = ["#865e50","#705851","#856654"]
		"roof": hues = ROOFS
		_: hues = ["#878377"]
	var idx := posmod(seed_value, hues.size())
	var key := "%s/%d" % [kind,idx]
	if not _finishes.has(key):
		var tint := Color(hues[idx])
		var res: ShaderMaterial
		if kind in ["brick","street_brick"]:
			res = Surfaces.brick(tint)
		else:
			var finish := Surfaces.Finish.SHEET_METAL if kind == "roof" else Surfaces.Finish.PLASTER
			res = Surfaces.make(tint, finish)
			res.set_shader_parameter(&"plaster_weathering",0.9 if kind == "court" else 0.46)
		_finishes[key] = res
	return _finishes[key]


static func context(parent: Node3D, explicit: Dictionary) -> Dictionary:
	if explicit.is_empty() and not parent.get_meta(&"ap4_frontages",false):
		return {}
	var out := {"character":parent.get_meta(&"ap4_character",&"residential"),
			"experiment_1899":parent.get_meta(&"ap4_experiment_1899",false)}
	out.merge(explicit,true)
	return out


static func mark(building: Node3D, cfg: Dictionary, street: Array, court: Array) -> void:
	building.set_meta(&"ap4_configuration",cfg.id)
	building.set_meta(&"ap4_street_edges",PackedInt32Array(street))
	building.set_meta(&"ap4_court_edges",PackedInt32Array(court))


static func bay_count(span: float, spacing: float, door: bool) -> int:
	var bays := maxi(1, floori(span / spacing))
	# Front doors occupy the centre of an odd number of bays.
	return bays - 1 if door and bays % 2 == 0 else bays


## All dimensions live in one upright wall frame: positive local Z points into
## the street/court, X runs horizontally. Surveyed returns share bay axes
## with the solid doors and their logical entrance markers.
static func face(frame: Transform3D, span: float, height: float, floors: int,
		cfg: Dictionary, formal: bool, door: bool, shop: bool, windows: Array[Transform3D],
		courses: Array[Transform3D], metal: Array[Transform3D], glass: Array[Transform3D], fans: Array[Transform3D] = [],
		arched_bays: Dictionary = {}, box_depth := 0.0, address: StringName = &"", side := 0) -> void:
	if span < 1.15:
		return
	var bays := bay_count(span, float(cfg.module) if formal else 2.85, door)
	var axes := Returns.axes(address, side, span, bays) if not address.is_empty() else {}
	var cell := span / bays
	var floor_h := height / floors
	var w := minf(1.0,cell*0.52)
	var tiers := int(cfg.cornice) if formal else 1
	# On a two-storey house the piano nobile is also the attic storey.
	# Keep a common spring line across all bays, including alternating hoods.
	var cornice_bottom := height - 0.14 * tiers
	var crown := _hood_rise(cfg.hood)
	for k in tiers:
		_box(courses,frame,Vector3(0,height-0.09-k*0.14,0.07),Vector3(span,0.10,0.17+(tiers-k)*0.065))
	if formal:
		_box(courses,frame,Vector3(0,floor_h+0.03,0.04),Vector3(span,0.16,0.19))
	for k in [0,1] if span > 9.0 else [0]:
		var place := (1.0 if k == 1 else -1.0) * (span*0.5-0.19)
		_box(metal,frame,Vector3(place,height*0.49,0.09),Vector3(0.083,height*0.96,0.087))
	for bay in bays:
		var x: float = axes.get(bay,(bay+0.5)*cell-span*0.5)
		var central := absi(bay*2-bays+1) <= 1
		var is_balcony: bool = formal and floors >= 3 and span >= 7.6 and (
				(cfg.balcony == "axis" and central) or
				(cfg.balcony == "paired" and bays >= 3 and (bay == 0 or bay == bays-1)))
		for level in floors:
			if level == 0 and door and central:
				# A narrow return cannot fit windows beside the entrance. Glaze
				# the real timber portal above its door leaves (not behind them).
				if bays == 1:
					windows.append(frame * Transform3D(Basis.from_scale(Vector3(minf(0.82,w),0.17,0.65)),
							Vector3(x,minf(floor_h-0.09,2.77),0.32)))
				continue
			var y := (level+0.56)*floor_h
			var width := w*(1.17 if level == 0 and shop else (1.0 if formal else 0.83))
			var tall := 1.08 if level == 1 and formal else (0.90 if not formal else 1.0)
			# Keep the attics lighter. Formal windows are composed around the
			# principal storey; small back windows follow the same vertical axes.
			if level == floors-1 and level > 1: tall *= 0.87
			if formal and floors == 2 and level == 1:
				y = minf(y, cornice_bottom - (tall * 0.78 + crown + 0.07))
			var oriel: bool = formal and level > 0 and floors >= 3 and cell >= 2.45 and (
					(central and cfg.id in [&"bow_front",&"artisan_bow",&"shallow_resalit"])
					or (cfg.id == &"twin_bows" and bays >= 3 and (bay == 0 or bay == bays-1)))
			if oriel:
				# A real three-sided canted bay, projecting exclusively inside the
				# tested setback; corner casements follow each canted side.
				_bow(frame,x,y,floor_h,height,width,tall,windows,courses)
			else:
				windows.append(frame * Transform3D(Basis.from_scale(Vector3(width,tall,1)),Vector3(x,y,0.012)))
			if formal and level == 1:
				var form: String = cfg.hood
				if form == "alternate": form = "triangle" if bay % 2 == 0 else "segment"
				_hood(courses,frame,Vector3(x,y+tall*0.78,0.125),width*1.14,form)
				if form in ["round","segment"] and not oriel:
					# The curved hood replaces the normal continuous lintel.
					# Retain its two imposts alongside the glass at batching time.
					arched_bays[windows.size()-1] = true
					var arch_rise := 0.53 if form == "round" else 0.35
					fans.append(frame * Transform3D(Basis.from_scale(Vector3(width*FANLIGHT_RADIUS,arch_rise,1)),
							Vector3(x,y+tall*0.57,0.147)))
					for f in [-1,1]:
						var q := Vector3(f*width*0.28,arch_rise*0.72,0)
						var spoke := Basis(Vector3.BACK,atan2(q.y,q.x)).scaled_local(Vector3(q.length(),0.022,0.025))
						metal.append(frame * Transform3D(spoke,Vector3(x,y+tall*0.57,0.166)+q*0.5))
				for s in [-1,1]:
					_box(courses,frame,Vector3(x+s*width*0.48,y,0.098),Vector3(0.093,tall*1.4,0.21))
				if is_balcony and not oriel: _balcony(courses,metal,frame,x,y-0.82, minf(cell-0.19,1.66))
		if span > 3.8 and bay < bays-1:
			var pier := x+cell*0.5
			var width := minf(0.64,cell*0.28)
			if axes.has(bay) or axes.has(bay+1):
				var next: float = axes.get(bay+1,(bay+1.5)*cell-span*0.5)
				pier = (x+next)*0.5
				width = minf(width,next-x-1.76)
			if formal:
				for course in 4:
					_box(courses,frame,Vector3(pier,0.63+course*0.44,0.045),Vector3(width,0.29,0.14))
				if int(cfg.order)>0 and (bay+1)%int(cfg.order)==0:
					_box(courses,frame,Vector3(pier,(height+floor_h)*0.5,0.07),Vector3(0.26,height-floor_h-0.28,0.20))
					_box(courses,frame,Vector3(pier,height-0.32,0.10),Vector3(0.42,0.17,0.27))
		if formal and cfg.roof in ["gable","attic"] and span > 8.0 and bay%3 == 1:
			# Rectangular mansards already have a row of three street dormers.
			# Put the complementary row on the opposite roof slope instead of
			# running two competing grids through the same window casings.
			var slope := frame
			if box_depth > 0.0 and cfg.roof == "attic":
				slope *= Transform3D(Basis(Vector3.UP,PI),Vector3(0,0,-box_depth))
			var at := Vector3(x,height+0.27,-0.18)
			_box(courses,slope,at,Vector3(0.66,0.58,0.46))
			_box(glass,slope,at+Vector3(0,0.02,0.24),Vector3(0.37,0.32,0.03))
			_hood(courses,slope,at+Vector3(0,0.3,0.24),0.74,"triangle")
		# Basement vents never occupy the real service entrance.
		if not door or not central:
			# The stone plinth of a box shell stands 65 mm proud of its wall.
			# A polygon wing keeps its original recessed lights.
			var thickness := 0.028 if box_depth > 0.0 else 0.07
			var seat := PLINTH_OUTSET + thickness * 0.5 if box_depth > 0.0 else 0.016
			_box(glass,frame,Vector3(x,0.34,seat),Vector3(w*0.62,0.24,thickness))


## One mesh for all lunettes regardless of span, period or building. Materials
## and tile-level batching are exactly the same systems used for ordinary glass.
static func fanlight_mesh() -> ArrayMesh:
	if _fanlight: return _fanlight
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 12:
		var a := PI*i/12.0; var b := PI*(i+1)/12.0
		for p: Vector2 in [Vector2.ZERO,Vector2(cos(b),sin(b)),Vector2(cos(a),sin(a))]:
			st.set_normal(Vector3.BACK); st.set_uv(Vector2(p.x*0.5+0.5,p.y)); st.add_vertex(Vector3(p.x,p.y,0))
	_fanlight = st.commit()
	return _fanlight


static func _bow(frame: Transform3D,x: float,y: float,stage: float,height: float,w: float,tall: float,
		windows: Array[Transform3D],stone: Array[Transform3D]) -> void:
	var local := [Vector2(-0.88,0.01),Vector2(-0.48,0.42),Vector2(0.48,0.42),Vector2(0.88,0.01)]
	for i in 3:
		var a: Vector2 = local[i]*w
		var b: Vector2 = local[i+1]*w
		var dir := b-a
		var wall := frame * Transform3D(Basis(Vector3.UP,-atan2(dir.y,dir.x)),
				Vector3(x+(a.x+b.x)*0.5,y,(a.y+b.y)*0.5))
		# The window centre is 56% up a storey. Trim the topmost backing
		# to the eave; a full centred storey protruded into the attic pane.
		var excess := maxf(0.0,y + stage*0.5 - height)
		_box(stone,wall,Vector3(0,-excess*0.5,-0.05),Vector3(dir.length()+0.035,stage-excess,0.10))
		windows.append(wall * Transform3D(Basis.from_scale(Vector3(dir.length()*0.79,tall,1)),Vector3(0,0,0.014)))
		_box(stone,wall,Vector3(0,-stage*0.49,0.015),Vector3(dir.length()+0.05,0.13,0.15))


static func _balcony(trim: Array[Transform3D], metal: Array[Transform3D], frame: Transform3D,
		x: float, y: float, width: float) -> void:
	_box(trim,frame,Vector3(x,y,0.31),Vector3(width,0.12,0.62))
	_box(metal,frame,Vector3(x,y+0.74,0.58),Vector3(width,0.055,0.047))
	for s in [-1,1]:
		_box(metal,frame,Vector3(x+s*(width-0.04)*0.5,y+0.74,0.31),Vector3(0.045,0.05,0.59))
	for i in 6:
		_box(metal,frame,Vector3(x+width*(i*0.19-0.475),y+0.38,0.58),Vector3(0.033,0.69,0.033))


static func _hood_rise(form: String) -> float:
	match form:
		"triangle", "alternate": return 0.23
		"segment": return 0.17
		"round": return 0.36
	return 0.0


static func _hood(out: Array[Transform3D], frame: Transform3D, at: Vector3, width: float, form: String) -> void:
	var peak := _hood_rise(form)
	var segments := 1 if form == "flat" else (2 if form == "triangle" else 6)
	var prev := at - Vector3.RIGHT*width*0.5
	for i in range(1,segments+1):
		var x := float(i)*2.0/segments-1.0
		var rise := 0.0
		match form:
			"triangle": rise = (1.0-absf(x))*peak
			"segment": rise = (1.0-x*x)*peak
			"round": rise = sqrt(maxf(0.0,1.0-x*x))*peak
		var p := at+Vector3(x*width*0.5,rise,0)
		var chord := p-prev
		out.append(frame * Transform3D(Basis(Vector3.BACK,atan2(chord.y,chord.x)).scaled_local(
				Vector3(chord.length()+0.018,0.093,0.24)),(p+prev)*0.5))
		prev = p


static func _box(out: Array[Transform3D], frame: Transform3D, p: Vector3, size: Vector3) -> void:
	out.append(frame * Geometry.box_transform(p,size))

## Guard even when a caller opts in. Check at least the largest balcony,
## parapet and rain pipe clearance in world coordinates, not only the plot centre.
static func allowed(node: Node3D, polygon: PackedVector2Array) -> bool:
	var points := PackedVector2Array()
	for p in polygon:
		var w := node.to_global(Vector3(p.x,0,p.y))
		points.append(Vector2(w.x,w.z))
	var envelopes := Geometry2D.offset_polygon(points,1.10,Geometry2D.JOIN_MITER)
	return envelopes.size()==1 and Protected.allows_polygon(envelopes[0])


static func rectangle(size: Vector2) -> PackedVector2Array:
	var h := size*0.5
	return PackedVector2Array([Vector2(-h.x,-h.y),Vector2(h.x,-h.y),Vector2(h.x,h.y),Vector2(-h.x,h.y)])


## Reuse the exact shared BoxMesh vertices (normals/winding) for a two-material
## near shell. Never modify a shared mesh or material in place.
static func two_sided_box(source: BoxMesh, street: Material, rear: Material) -> ArrayMesh:
	var a := source.surface_get_arrays(0)
	var pts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var sides := [SurfaceTool.new(),SurfaceTool.new()]
	for part: SurfaceTool in sides: part.begin(Mesh.PRIMITIVE_TRIANGLES)
	for idx in indices:
		var side := sides[int(norms[idx].z < -0.5)] as SurfaceTool
		side.set_normal(norms[idx])
		side.add_vertex(pts[idx])
	sides[0].set_material(street)
	sides[1].set_material(rear)
	var mesh: ArrayMesh = sides[0].commit()
	sides[1].commit(mesh)
	return mesh
