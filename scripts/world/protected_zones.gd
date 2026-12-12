@tool
extends RefCounted
## AP4 opt-in edits must test their complete world XZ outline (with all projecting
## balconies, cornices and roof overhangs), not just an origin. Vertical exclusion:
## neither a new roof/occluder nor an underground obstacle may cross an ensemble.
const DATA := preload("res://resources/architecture/protected_zone_surveys.gd")
const EPS := 0.001 # survey is quantised to a millimetre
static var _zones: Array[Dictionary] = []

static func _load_zones() -> void:
	if not _zones.is_empty(): return
	for record: Dictionary in DATA.SURVEY:
		var p := PackedVector2Array()
		for xy: Array in record.polygon: p.append(Vector2(xy[0],xy[1]))
		_zones.append({"id":record.id, "kind":record.kind, "source":record.source,
			"polygon":p, "bounds":_bounds(p)})

static func zones() -> Array[Dictionary]:
	_load_zones()
	return _zones.duplicate(true)

static func _bounds(poly: PackedVector2Array) -> Rect2:
	var r := Rect2(poly[0],Vector2.ZERO)
	for v in poly: r = r.expand(v)
	return r

static func _touches(a: PackedVector2Array,b: PackedVector2Array) -> bool:
	if Geometry2D.is_point_in_polygon(a[0], b) or Geometry2D.is_point_in_polygon(b[0], a):
		return true
	for i in a.size():
		var a0 := a[i]
		var a1 := a[(i+1)%a.size()]
		for j in b.size():
			var b0 := b[j]
			var b1 := b[(j+1)%b.size()]
			if Geometry2D.segment_intersects_segment(a0,a1,b0,b1) != null: return true
			# Includes the collinear/tangential case, which clipping omits.
			if a0.distance_squared_to(Geometry2D.get_closest_point_to_segment(a0,b0,b1)) <= EPS*EPS: return true
			if b0.distance_squared_to(Geometry2D.get_closest_point_to_segment(b0,a0,a1)) <= EPS*EPS: return true
	return false

static func allows_polygon(footprint: PackedVector2Array) -> bool:
	return rejection_reason(footprint) == ""

static func rejection_reason(footprint: PackedVector2Array) -> String:
	# Godot's convex_hull returns a closed ring, while Rect2 callers give
	# an open one. Both describe the same polygon. Crossed/degenerate rings
	# must fail closed even when a triangulator emits incidental triangles.
	if footprint.size()>=2 and footprint[0].is_equal_approx(footprint[-1]):
		footprint=footprint.slice(0,footprint.size()-1)
	if footprint.size() < 3: return "invalid footprint"
	for i in footprint.size():
		if footprint[i].distance_squared_to(footprint[(i+1)%footprint.size()]) <= EPS*EPS: return "invalid footprint"
		for j in range(i+2,footprint.size()):
			if i==0 and j==footprint.size()-1: continue
			if Geometry2D.segment_intersects_segment(footprint[i],footprint[(i+1)%footprint.size()],
					footprint[j],footprint[(j+1)%footprint.size()])!=null: return "invalid footprint"
	for p in footprint:
		if not p.is_finite(): return "invalid footprint"
	if Geometry2D.triangulate_polygon(footprint).is_empty(): return "invalid footprint"
	_load_zones()
	if _zones.is_empty(): return "missing survey"
	var r := _bounds(footprint).grow(EPS)
	for z in _zones:
		if r.intersects(z.bounds,true) and _touches(footprint,z.polygon): return z.id
	return ""
