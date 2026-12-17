extends RefCounted

## Shalamov's fire station (1884), following plate 28–30 of Zodchiy, 1885:
## a two-storey T-plan, three arched carriage gates to each side of the
## entrance and lookout, and a separate one-storey stable behind it.
const Finish := preload("res://scripts/world/district_surfaces.gd")
const StaticDepth := preload("res://scripts/world/static_depth_mesh.gd")
const Profiles := preload("res://scripts/world/capital1899/historic_architecture.gd")
const MainBrick := "vasily_fire_brick"
const DarkBrick := "vasily_fire_cornice"
const GateWood := "vasily_fire_gate"
const DoorLeaf := "vasily_gate_outline"
const Octagon := "vasily_watch_drums"
const Canopy := "vasily_watch_roof"
const Height := 7.31


static func build(city, buildings: Array) -> void:
	city.finishes[MainBrick] = Finish.brick(Color("984e37"))
	city.finishes[DarkBrick] = Finish.brick(Color("763c2e"))
	city.finishes[GateWood] = Finish.make(Color("49383a"),Finish.Finish.WOOD)
	var oct := CylinderMesh.new()
	oct.radial_segments = 8
	oct.rings = 0
	oct.height = 1.0
	oct.top_radius = .5
	oct.bottom_radius = .5
	city.shapes[Octagon] = oct
	city.shapes[DoorLeaf] = StaticDepth.architectural_part(_leaf_mesh())
	city.shapes[Canopy] = StaticDepth.architectural_part(Profiles.new(city)._turned(
			[[1.96,0],[1.96,.14],[1.81,.32],[1.48,.57],[1.1,.94],[.78,1.39],[.45,1.71],[.14,1.92]],24))
	for i in buildings.size():
		var part: Array = buildings[i]
		var w: float = part[2]
		var d: float = part[3]
		var h := 4.12 if i==2 else Height
		city._register_lot(part[0],part[1],w,d,part[4])
		var pose: Transform3D = city.frame
		_piece(city,MainBrick,Vector3.UP*(h*.5-.092),Vector3(w,h+.27,d),true,0,320)
		city._piece("slate",Vector3.UP*(h-.012),Vector3(w+.24,1.24 if i==2 else 1.45,d+.24),
				false,Vector3.ZERO,"island_hip",348)
		for edge in 4:
			city.frame = pose.rotated_local(Vector3.UP,edge*PI*.5)
			var span := w if edge%2==0 else d
			var face := (d if edge%2==0 else w)*.5
			if i==0 and edge==0:
				_main_front(city,span,face)
			elif i==0 and edge==2:
				# The rear body joins the middle; leave the two wings visible.
				for side in [-1,1]:
					city.frame = pose.rotated_local(Vector3.UP,PI).translated_local(Vector3(side*10.04,0,0))
					_regular_wall(city,7.67,face,h,false)
			elif not (i==1 and edge==2):
				_regular_wall(city,span,face,h,i==2 and edge==0)
		if i==0:
			city.frame = pose
			_watchtower(city,d*.5-.71)
	city.frame = Transform3D.IDENTITY


static func _piece(city, mat: String, p: Vector3, size: Vector3, solid := false,
		roll := 0.0, reach := 156) -> void:
	city._piece(mat,p,size,solid,Vector3(0,0,roll),"box",reach)


static func _leaf_mesh() -> ArrayMesh:
	# The arc and rectangular boards are one leaf silhouette, not a
	# rectangular patch interrupting the brick lintel.
	var points := PackedVector2Array([Vector2(-.5,0),Vector2(-.5,.78)])
	for i in range(1,13):
		var a := PI*i/12.0
		points.append(Vector2(-.5*cos(a),.78+.22*sin(a)))
	points.append(Vector2(.5,0))
	var src := SurfaceTool.new()
	src.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in points.size():
		for p in [Vector2(0,.43), points[i], points[(i+1)%points.size()]]:
			src.set_normal(Vector3.BACK)
			src.set_uv(p)
			src.add_vertex(Vector3(p.x,p.y,0))
	src.index()
	return src.commit()


static func _arch(city, x: float, base: float, z: float, half: float, rise: float,
		material: String, thickness: float) -> void:
	for i in 11:
		var a := PI*i/11.0
		var b := PI*(i+1)/11.0
		var p := Vector2(x+half*cos(a),base+rise*sin(a))
		var q := Vector2(x+half*cos(b),base+rise*sin(b))
		var c := (p+q)*.5
		_piece(city,material,Vector3(c.x,c.y,z+.092),
				Vector3(p.distance_to(q)+thickness*.34,thickness,.21),false,(q-p).angle(),110)


static func _gate(city, x: float, z: float, w: float, h: float, glass := false) -> void:
	var pose: Transform3D = city.frame
	city.front_doors.append(pose.translated_local(Vector3(x,0,z)))
	city._piece(GateWood,Vector3(x,.015,z+.075),Vector3(w,h,1),false,Vector3.ZERO,DoorLeaf,178)
	var spring := h*.78
	_arch(city,x,spring,z,w*.5+.057,h*.22+.033,"stone",.14 if glass else .115)
	for side in [-1,1]:
		_piece(city,"stone",Vector3(x+side*(w*.5+.081),spring*.5,z+.105),
				Vector3(.13,spring,.22),false,0,130)
		for y in [.46,1.31]:
			_piece(city,"iron",Vector3(x+side*w*.36,y,z+.12),Vector3(w*.18,.074,.052),false,0,83)
	for j in 9:
		_piece(city,DarkBrick,Vector3(x+(j-4)*w*.103,spring*.5,z+.097),Vector3(.034,spring,.032),false,0,92)
	_piece(city,"iron",Vector3(x,spring*.5,z+.123),Vector3(.058,spring,.05),false,0,105)
	if glass:
		_piece(city,"panes",Vector3(x,2.38,z+.093),Vector3(w*.53,.37,.056),false,0,112)


static func _window(city,x: float,y: float,z: float,w: float, h: float) -> void:
	_piece(city,"panes",Vector3(x,y,z+.067),Vector3(w,h,.10),false,0,147)
	_piece(city,"boards",Vector3(x,y,z+.126),Vector3(.054,h,.058),false,0,109)
	_piece(city,"boards",Vector3(x,y+.26*h,z+.126),Vector3(w,.044,.058),false,0,91)
	_piece(city,"stone",Vector3(x,y-h*.5-.085,z+.097),Vector3(w+.29,.146,.26),false,0,130)
	_arch(city,x,y+h*.5+.03,z,w*.5+.09,.22,DarkBrick,.118)
	for side in [-1,1]:
		_piece(city,DarkBrick,Vector3(x+side*(w*.5+.086),y,z+.077),Vector3(.12,h,.23),false,0,118)


static func _cornice(city,w: float,z: float,h: float) -> void:
	for y in [h-.42,h-.17]:
		_piece(city,DarkBrick,Vector3(0,y,z+.085),Vector3(w+.095,.158,.275),false,0,249)
	var n := maxi(2,floori(w/.49))
	for j in n:
		_piece(city,DarkBrick,Vector3(w*((j+.5)/n-.5),h-.6,z+.078),Vector3(.22,.255,.226),false,0,108)


static func _main_front(city,w: float,z: float) -> void:
	_cornice(city,w,z,Height)
	_piece(city,"stone",Vector3(0,3.54,z+.093),Vector3(w,.21,.23),false,0,237)
	for side in [-1,1]:
		for i in 3:
			var x: float = side*(4.1 + 3.46*i)
			_gate(city,x,z,2.52,3.06)
			for offset in [-.54,.54]:
				_window(city,x+offset,5.19,z,.88,1.72)
		for j in 3:
			var x: float = side*(2.76+3.46*j)
			_piece(city,DarkBrick,Vector3(x,1.7,z+.06),Vector3(.36,3.39,.19),false,0,135)
	_piece(city,MainBrick,Vector3(0,3.58,z+.116),Vector3(3.35,7.03,.29),false,0,291)
	_gate(city,0,z+.257,1.59,2.96,true)
	_window(city,0,5.16,z+.26,1.42,1.59)
	city._sign("ПОЖАРНАЯ ЧАСТЬ",Vector3(0,3.62,z+.34),3.12)
	city._sign("1884",Vector3(0,6.83,z+.335),1.42)


static func _regular_wall(city,w: float,z: float,h: float,stable_gate: bool) -> void:
	_cornice(city,w,z,h)
	var n := maxi(3,roundi(w/2.63))
	if stable_gate and n%2==0: n -= 1
	for j in n:
		var x := w*((j+.5)/n-.5)
		if stable_gate and absf(x)<.01:
			_gate(city,0,z,2.18,2.68)
		else:
			_window(city,x,1.84,z,minf(1.34,w/n*.55),1.33 if h<5 else 1.64)
		if h>5:
			_window(city,x,5.07,z,minf(1.2,w/n*.59),1.60)


static func _watchtower(city,z: float) -> void:
	for part in [[8.9,3.92,4.2],[11.68,3.52,1.38],[15.2,3.25,5.66],[19.1,3.03,2.35]]:
		city._piece(MainBrick,Vector3(0,part[0],z),Vector3(part[1],part[2],part[1]),false,Vector3.ZERO,Octagon,365)
	for y in [10.82,12.26,16.48,18.05,20.18,20.44]:
		var radius := 3.55 if y<18 else 3.79
		city._piece(DarkBrick,Vector3(0,y,z),Vector3(radius,.27,radius),false,Vector3.ZERO,Octagon,361)
	var saved: Transform3D = city.frame
	for i in 8:
		var a := TAU*(i+.5)/8.0
		city.frame = saved.translated_local(Vector3(0,0,z)).rotated_local(Vector3.UP,a)
		if i%2==0:
			_window(city,0,13.95,1.62, .68,1.63)
			city._piece("stone",Vector3(0,17.09,1.56),Vector3(.85,.135,.85),false,Vector3(PI/2,0,0),"tube",182)
			city._piece("panes",Vector3(0,17.09,1.67),Vector3(.65,.097,.65),false,Vector3(PI/2,0,0),"tube",170)
		_piece(city,"iron",Vector3(.59,21.38,1.52),Vector3(.103,1.77,.103),false,0,267)
		_piece(city,"iron",Vector3(0,21.15,1.70),Vector3(1.41,.079,.062),false,0,236)
		for x in [-.57,-.29,0,.29,.57]:
			_piece(city,"iron",Vector3(x,20.88,1.70),Vector3(.047,.57,.047),false,0,171)
	city.frame = saved
	# Unique canopy: an ordinary static mesh has the same single draw
	# as one instanced canopy and exposes its transform in headless QA.
	var shelter := MeshInstance3D.new()
	shelter.name = "VasilyWatchCanopy"
	shelter.mesh = city.shapes[Canopy]
	shelter.transform = saved.translated_local(Vector3(0,22.17,z))
	shelter.material_override = city.finishes.slate
	shelter.visibility_range_end = 418
	shelter.visibility_range_end_margin = 6
	city.add_child(shelter)
	city._piece("iron",Vector3(0,24.83,z),Vector3(.116,1.54,.116),false,Vector3.ZERO,"tube",421)
	_piece(city,"iron",Vector3(.32,25.33,z),Vector3(.66,.09,.13),false,0,383)
