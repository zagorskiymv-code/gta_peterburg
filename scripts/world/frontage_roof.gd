@tool
extends RefCounted

## Every roof triangle is constructed inside the convex wing polygon. No AABB
## box or generic block spans a courtyard. Collision takes these same points.
static func build(surface: SurfaceTool, polygon: PackedVector2Array, h: float, rise: float,
		kind: String, hull: PackedVector3Array) -> void:
	var center := Vector2.ZERO
	for p in polygon: center += p
	center /= polygon.size()
	var top := Vector3(center.x,h+rise,center.y)
	if polygon.size() == 4 and kind in ["ridge","gable"]:
		var i := 0 if polygon[0].distance_squared_to(polygon[1]) >= polygon[1].distance_squared_to(polygon[2]) else 1
		var a := polygon[i]; var b := polygon[(i+1)%4]
		var c := polygon[(i+2)%4]; var d := polygon[(i+3)%4]
		var inset := 0.30 if kind == "ridge" else 0.02
		var r := _p(((a+d)*0.5).lerp(center,inset),h+rise)
		var s := _p(((b+c)*0.5).lerp(center,inset),h+rise)
		var aa := _p(a,h); var bb := _p(b,h); var cc := _p(c,h); var dd := _p(d,h)
		for p: Vector3 in [aa,bb,s,aa,s,r,bb,cc,s,cc,dd,r,cc,r,s,dd,aa,r]: surface.add_vertex(p)
		hull.append(r); hull.append(s)
		return
	for i in polygon.size():
		var a := polygon[i]; var b := polygon[(i+1)%polygon.size()]
		var aa := _p(a,h); var bb := _p(b,h)
		if kind == "attic":
			var c := _p(a.lerp(center,0.27),h+rise*0.86)
			var d := _p(b.lerp(center,0.27),h+rise*0.86)
			for p: Vector3 in [aa,bb,d,aa,d,c,c,d,top]: surface.add_vertex(p)
			hull.append(c)
		else:
			for p: Vector3 in [aa,bb,top]: surface.add_vertex(p)
	hull.append(top)


static func _p(p: Vector2, height: float) -> Vector3:
	return Vector3(p.x,height,p.y)
