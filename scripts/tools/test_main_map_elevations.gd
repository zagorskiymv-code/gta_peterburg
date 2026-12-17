extends SceneTree

## godot --headless --script res://scripts/tools/test_main_map_elevations.gd
## Inspect the real campaign builder before _flush(), including on Godot's
## headless dummy renderer where the uploaded batches cannot be read back.
const Capital := preload("res://scripts/world/capital1899/capital.gd")
const Places := preload("res://scripts/world/capital1899/central_places.gd")
var failures := 0
var checks := 0


func _expect(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL ",message)


func _parts(city, shape: String, mat := "") -> Array[Transform3D]:
	var parts: Array[Transform3D] = []
	for key in city.batches:
		if key[2] == shape and (mat.is_empty() or key[1] == mat):
			parts.append_array(city.batches[key])
	return parts


func _initialize() -> void:
	var city := Capital.new()
	city.island_landmarks = Capital.IslandLandmarks.new(city)
	city._prepare_palette()
	city._monuments()
	_check_surfaces(city)
	_check_rostra(city)
	_expect(_parts(city,"nevsky_arch","cream").size()==28,"Sukhonnaya Line in the actual map")
	_expect(_parts(city,"kazan_dome","slate").size()==1,"Entrance cap in the actual map")
	var places := Places.new(city)
	city.batches.clear()
	_check_gallery(city,places)
	city.batches.clear()
	_check_tower(city,places)
	city.batches.clear()
	_check_university(city)
	city.batches.clear()
	_check_portal(city)
	city.free()
	print("MAIN MAP ELEVATIONS: ",checks," checks, ",failures," failures")
	quit(int(failures>0))


func _check_surfaces(city) -> void:
	for key in ["nevsky_arch","baroque_attic","rostrum","river_figure"]:
		var mesh: Mesh = city.shapes[key]
		_expect(mesh.get_surface_count()==1,"Shared profile: "+key)
		var data := mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = data[Mesh.ARRAY_NORMAL]
		_expect(not vertices.is_empty() and vertices.size()==normals.size(),"Normals: "+key)
		for n in normals:
			if not n.is_finite() or n.length_squared()<.9:
				_expect(false,"Degenerate normal: "+key)
				break
		if key == "nevsky_arch":
			var daylight := 0
			for vertex in vertices:
				if absf(vertex.x)<.22:
					daylight += 1
					_expect(vertex.y>.76,"Arch keeps its central headroom")
			_expect(daylight>8,"Curved soffit")


func _check_rostra(city) -> void:
	var prows := _parts(city,"rostrum","copper")
	var figures := _parts(city,"river_figure","trim")
	_expect(prows.size()==16 and figures.size()==4,"Paired rostra and river sculptures")
	for z in [-610,-587]:
		var origin := Vector3(-273,0,z)
		var legs := 0
		for t in _parts(city,"tube","copper"):
			if absf(t.origin.y-14.91)<.001 and absf(t.origin.z-z)<1.:
				legs += 1
		_expect(legs==3,"Tripod below the brazier")
		var tiers := {}
		for t in prows:
			if absf(t.origin.z-z)>2.:
				continue
			var offset := t.origin-origin
			offset.y = 0
			_expect(t.basis.z.dot(offset)>0,"Bow points away from shaft")
			var pair: Array = tiers.get(t.origin.y,[])
			pair.append(t.basis.z)
			tiers[t.origin.y] = pair
		_expect(tiers.size()==4,"Four heights at "+str(z))
		var heights := tiers.keys()
		heights.sort()
		var previous := Vector3.BACK*100.
		for height in heights:
			var pair: Array = tiers[height]
			_expect(pair.size()==2 and pair[0].is_equal_approx(-pair[1]),"Opposed bows")
			_expect(is_zero_approx(previous.dot(pair[0])) and pair[0].length()<previous.length(),
					"Alternating axes and reducing projection")
			previous = pair[0]


func _check_gallery(city, places) -> void:
	city.frame = Transform3D.IDENTITY
	var start: int = city.solid.get_child_count()
	places.build_gostiny(2.4)
	var arches := _parts(city,"nevsky_arch","cream")
	_expect(city.solid.get_child_count()==start+15,"Only the existing gallery supports collide")
	_expect(arches.size()==28,"Two matching tiers, no arch over the street")
	for i in 14:
		var left: CollisionShape3D = city.solid.get_child(start+i)
		var right: CollisionShape3D = city.solid.get_child(start+i+1)
		var center := (left.position+right.position)*.5
		var tiers := {}
		for arch in arches:
			if absf(arch.origin.x-center.x)<.001 and absf(arch.origin.z-center.z)<.001:
				tiers[roundi(arch.origin.y)] = true
		_expect(tiers.size()==2 and tiers.has(2) and tiers.has(5),"Arcade alignment "+str(i))
		_expect(right.position.x-left.position.x-left.shape.size.x>1.7,"Unobstructed gallery")
	_expect(_parts(city,"kazan_dome","slate").size()==1,"Pre-war central cap")
	_expect(_parts(city,"statue","trim").size()==2,"Allegories at the entrance")


func _check_tower(city, places) -> void:
	var start: int = city.solid.get_child_count()
	places._duma()
	_expect(city.solid.get_child_count()==start,"Unchanged Duma collision")
	var on_nevsky := 0
	var on_dumskaya := 0
	for window in _parts(city,"box","panes"):
		if window.origin.y>10.:
			continue
		var normal := -window.basis.z.normalized()
		if normal.z<-.9 and window.origin.z<-424.1:
			on_nevsky += 1
		if normal.x>.9 and window.origin.x>2.7:
			on_dumskaya += 1
			_expect(absf(window.origin.z+420.75)>1.4,"Do not mask existing Duma windows")
	_expect(on_nevsky==3 and on_dumskaya==6,"Street elevations follow the fitted Duma corner")
	_expect(_parts(city,"tube","iron").size()==4,"Four dark clock faces")
	_expect(_parts(city,"nevsky_arch","rose").size()==4,"Open bell stage")
	var braces := 0
	for t in _parts(city,"box","iron"):
		if t.origin.y>20. and absf(t.basis.y.x)+absf(t.basis.y.z)>.1:
			braces += 1
	_expect(braces==8,"Two iron braces on each side of the fire watch")


func _check_university(city) -> void:
	var record: Dictionary = Capital.AddressBook.data.sites["3170387"]
	var center := Vector3(record.center[0],0,record.center[1])
	var basis := Basis(Vector3.UP,record.quay_yaw)
	var start: int = city.solid.get_child_count()
	city.island_landmarks.build(city,"3170387",record)
	_expect(city.solid.get_child_count()==start,"University remains a footprint wall, not a new block")
	var attics := _parts(city,"baroque_attic","trim")
	_expect(attics.size()==12,"Twelve attics aligned to the actual risalits")
	for t in attics:
		_expect((basis.inverse()*(t.origin-center)).x>1.9,"Eastern projection")
	var windows := 0
	for t in _parts(city,"box","panes"):
		if t.basis.z.normalized().dot(basis.x)<-.9:
			windows += 1
	var doors := 0
	for t in _parts(city,"box","quay_sash"):
		if t.basis.y.length()>2. and t.basis.z.normalized().dot(basis.x)<-.9:
			doors += 1
	_expect(doors==1,"Single public university portal in 1899")
	_expect(windows==74,"All 25 short edges carry openings across three levels: "+str(windows))


func _check_portal(city) -> void:
	# A brace rotated across, not along, its arc leaves gaps between
	# individual lengths of iron. Sample both real quarter-circle braces.
	city.frame = Transform3D.IDENTITY
	Capital.ChainBridge.new(city)._portal(0.)
	var ribs := _parts(city,"box","iron")
	for side in [-1,1]:
		var continuous := true
		for i in 57:
			var angle := i*PI/112
			var at := Vector3(side*(2.07+cos(angle)),4.45+sin(angle),0)
			var covered := false
			for rib in ribs:
				var p := (rib.affine_inverse()*at).abs()
				if p[p.max_axis_index()] <= .5001:
					covered = true
					break
			if not covered:
				continuous = false
				break
		_expect(continuous,"Unbroken Fontanka portal brace "+str(side))
