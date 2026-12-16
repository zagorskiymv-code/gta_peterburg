extends SceneTree

## godot --headless --path . --script res://scripts/tools/test_island_residential.gd
const Residential := preload("res://scripts/world/capital1899/island_residential.gd")
const CapitalSurvey := preload("res://scripts/world/capital1899/plan.json")

var failures := 0
var checked := 0


class FacadeProbe:
	var frame := Transform3D.IDENTITY
	var shapes := {}
	var front_doors: Array[Transform3D] = []
	var mouldings: Array[Array] = []
	var openings: Array[Array] = []

	func _sign(_text: String,_position: Vector3,_width: float) -> void:
		pass

	func _piece(mat: String,p: Vector3,size: Vector3,_solid: bool,rot: Vector3,
			shape: String = "box",_reach: int = 0) -> void:
		if shape == Residential.ROOF:
			return
		var side := frame.basis.z
		if shape in [Residential.SURROUND,Residential.FLAT_SURROUND,Residential.LINTEL]:
			var mesh: ArrayMesh = shapes[shape]
			var arrays := mesh.surface_get_arrays(0)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			var count := vertices.size() if indices.is_empty() else indices.size()
			for i in range(0,count,3):
				var v := vertices[i if indices.is_empty() else indices[i]]*size+p
				var bounds := Rect2(Vector2(v.x,v.y),Vector2.ZERO)
				for k in [1,2]:
					v = vertices[i+k if indices.is_empty() else indices[i+k]]*size+p
					bounds = bounds.expand(Vector2(v.x,v.y))
				mouldings.append([side,bounds])
			return
		if mat == "panes" or (mat == "boards" and is_equal_approx(size.y,Residential.DOOR_HEIGHT)):
			openings.append([side, Rect2(Vector2(p.x-size.x*.5,p.y-size.y*.5),Vector2(size.x,size.y))])
		elif mat not in ["boards","iron","slate"]:
			var v := Vector2(size.x,size.y)*.5
			var x := Vector2(absf(cos(rot.z)),absf(sin(rot.z)))
			var y := Vector2(x.y,x.x)
			var extent := Vector2(v.dot(x),v.dot(y))
			mouldings.append([side, Rect2(Vector2(p.x,p.y)-extent,extent*2.)])


func _expect(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL ",label)


func _initialize() -> void:
	var regions: Array = CapitalSurvey.data.get("estate_shores",[])
	var renderer := Residential.new(regions)
	_expect(regions.size()==2,"Two distinct surveyed residential districts")
	_expect(renderer.district(Vector2(-404,-580))=="vasily","Vasilyevsky frontage")
	_expect(renderer.district(Vector2(-218,-808))=="petersburg","Petersburg Side frontage")
	_expect(renderer.district(Vector2(-125,-584)).is_empty(),"Mainland unchanged")
	_expect(renderer.district(Vector2(-140,-716)).is_empty(),"Fortress not a residential district")
	_expect(renderer.district(Vector2(-346,-705)).is_empty(),"Industrial island not a residential district")
	for floors in range(1,6):
		for extent: Vector2 in [Vector2(5.18,4.1),Vector2(6.446,7.8),Vector2(24,16),Vector2(38,4.1)]:
			for sample in [["vasily","ochre",true,false],["petersburg","brick",true,false],
					["petersburg","cream",true,true],["vasily","burnt",false,true]]:
				var probe := FacadeProbe.new()
				renderer.build(probe,[-404.25,-580,extent.x,extent.y,0,floors],sample[0],
						sample[1],sample[2],sample[3],"")
				var street := probe.front_doors[0].origin
				var bays := maxi(2,roundi(extent.x/2.85))
				var old_x := (int(bays/2.0)+.5)*extent.x/bays-extent.x*.5
				_expect(is_equal_approx(street.x,old_x) and is_equal_approx(street.z,extent.y*.5),
						"Door pose is unchanged")
				for opening in probe.openings:
					var window: Rect2 = opening[1].grow(-.009)
					checked += 1
					for detail in probe.mouldings:
						var moulding: Rect2 = detail[1]
						if opening[0]==detail[0] and window.intersects(moulding):
							_expect(false,"Decoration obstructs opening: %s %s" % [opening, detail])
							break
				var mesh: ArrayMesh = probe.shapes[Residential.ROOF]
				var arrays := mesh.surface_get_arrays(0)
				var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
				_expect(normals.size()==18 and Array(normals).all(func(n: Vector3) -> bool: return n.y>.19),
						"Four closed hip slopes with upward-facing normals")
	print("RESIDENTIAL: ",checked," surveyed profile apertures checked; ",failures," failures")
	quit(int(failures>0))
