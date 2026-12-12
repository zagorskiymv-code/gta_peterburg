@tool
extends RefCounted
## Parcel-local convex clipping; no RNG, cadastral grid or street rerouting.
## One party wall can cut a skewed surveyed perimeter into two real, open courts.
const HALF_DEPTH := 0.9
const ARCH_SPAN := 6.38

static func cut(poly: PackedVector2Array, n: Vector2, d: float, keep_low: bool) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		var da := a.dot(n)-d
		var db := b.dot(n)-d
		if (da <= 0.00001 if keep_low else da >= -0.00001):
			out.append(a)
		if da*db < -0.0000001:
			out.append(a.lerp(b, da/(da-db)))
	# A cut through an existing vertex may emit it twice: once as an
	# original point, once as a floating-point intersection. A well with
	# coincident consecutive corners is correctly rejected by ProtectedZones;
	# canonicalise the clipping result, never weaken the policy.
	var ring := PackedVector2Array()
	for vertex in out:
		if ring.is_empty() or vertex.distance_squared_to(ring[-1]) > 0.000001:
			ring.append(vertex)
	if ring.size()>1 and ring[0].distance_squared_to(ring[-1]) <= 0.000001:
		ring.resize(ring.size()-1)
	return ring

static func extent(poly: PackedVector2Array, n: Vector2) -> Vector2:
	var span := Vector2(INF,-INF)
	for p in poly:
		var s := p.dot(n)
		span.x = minf(span.x,s)
		span.y = maxf(span.y,s)
	return span

static func area(poly: PackedVector2Array) -> float:
	var a := 0.0
	for i in poly.size(): a += poly[i].cross(poly[(i+1)%poly.size()])
	return absf(a)*0.5

static func center(poly: PackedVector2Array) -> Vector2:
	# Positive barycentric weights keep this point inside every convex yard.
	var p := Vector2.ZERO
	for v in poly: p += v
	return p / poly.size()

static func _slice(poly: PackedVector2Array,n: Vector2,d: float,t: Vector2) -> Vector2:
	var span := Vector2(INF,-INF)
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i+1)%poly.size()]
		var da := a.dot(n)-d
		var db := b.dot(n)-d
		if da*db > 0.0: continue
		var at := a.lerp(b,da/(da-db)).dot(t) if absf(da-db)>0.00001 else a.dot(t)
		span.x = minf(span.x,at)
		span.y = maxf(span.y,at)
	return span

## The slice has two straight thresholds and a physical vaulted aperture between them.
## Both sides retain at least a walkable pocket; protected doors, paths and
## legacy open-sky probes cannot be buried by a proposal.
static func divide(poly: PackedVector2Array, n: Vector2, d: float, keep_open: PackedVector2Array) -> Dictionary:
	n = n.normalized()
	var t := Vector2(n.y,-n.x)
	var lo := d-HALF_DEPTH
	var hi := d+HALF_DEPTH
	var near_poly := cut(poly,n,lo,true)
	var far_poly := cut(poly,n,hi,false)
	if minf(area(near_poly),area(far_poly)) < 12.0: return {}
	for p in keep_open:
		if absf(p.dot(n)-d) < HALF_DEPTH+0.78: return {}
	var a := _slice(poly,n,lo,t)
	var b := _slice(poly,n,hi,t)
	var shared := Vector2(maxf(a.x,b.x),minf(a.y,b.y))
	var span := minf(ARCH_SPAN, shared.y-shared.x)
	if span < 4.55: return {}
	var at := (shared.x+shared.y)*0.5
	var mid := n*d+t*at
	var strip := cut(cut(poly,n,lo,false),n,hi,true)
	return {"a":near_poly,"b":far_poly,"near":mid-n*HALF_DEPTH,"far":mid+n*HALF_DEPTH,
		"mid":mid,"n":n,"span":span,"left":cut(strip,t,at-span*0.5,true),
		"right":cut(strip,t,at+span*0.5,false)}
