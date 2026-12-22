extends RefCounted

const Vault = preload("res://scripts/world/capital1899/masonry_vault.gd")
## Shared survey poses keep the silhouette, physics, and chart in registration.
## The host owns the material palette and the sector MultiMesh batches.
const G = preload("res://scripts/world/district_geometry.gd")
const S = preload("res://scripts/world/district_surfaces.gd")
var city
var plan: Dictionary
var base: Transform3D


func _init(host) -> void:
	city = host
	plan = host.survey


func build(include_fortress := true) -> void:
	prepare_shapes()
	_cathedral()
	if include_fortress:
		_fortress()
	city.frame = Transform3D.IDENTITY


func prepare_shapes() -> void:
	# A revolved profile is stored once, including all 96 colonnade shafts.
	city.shapes.kazan_shaft = _turned([
		[.34,0],[.34,.27],[.30,.30],[.31,.43],[.255,.50],
		[.223,5.42],[.26,5.5],[.25,5.58],[.34,5.86],[.36,5.93],[.36,6.0]
	],16)
	city.shapes.kazan_dome = _turned([
		[5.15,0],[5.15,.22],[4.92,.34],[4.78,1.4],[4.38,2.52],
		[3.74,3.54],[2.98,4.27],[2,4.93],[1,5.32],[.04,5.46]
	],64)
	city.shapes.kazan_lantern = _turned([
		[1.08,0],[1.08,.38],[.8,.46],[.8,1.38],[.97,1.47],[.96,1.58],
		[.78,1.94],[.43,2.26],[.18,2.55],[.03,2.65]
	],24)
	city.shapes.gable = _gable()


func _turned(profile: Array, steps: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in profile.size()-1:
		var low := Vector2(profile[row][0],profile[row][1])
		var high := Vector2(profile[row+1][0],profile[row+1][1])
		var slope := low.direction_to(high)
		for j in steps:
			for corner in [0,1,2,2,1,3]:
				var p := low if corner%2 == 0 else high
				var a := TAU*(j+floorf(corner*.5))/steps
				var radial := Vector3(sin(a),0,cos(a))
				st.set_normal(radial*slope.y-Vector3.UP*slope.x)
				st.set_uv(Vector2(a*low.x,p.y))
				st.add_vertex(radial*p.x+Vector3.UP*p.y)
	st.index()
	return st.commit()


func _gable() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts := [Vector3(-.5,0,.5),Vector3(0,1,.5),Vector3(.5,0,.5),
			Vector3(-.5,0,-.5),Vector3(0,1,-.5),Vector3(.5,0,-.5)]
	for i in [0,1,2, 5,4,3, 0,3,1, 1,3,4, 1,4,2, 2,4,5, 0,2,3, 2,5,3]:
		st.set_uv(Vector2(pts[i].x,pts[i].y))
		st.set_smooth_group(-1)
		st.add_vertex(pts[i])
	st.generate_normals()
	return st.commit()


func _place(x: float,z: float,yaw := 0.0) -> void:
	city.frame = base.translated_local(Vector3(x,0,z)).rotated_local(Vector3.UP,yaw)


func _block(mat: String, at: Vector3, size: Vector3, collide := false) -> void:
	city._piece(mat,at,size,collide,Vector3.ZERO,"box",265)
	if collide:
		city.footprints.append(city.frame.translated_local(at).scaled_local(Vector3(size.x,1,size.z)))


func _shaft(at: Vector3) -> void:
	city._piece("cream",at,Vector3.ONE,false,Vector3.ZERO,"kazan_shaft",205)
	city._piece("trim",at+Vector3.UP*6,Vector3(.78,.17,.78))
	# Keep the collision inside the shaft, leaving the rows walkable.
	var hit := CollisionShape3D.new()
	var cylinder := CylinderShape3D.new()
	cylinder.height = 6
	cylinder.radius = .25
	hit.shape = cylinder
	hit.transform = city.frame.translated_local(at+Vector3.UP*3)
	city.solid.add_child(hit)


func _portico(x: float,z: float,yaw: float) -> void:
	_place(x,z,yaw)
	for i in 6:
		_shaft(Vector3((i-2.5)*1.58,0,1.35))
	for u in [-3.35,0,3.35]:
		_block("boards",Vector3(u,2,-1.03),Vector3(1.86,4,.2))
		_block("gold",Vector3(u,2,-.91),Vector3(.06,3.6,.05))
	_block("ochre",Vector3(0,6.67,0),Vector3(10.3,1.17,3.8))
	_block("trim",Vector3(0,7.26,0),Vector3(10.8,.28,4.15))
	city._piece("cream",Vector3(0,7.38,.22),Vector3(10.8,1.94,3.5),false,Vector3.ZERO,"gable")
	for signum in [-1,1]:
		city._piece("trim",Vector3(signum*2.7,8.4,1.99),Vector3(5.85,.22,.33),
				false,Vector3(0,0,-signum*.345))
	# Radiating gilded tympanum relief.
	for i in range(-10,11):
		var angle := i*.128
		var length := 1.22+.94*pow(absf(angle),3)
		city._piece("gold",Vector3(sin(angle)*length*.5,7.45+cos(angle)*length*.5,2.04),
				Vector3(.066,length,.073),false,Vector3(0,0,-angle),"box",115)
	city._piece("gold",Vector3(0,7.62,2.12),Vector3(1.22,.63,.1),false,Vector3.ZERO,"gable")
	for j in 24:
		_block("trim",Vector3((j-11.5)*.425,7,1.96),Vector3(.21,.17,.22))


func _cathedral() -> void:
	var pose: Array = plan.kazan
	city._site(pose[0],pose[1],pose[2])
	base = city.frame
	for part in plan.kaz_parts:
		city._site(part[0],part[1],part[4])
		_block("cream",Vector3.UP*3.86,Vector3(part[2],7.8,part[3]),true)
		_block("stone",Vector3.UP*.43,Vector3(part[2]+.3,.9,part[3]+.28))
		_block("trim",Vector3.UP*7.7,Vector3(part[2]+.53,.39,part[3]+.52))
		_block("copper",Vector3.UP*7.99,Vector3(part[2]+.52,.23,part[3]+.52))
	_place(0,0)
	# Semi-circular eastern apse and the long western nave.
	city._piece("cream",Vector3(8.35,3.82,0),Vector3(5.8,7.76,5.8),true,Vector3.ZERO,"tube")
	city._piece("copper",Vector3(8.35,7.88,0),Vector3(6.1,.42,6.1),false,Vector3.ZERO,"tube")
	for side in [-1,1]:
		for i in 5:
			var x := -15.36+i*2.23
			_block("trim",Vector3(x,3.86,side*5.35),Vector3(.45,6.15,.32))
			_block("panes",Vector3(x+.99,4.2,side*5.33),Vector3(1,2.82,.11))
		city._piece("copper",Vector3(-7.3,8.86,side*2.7),Vector3(18.9,.26,5.77),
				false,Vector3(side*.29,0,0),"box",255)
	_portico(0,-10,PI)
	_portico(-17.7,0,-PI/2)
	_portico(0,11.7,0)
	# The annular entablature follows the tangents of the two arcades.
	for p in plan.columns:
		city.frame = Transform3D.IDENTITY
		_shaft(Vector3(p[0],0,p[1]))
	for side in [-1,1]:
		for i in 30:
			var a: float = side*(.235+(i+.5)*.04)
			_place(17.25*sin(a),17.25*cos(a)-27.4,a)
			_block("cream",Vector3.UP*6.58,Vector3(.81,1.06,4.62))
			_block("trim",Vector3.UP*7.16,Vector3(.85,.29,5.09))
			_block("copper",Vector3.UP*7.36,Vector3(.89,.16,4.93))
			_block("cream",Vector3(0,8.05,-2.16),Vector3(.71,.15,.29))
			for offset in [-.13,.13]:
				city._piece("trim",Vector3(offset,7.73,-2.16),Vector3(.122,.62,.122),
						false,Vector3.ZERO,"tube",110)
			if i%2 == 0:
				city.footprints.append(city.frame.scaled_local(Vector3(1.44,1,4.55)))
		# Square portals at the two ends of the colonnade.
		_place(side*16.85,-25.58)
		for post in [-1,1]:
			_block("cream",Vector3(post*2.03,3,0),Vector3(1.41,6,3.53),true)
			_block("stone",Vector3(post*2.03,.37,0),Vector3(1.6,.74,3.7))
		_block("cream",Vector3.UP*6.85,Vector3(5.54,1.78,3.7))
		_block("trim",Vector3.UP*7.82,Vector3(5.93,.34,4))
		_block("cream",Vector3.UP*8.46,Vector3(5.5,1.08,3.57))
		_block("trim",Vector3.UP*9.04,Vector3(5.79,.16,3.82))
		for j in 11:
			city._piece("ochre",Vector3((j-5)*.44,8.45,-1.8),Vector3(.38,.7,.18),
					false,Vector3.ZERO,"sack",105)
		for post in [-1,1]:
			for offset in [-.48,.48]:
				_block("trim",Vector3(post*2.03+offset,3.16,-1.8),Vector3(.21,5.48,.29))
			_block("trim",Vector3(post*2.03,5.81,0),Vector3(1.65,.42,3.9))
		for u in range(3,9):
			_place(side*u,-24.4)
			city._piece("leaves",Vector3.UP*.43,Vector3(1.21,.88,1.44),false,Vector3.ZERO,"bush",115)
		# The two 1837 monuments flank the approach from Nevsky.
		_place(side*11,-25.74)
		_block("stone",Vector3.UP*1.12,Vector3(1.68,2.34,1.68),true)
		city._piece("copper",Vector3.UP*2.28,Vector3.ONE*1.36,false,Vector3.ZERO,"statue")
	# Iron railing around the garden on the west side, with a central opening.
	for i in range(-16,17):
		if abs(i)<2:
			continue
		var a := i*PI/32
		_place(-23-7*cos(a),.5+7*sin(a),a)
		_block("stone",Vector3.UP*.2,Vector3(.39,.47,.74),true)
		_block("iron",Vector3.UP*1.41,Vector3(.093,.1,.76))
		for dz in [-.24,0,.24]:
			city._piece("iron",Vector3(0,.94,dz),Vector3(.05,1.2,.05),false,Vector3.ZERO,"box",68)
	_place(0,0)
	_dome()


func _dome() -> void:
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color("586568")
	metal.metallic = .34
	metal.roughness = .62
	city.finishes.zinc = metal
	city._piece("cream",Vector3.UP*12.23,Vector3(8.28,8.8,8.28),false,Vector3.ZERO,"tube",355)
	for i in 16:
		var a := TAU*i/16
		_place(4.09*sin(a),4.09*cos(a),a)
		_block("panes",Vector3.UP*13.23,Vector3(.88,3.8,.18))
		_block("ochre",Vector3(.8,13.23,0),Vector3(.48,5.32,.42))
		_block("trim",Vector3(0,15.38,0),Vector3(1.19,.25,.39))
		_block("cream",Vector3(0,13.23,.12),Vector3(.048,3.83,.07))
		for y in range(12,15):
			_block("cream",Vector3(0,y,.12),Vector3(.89,.056,.07))
		# Dormers and standing seams above the drum.
		_place(3.95*sin(a),3.95*cos(a),a)
		_block("cream",Vector3.UP*17.64,Vector3(1.08,1.53,.61))
		_block("panes",Vector3(0,17.74,.34),Vector3(.58,.82,.1))
		city._piece("trim",Vector3.UP*18.39,Vector3(1.44,.68,.9),false,Vector3.ZERO,"gable")
		var rib := base.rotated_local(Vector3.UP,a+PI/16)
		for j in 9:
			var r0 := PI*.5*j/9
			var r1 := PI*.5*(j+1)/9
			var p := Vector3(0,16.92+5.33*sin(r0),4.37*cos(r0))
			var q := Vector3(0,16.92+5.33*sin(r1),4.37*cos(r1))
			city.frame = rib*Transform3D(Basis.looking_at(q-p),(p+q)*.5)
			city._piece("iron",Vector3.ZERO,Vector3(.096,.14,p.distance_to(q)+.05),false,Vector3.ZERO,"box",165)
	_place(0,0)
	for y in [9.6,10.36,16.04,16.6]:
		city._piece("trim",Vector3.UP*y,Vector3(9.14,.39,9.14),false,Vector3.ZERO,"tube",350)
	city._piece("zinc",Vector3.UP*16.72,Vector3(.85,1,.85),false,Vector3.ZERO,"kazan_dome",400)
	city._piece("zinc",Vector3.UP*21.81,Vector3.ONE,false,Vector3.ZERO,"kazan_lantern",400)
	city._piece("gold",Vector3.UP*24.61,Vector3(.85,.9,.85),false,Vector3.ZERO,"sack",400)
	_block("gold",Vector3.UP*25.96,Vector3(.14,2.14,.14))
	_block("gold",Vector3.UP*26.32,Vector3(1.36,.14,.14))


func _fortress() -> void:
	for tree in plan.fort_trees:
		city._tree(tree[0],tree[1],true,false,205)
	for i in plan.walls.size():
		var wall: Array = plan.walls[i]
		var height := 4.65 if i<3 else 3.62
		for j in range(1,wall.size()):
			var a := Vector3(wall[j-1][0],0,wall[j-1][1])
			var b := Vector3(wall[j][0],0,wall[j][1])
			var length := a.distance_to(b)
			city.frame = Transform3D(Basis.looking_at(b-a),(a+b)*.5)
			_block("brick",Vector3.UP*(height*.49),Vector3(3,height,length+.8),true)
			_block("stone",Vector3.UP*.47,Vector3(3.21,1.05,length+.94))
			_block("trim",Vector3.UP*height,Vector3(3.28,.25,length+1.07))
			_block("lawn",Vector3.UP*(height+.16),Vector3(3.04,.16,length+1))
			var count := maxi(1,roundi(length/4.2))
			for k in count:
				var z := length*((k+.5)/count-.5)
				_block("stone",Vector3(1.51,2.1,z),Vector3(.1,1.51,1.44))
				_block("boards",Vector3(1.57,2.05,z),Vector3(.1,1.24,1.05))
	for i in plan.gates.size():
		var gate: Array = plan.gates[i]
		city._site(gate[0],gate[1],gate[2])
		_gate(i == 0)
	var ranges := preload("res://scripts/world/capital1899/fort_ranges.gd").new(city)
	var fitted := {}
	for spec in plan.fort_buildings:
		fitted[int(spec[0])] = spec
	for i in range(1,plan.fort_houses.size()):
		if fitted.has(i):
			ranges.build(fitted[i])
			continue
		city._house(plan.fort_houses[i],"cream" if i%2 else "ochre",city.Facade.MONUMENT)
	for range_lot in plan.arsenal:
		city._house(range_lot,"brick",city.Facade.MONUMENT)
	_peter_and_paul()


func _gate(petrovsky: bool) -> void:
	for side in [-1,1]:
		_block("ochre",Vector3(side*3.52,2.9,0),Vector3(2.04,5.9,3.8),true)
		for face in [-1,1]:
			city._column(Vector3(side*3.2,0,face*2.08),5.66,.61)
	_block("cream",Vector3.UP*5.69,Vector3(9.2,1.18,3.86),true)
	_block("trim",Vector3.UP*6.28,Vector3(9.62,.35,4.55))
	Vault.build(city,"fort_gate","cream",0,5.,3.8,2.93,1.82,5.1)
	if petrovsky:
		_block("ochre",Vector3.UP*7.52,Vector3(6,2.2,2.4))
		_block("stone",Vector3(0,7.53,1.22),Vector3(4.72,1.5,.25))
		city._piece("cream",Vector3.UP*8.6,Vector3(6.76,1.31,2.72),false,Vector3.ZERO,"gable")
		for side in [-1,1]:
			city._piece("copper",Vector3(side*3.82,6.5,1.5),Vector3.ONE,false,Vector3.ZERO,"statue")


func _peter_and_paul() -> void:
	var cathedral: Array = plan.fort_houses[0]
	city._site(cathedral[0],cathedral[1],cathedral[4])
	base = city.frame
	_block("ochre",Vector3.UP*4,Vector3(22,8,7.6),true)
	_block("trim",Vector3.UP*7.95,Vector3(22.5,.48,8.03))
	for side in [-1,1]:
		city._piece("copper",Vector3(0,9,side*1.98),Vector3(22.3,.24,4.44),
				false,Vector3(side*.42,0,0),"box",320)
		for i in 7:
			var x := i*2.5-6
			_block("trim",Vector3(x,4.17,side*3.88),Vector3(.4,7.45,.4))
			_block("panes",Vector3(x+1.23,4.52,side*3.86),Vector3(1.05,3.73,.14))
	_place(6.1,0)
	city._piece("cream",Vector3.UP*10.8,Vector3(5,4,5),false,Vector3.ZERO,"tube")
	city._piece("copper",Vector3.UP*12.61,Vector3.ONE*.56,false,Vector3.ZERO,"kazan_dome",350)
	city._piece("gold",Vector3.UP*15.51,Vector3.ONE*.7,false,Vector3.ZERO,"kazan_lantern",350)
	_block("gold",Vector3.UP*17.84,Vector3(.11,1.52,.11))
	_block("gold",Vector3.UP*18,Vector3(.86,.11,.11))
	_place(-8,0)
	for i in 3:
		var w := 6.28-i*1.14
		var h := 8+i*5.03
		_block("ochre",Vector3.UP*(h+2.47),Vector3(w,5.09,w))
		_block("trim",Vector3.UP*(h+4.98),Vector3(w+.62,.44,w+.62))
		for j in 4:
			_place(-8,0,j*PI/2)
			_block("panes",Vector3(0,h+2.51,w*.5+.05),Vector3(w*.39,3.4,.15))
			for side in [-1,1]:
				_block("trim",Vector3(side*w*.39,h+2.5,w*.5),Vector3(.37,4.76,.39))
			if i==1:
				city._piece("iron",Vector3(0,h+2.52,w*.5+.16),Vector3(2.35,.2,2.35),
						false,Vector3(PI/2,0,0),"tube")
				_block("gold",Vector3(.3,h+2.52,w*.5+.31),Vector3(.78,.12,.1))
				_block("gold",Vector3(0,h+2.93,w*.5+.31),Vector3(.1,.94,.1))
		_place(-8,0)
	city._piece("copper",Vector3.UP*23.4,Vector3(.48,.72,.48),false,Vector3.ZERO,"kazan_dome",390)
	city._spire(Vector3.UP*27,21)
	city._piece("gold",Vector3.UP*48.5,Vector3.ONE*1.11,false,Vector3.ZERO,"angel",430)

func resurrection_domes(parent: Node3D, at: Vector3, size: Vector3) -> void:
	var bronze := G.solid_material(Color("43584d"))
	var gold := G.solid_material(Color("dca63a"))
	var church := G.group(parent,"ResurrectionChurch",at)
	church.rotation.y = -.95
	church.scale = size
	var onion := _turned([[3,0],[4,1],[4.3,3],[4,4.4],[2.6,6],[1,7.5],[.12,9]],32)
	var drum := _turned([[3.5,0],[3.5,10],[4,11],[4,12]],32)
	var red := S.make(Color("ad684a"),S.Finish.PLASTER)
	var blue := G.solid_material(Color("32899a"))
	for offset: Vector3 in [Vector3(-19,4,0),Vector3(0,0,9),Vector3(0,0,-9),Vector3(16,0,8),Vector3(16,0,-8)]:
		var tower := G.group(church,"Tower",offset)
		G.mesh_part(tower,"Drum",Vector3(0,-5,0),drum,red)
		G.mesh_part(tower,"Dome",Vector3.UP*7,onion,gold if offset.x<0 else blue)
		G.box(tower,"Finial",Vector3.UP*17,Vector3(.2,3,.2),gold)
		G.box(tower,"Cross",Vector3.UP*17.6,Vector3(1.7,.2,.2),gold)
	G.mesh_part(church,"Tent",Vector3(7,0,0),_turned([
		[7,0],[7,10],[8,11],[7,14],[7.3,15],[2.2,42],[2.4,43]],8),bronze)
	G.mesh_part(church,"Dome",Vector3(7,43,0),onion,gold)
	G.box(church,"Finial",Vector3(7,53.8,0),Vector3(.25,4.4,.25),gold)
	G.box(church,"Cross",Vector3(7,54.3,0),Vector3(2,.25,.25),gold)
