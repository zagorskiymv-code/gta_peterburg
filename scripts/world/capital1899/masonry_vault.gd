extends RefCounted

## Elliptical intrados shared by the rendered masonry and the physics shell.
## Local X spans the opening, Y starts at the paving, Z runs through the gate.
const STEPS := 24


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for p in [a,b,c,a,c,d]:
		st.add_vertex(p)


static func _strip(radius: float, spring: float, rise: float, depth: float,
		top: float, band := 0.) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var back := Vector3.FORWARD*depth
	var last := Vector3(-radius,spring,depth*.5)
	var outer := last+Vector3.LEFT*band if band>0 else Vector3(-radius,top,depth*.5)
	for i in range(1,STEPS+1):
		var angle := PI*i/STEPS
		var point := Vector3(-radius*cos(angle),spring+rise*sin(angle),depth*.5)
		var upper := Vector3(point.x,top,point.z)
		if band>0:
			upper = point+Vector3(-band*cos(angle),band*sin(angle),0)
		_quad(st,last,outer,upper,point)
		_quad(st,last+back,point+back,upper+back,outer+back)
		_quad(st,last,point,point+back,last+back)
		_quad(st,outer,outer+back,upper+back,upper)
		if i==1:
			_quad(st,last,last+back,outer+back,outer)
		if i==STEPS:
			_quad(st,point,upper,upper+back,point+back)
		last = point
		outer = upper
	st.generate_normals()
	return st.commit()


static func build(city, key: String, wall: String, z: float, width: float, depth: float,
		spring: float, rise: float, top: float) -> void:
	var rim := key+"_rim"
	if not city.shapes.has(key):
		var shell := _strip(width*.5,spring,rise,depth,top)
		var hit := shell.create_trimesh_shape()
		hit.backface_collision = true
		shell.set_meta(&"vault_shape",hit)
		city.shapes[key] = shell
		city.shapes[rim] = _strip(width*.5,spring,rise,.16,0,.24)
	var mesh: ArrayMesh = city.shapes[key]
	var collider := CollisionShape3D.new()
	collider.shape = mesh.get_meta(&"vault_shape")
	collider.transform = city.frame.translated_local(Vector3(0,0,z))
	city.solid.add_child(collider)
	city._piece(wall,Vector3(0,0,z),Vector3.ONE,false,Vector3.ZERO,key,310)
	for signum in [-1,1]:
		var face: float = z+signum*(depth*.5+.08)
		city._piece("trim",Vector3(0,0,face),Vector3.ONE,false,Vector3.ZERO,rim,160)
		for side in [-1,1]:
			city._piece("trim",Vector3(side*(width*.5+.12),spring-.09,face),Vector3(.38,.18,.24))


static func fanlight(city, pos: Vector3, radius: float, rise: float, reversed := false) -> void:
	if not city.shapes.has("fanlight"):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_normal(Vector3.FORWARD)
		for i in STEPS:
			st.add_vertex(Vector3.ZERO)
			for k in [i,i+1]:
				var angle: float = PI*k/STEPS
				st.add_vertex(Vector3(cos(angle),sin(angle),0))
		city.shapes.fanlight = st.commit()
		city.shapes.fanlight_rim = _strip(1,0,1,1,0,.20)
	city._piece("panes",pos,Vector3(radius,rise,1),false,Vector3.UP*(PI if reversed else 0.),"fanlight",155)
	city._piece("trim",pos,Vector3(radius,rise,.17),false,Vector3.ZERO,"fanlight_rim",125)
