extends "res://scripts/world/landmark_sculpture.gd"

## Closed shared profiles for the compressed city, not the metric survey.
## +Z faces the street; make the front, back, reveal and top use the same
## sampled curve so there are no cracks above an arch or between its voussoirs.


func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for p in [a,b,c,a,c,d]:
		st.set_smooth_group(-1)
		st.set_uv(Vector2(p.x+p.z,p.y+p.z))
		st.add_vertex(p)


func _relief(profile: PackedVector2Array, opening: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var back := Vector3.FORWARD
	var bottom := Vector3.ZERO
	var top := Vector3.ZERO
	for i in profile.size():
		var p := profile[i]
		var lo := Vector3(p.x,p.y if opening else 0.,.5)
		var hi := Vector3(p.x,1. if opening else p.y,.5)
		if i == 0:
			_quad(st,lo,lo+back,hi+back,hi)
		else:
			_quad(st,bottom,top,hi,lo)
			_quad(st,lo+back,hi+back,top+back,bottom+back)
			_quad(st,bottom,lo,lo+back,bottom+back)
			_quad(st,top,top+back,hi+back,hi)
		bottom = lo
		top = hi
	_quad(st,bottom,top,top+back,bottom+back)
	st.generate_normals()
	st.index()
	return st.commit()


func arcade() -> ArrayMesh:
	var profile := PackedVector2Array()
	for i in 17:
		var a := PI*i/16.
		profile.append(Vector2(-.5*cos(a),.88*sin(a)))
	return _relief(profile,true)


func attic() -> ArrayMesh:
	# Two shoulders and a rounded crown, rather than a Greek triangular gable.
	return _relief(PackedVector2Array([
		Vector2(-.5,.18),Vector2(-.36,.25),Vector2(-.30,.42),
		Vector2(-.26,.66),Vector2(-.23,.66),Vector2(-.19,.86),
		Vector2(-.1,.96),Vector2(0,1),Vector2(.1,.96),Vector2(.19,.86),
		Vector2(.23,.66),Vector2(.26,.66),Vector2(.30,.42),
		Vector2(.36,.25),Vector2(.5,.18)]),false)


func prow() -> ArrayMesh:
	# A rising stem and narrowing keel. The inset end is embedded in the
	# column; the opposite end is the bow, not another ellipsoid.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var previous := PackedVector3Array()
	for section in [[0.,.5,-.4,.23],[.5,.39,-.37,.25],
			[.79,.27,-.23,.32],[.96,.14,.02,.46],[1.,.049,.32,.54]]:
		var z: float = section[0]
		var r: float = section[1]
		var y: float = section[2]
		var lip: float = section[3]
		var ring := PackedVector3Array([Vector3(-r*.36,y,z),Vector3(-r,lip,z),
				Vector3(r,lip,z),Vector3(r*.36,y,z)])
		if previous.is_empty():
			_quad(st,ring[3],ring[2],ring[1],ring[0])
		else:
			for k in 4:
				var next := (k+1)%4
				_quad(st,previous[k],previous[next],ring[next],ring[k])
		previous = ring
	_quad(st,previous[0],previous[1],previous[2],previous[3])
	st.generate_normals()
	st.index()
	return st.commit()


func river_figure() -> Mesh:
	# Low, seated stone allegory with a bent knee and a draped lap. Reuse
	# the district sculpture maker, not a live character or a second rig.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_oval(st,Vector3(-.2,.23,0),Vector3(.86,.43,.48),12)
	_oval(st,Vector3(-.42,.65,-.01),Vector3(.52,.84,.42),21)
	_oval(st,Vector3(-.49,1.02,.04),Vector3(.27,.34,.28),-7)
	_oval(st,Vector3(-.51,1.12,-.02),Vector3(.32,.23,.26),9)
	_link(st,Vector3(-.59,.78,0),Vector3(-.86,.46,.05),.19,.15)
	_link(st,Vector3(-.86,.46,.05),Vector3(-.86,.06,.11),.15,.09)
	_link(st,Vector3(-.23,.83,0),Vector3(-.07,.59,.13),.18,.15)
	_link(st,Vector3(-.07,.59,.13),Vector3(.26,.61,.09),.15,.11)
	for side in [-1,1]:
		var z: float = .12*side
		var knee := Vector3(.26+.06*side,.38+.093*side,z)
		_link(st,Vector3(-.15,.21,z),knee,.34,.24)
		_link(st,knee,Vector3(.68,.077,z),.25,.13)
		_oval(st,Vector3(.75,.067,z),Vector3(.29,.146,.14))
	return st.commit()
