extends RefCounted

## Each pair of corresponding eaves describes one wing. Keep roof, walls,
## entrance and atlas projection on the same fitted polygon.
const Vault = preload("res://scripts/world/capital1899/masonry_vault.gd")
const Map = preload("res://scripts/ui/district_map_plan.gd")
const G = preload("res://scripts/world/district_geometry.gd")
const GAP := 3.2
var city


func _init(host) -> void:
	city = host


func build(spec: Array) -> void:
	var lot: Array = city.survey.fort_houses[spec[0]]
	var levels := int(lot[5])
	var outside := _ring(spec[3])
	var inside := _ring(spec[4])
	var gate := int(spec[5])
	var height := 4.3 if levels==1 else 6.35
	var color := "boat_gray" if inside.is_empty() else "rose"
	# Consume the original monument palette draw. Its rectangular map
	# stamp would fill the courtyard, so project the new roof instead.
	city._register_lot(lot[0],lot[1],lot[2],lot[3],lot[4],false)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var peak := Vector3(lot[0],height+1.86,lot[1])
	for i in outside.size():
		var j := (i+1)%outside.size()
		var a := outside[i]
		var b := outside[j]
		var tangent := a.direction_to(b)
		var normal := Vector3.UP.cross(tangent)
		var mid := (a+b)*.5
		var eave := Vector3.UP*height
		if inside.is_empty():
			_wall(a,b,height,levels,color,true)
			_slope(st,a+eave,b+eave,peak)
			continue
		var c := inside[i]
		var d := inside[j]
		var ridge_a := (a+c)*.5+eave+Vector3.UP*1.43
		var ridge_b := (b+d)*.5+eave+Vector3.UP*1.43
		_slope(st,a+eave,b+eave,ridge_b)
		_slope(st,a+eave,ridge_b,ridge_a)
		_slope(st,d+eave,c+eave,ridge_a)
		_slope(st,d+eave,ridge_a,ridge_b)
		if i!=gate:
			_wall(a,b,height,levels,color)
			_wall(d,c,height,levels,color)
			if levels==2 and i==1:
				city.frame = _pose(mid,normal)
				city._piece("trim",Vector3(0,height,.1),Vector3(5.1,1.22,.47),false,Vector3.ZERO,"gable")
			continue
		var depth := (mid-c).dot(normal)
		var half := tangent*GAP*.5
		var inner := mid-normal*depth
		_wall(a,mid-half,height,levels,color)
		_wall(mid+half,b,height,levels,color)
		_wall(d,inner+half,height,levels,color)
		_wall(inner-half,c,height,levels,color)
		city.frame = _pose(mid,normal)
		for side in [-1,1]:
			city._piece(color,Vector3(side*(GAP*.5+.09),height*.5,-depth*.5),
					Vector3(.18,height,depth),true)
		Vault.build(city,"fort_range_"+str(spec[0]),color,-depth*.5,GAP,depth,2.13,1.18,height)
		if levels==2:
			_window(0,4.75,1.18,1.72)
		city.court_floors.append(city.frame.translated_local(Vector3(0,0,-depth*.5)).scaled_local(Vector3(GAP,1,depth)))
	st.generate_normals()
	var roof := G.mesh_part(city,"FortRoof"+str(int(spec[1])),Vector3.ZERO,st.commit(),city.finishes.slate)
	roof.set_meta(&"map_ink",Map.Ink.BUILDING)
	if inside.is_empty():
		city.frame = Transform3D(Basis(Vector3.UP,lot[4]),peak)
		city._piece("stone",Vector3.UP*.15,Vector3(.92,.33,.92))
		city._piece("terracotta",Vector3.UP*.32,Vector3.ONE*.83,false,Vector3.ZERO,"statue")
	city.frame = Transform3D.IDENTITY


func _ring(points: Array) -> PackedVector3Array:
	var ring := PackedVector3Array()
	for p in points:
		ring.append(Vector3(p[0],0,p[1]))
	return ring


func _slope(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	for p in [a,b,c]:
		st.set_uv(Vector2(p.x,p.z))
		st.add_vertex(p)


func _pose(at: Vector3, normal: Vector3) -> Transform3D:
	return Transform3D(Basis.looking_at(-normal),at)


func _wall(a: Vector3,b: Vector3,h: float,levels: int,color: String,boat := false) -> void:
	var w := a.distance_to(b)
	city.frame = _pose((a+b)*.5,Vector3.UP.cross(a.direction_to(b)))
	city._piece(color,Vector3(0,h*.5,-.105),Vector3(w+.065,h,.23),true)
	city._piece("stone",Vector3(0,.27,.005),Vector3(w+.12,.54,.16))
	city._piece("trim",Vector3(0,h-.14,.035),Vector3(w+.21,.28,.31))
	if levels==2:
		city._piece("trim",Vector3(0,3.04,.04),Vector3(w+.13,.19,.25))
	if w<1.6:
		return
	var count := maxi(1,roundi(w/2.34))
	var width := minf(1.05,w/count*.52)
	if boat and w>3 and city.frame.basis.z.z>.8:
		city._piece("boards",Vector3(0,1.46,.06),Vector3(1.76,2.92,.17))
		city.front_doors.append(city.frame)
		return
	for i in count:
		var x := w*((i+.5)/count-.5)
		if levels==2:
			_window(x,1.75,width,1.26)
			_window(x,4.75,width,1.72)
		else:
			_window(x,2.03,width,1.84)
			Vault.fanlight(city,Vector3(x,2.95,.121),width*.5,.37,true)
		if i>0 and levels==1:
			city._piece("trim",Vector3(x-w/count*.5,h*.5,.05),Vector3(.22,h-.18,.16))


func _window(x: float,y: float,w: float,h: float) -> void:
	city._piece("trim",Vector3(x,y,.04),Vector3(w+.19,h+.16,.12))
	city._piece("panes",Vector3(x,y,.117),Vector3(w,h,.055))
	city._piece("boards",Vector3(x,y,.155),Vector3(.05,h,.04))
	city._piece("boards",Vector3(x,y+h*.17,.155),Vector3(w,.05,.04))
	city._piece("trim",Vector3(x,y-h*.5-.06,.124),Vector3(w+.26,.12,.25))
