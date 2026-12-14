extends RefCounted

const Vegetation = preload("res://scripts/world/district_vegetation.gd")
const LEAVES = preload("res://materials/district_foliage.gdshader")

var random := RandomNumberGenerator.new()


func populate(shapes: Dictionary, finishes: Dictionary) -> void:
	random.seed = 5729
	var leaves := ShaderMaterial.new()
	leaves.shader = LEAVES
	finishes["leaves"] = leaves
	finishes["distant"] = leaves
	var needles := ShaderMaterial.new()
	needles.shader = preload("res://materials/birmenburg_needles.gdshader")
	needles.set_shader_parameter("speckle",preload("res://resources/birmingham/soil.jpg"))
	finishes["needles"] = needles
	shapes["spruce"] = _crown(13, 10, 7)
	shapes["pine"] = _crown(7, 12, 8)
	shapes["silhouette"] = _crown(9, 7, 2)
	shapes["grass"] = _herbs(false)
	shapes["fern"] = _herbs(true)
	shapes["rye"] = _rye()
	Vegetation._create_materials()
	shapes["bush"] = Vegetation._make_shrub(2)
	var birch := SurfaceTool.new()
	birch.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 16:
		var angle := i*2.4
		var amount := i/16.0
		var radius := 1.65*(1.0-amount*.63)
		var center := Vector3(cos(angle)*radius,amount*5.2,sin(angle)*radius)
		Vegetation._leaf_cluster(birch,random,center,Vector3(1.16,1.52,1.16),95,.43,Color("26381e"),Color("899958"))
	birch.index()
	var crown := ArrayMesh.new()
	Vegetation._append_leaf_lods(crown,birch)
	shapes["birch"] = crown


func _triangle(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	var normal := (b-a).cross(c-a).normalized()
	if normal.y < 0:
		normal = -normal
	st.set_normal(normal)
	st.set_color(color.darkened(.24))
	st.set_uv(Vector2(0,-1))
	st.add_vertex(a)
	st.set_color(color)
	st.set_uv(Vector2(1,0))
	st.add_vertex(b)
	st.set_uv(Vector2(0,1))
	st.add_vertex(c)


# Overlapping whorls with drooping, individually forked boughs.
func _crown(tiers: int, branches: int, forks: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for level in tiers:
		var t := float(level)/tiers
		for i in branches:
			var theta := TAU*i/branches + level*2.4 + random.randf_range(-.13,.13)
			var radial := Vector3(cos(theta),0,sin(theta))
			var lateral := Vector3(-radial.z,0,radial.x)
			var radius := pow(1.0-t,.68)*random.randf_range(2.35,3.55)
			var root := Vector3.UP*(t*10+random.randf_range(-.2,.25))
			var tip := root + radial*radius - Vector3.UP*radius*random.randf_range(.24,.56)
			var color := Color("14251e").lerp(Color("526b39"),random.randf_range(.05,.62)+.25*t)
			for side: int in [-1,1]:
				var elbow := root.lerp(tip,.44) + lateral*radius*.16*side - Vector3.UP*.33
				_triangle(st,root,tip,elbow,color)
				for k in forks:
					var f := float(k)/forks
					var joint := root.lerp(tip,f)
					var spread := radius*(1.0-f)*side
					var twig := joint + radial*radius*.27 + lateral*spread*random.randf_range(.25,.55) - Vector3.UP*random.randf_range(.28,.85)
					var next := root.lerp(tip,minf(1,f+.23))
					_triangle(st,joint,twig,next,color.lightened(.016*k))
					if forks>2:
						_triangle(st,joint,twig+radial*.14,next-Vector3.UP*.26,color)
	st.index()
	if forks<=2:
		return st.commit()
	var arrays := st.commit_to_arrays()
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var medium := PackedInt32Array()
	var far := PackedInt32Array()
	for i in range(0,indices.size(),3*(1+forks*2)):
		far.append_array(indices.slice(i,i+3))
		medium.append_array(indices.slice(i,i+3))
		for j in range(0,forks,2):
			medium.append_array(indices.slice(i+3+j*6,i+6+j*6))
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays,[],{.12:medium,.48:far})
	return mesh


func _rye() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 41:
		var base := Vector3(random.randf_range(-.48,.48),0,random.randf_range(-.48,.48))
		var tip := base+Vector3(.12,random.randf_range(.59,.98),.04)
		var width := Vector3(cos(i),0,sin(i))*.033
		_triangle(st,base-width,tip,base+width,Color("968441"))
		_triangle(st,tip-width-Vector3.UP*.09,tip+Vector3.UP*.14,tip+width,Color("d4b568"))
	return st.commit()


func _herbs(fern: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in (12 if fern else 36):
		var direction := Vector3(cos(2.4*i),0,sin(2.4*i))
		var tangent := direction.cross(Vector3.UP)
		var tint := Color("35431d").lerp(Color("979548"),random.randf())
		if fern:
			var span := direction*random.randf_range(.46,.93)
			for j in 9:
				var t := j/9.0
				var joint := span*t + Vector3.UP*(1.6*t-1.1*t*t)
				for s in [-1,1]:
					_triangle(st,joint,joint+span*.22+tangent*(1-t)*s*.23,joint+span*.12,tint)
		else:
			var root := direction*random.randf_range(.04,.5)
			var tip := root + Vector3.UP*random.randf_range(.14,.46) + direction*.14
			_triangle(st,root,root+tangent*.046,tip,tint)
	return st.commit()
