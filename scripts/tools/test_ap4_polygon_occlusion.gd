extends SceneTree
const Chunks = preload("res://scripts/world/city_render_chunks.gd")
func _initialize() -> void:
	var polys := [
		PackedVector2Array([Vector2(0,0),Vector2(10,0),Vector2(2.2,2.1)]),
		PackedVector2Array([Vector2(1,2),Vector2(9,0),Vector2(7.5,4),Vector2(0,7)]),
		PackedVector2Array([Vector2(2,-3),Vector2(6,-2),Vector2(9,4),Vector2(7,8),Vector2(0,8),Vector2(-1,4)])]
	var failed := 0
	var tested := 0
	for poly: PackedVector2Array in polys:
		for opposite in 2:
			if opposite: poly.reverse()
			var fit := Chunks._inscribed_convex_box(poly,12.7)
			if absf(fit.basis.determinant())<0.01: failed+=1
			for i in 8:
				var p := fit*Vector3(0.5 if i&1 else -0.5,0.5 if i&2 else -0.5,0.5 if i&4 else -0.5)
				tested+=1
				if not Geometry2D.is_point_in_polygon(Vector2(p.x,p.z),poly) or p.y<=0 or p.y>=12.7: failed+=1
	var notch := PackedVector2Array([Vector2.ZERO,Vector2(8,0),Vector2(2,2),Vector2(8,8),Vector2(0,8)])
	if Chunks._inscribed_convex_box(notch,9).basis.determinant()!=0: failed+=1
	print("AP4 POLYGON OCCLUSION: %d corners in 6 oriented convex footprints; concave rejected; %d failures" % [tested,failed])
	quit(int(failed>0))

