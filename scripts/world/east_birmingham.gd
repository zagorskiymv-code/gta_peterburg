extends Node3D

const StaticDepth = preload("res://scripts/world/static_depth_mesh.gd")
const MATERIAL = preload("res://materials/birmingham.gdshader")
const CITIZEN = preload("res://scenes/npc/citizen_npc.tscn")
const Outfit = preload("res://scripts/npc/citizen_wardrobe.gd").Outfit
const Horse = preload("res://scripts/vehicles/horse_visual.gd")
const LAMP = preload("res://scenes/world/props/gas_lamp.tscn")
const BENCH = preload("res://scenes/world/props/wooden_bench.tscn")
const ASSETS := "res://resources/birmingham/"

var finishes := {}
var batches := {}
var shapes := {}
var frame := Transform3D.IDENTITY
var solid := StaticBody3D.new()
var rng := RandomNumberGenerator.new()
var footprints: Array[Transform3D] = []


func _ready() -> void:
	rng.seed = 1899
	_begin_compound()
	_palette()
	_ground()
	_tunnel()
	_works()
	_town()
	_furnish()
	_flush()
	_life()


func _paint(key: String, tile: String, tint: String = "ffffff", span := 2.0, glow := 0.0) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = MATERIAL
	mat.set_shader_parameter("diffuse", load(ASSETS + tile + (".png" if tile == "brick" else ".jpg")))
	mat.set_shader_parameter("relief", load(ASSETS + tile + "_pbr.png"))
	mat.set_shader_parameter("grime", preload("res://resources/birmingham/soil.jpg"))
	mat.set_shader_parameter("tint", Color(tint))
	mat.set_shader_parameter("metal", 0.64 if tile == "iron" else 0.0)
	mat.set_shader_parameter("span", span)
	mat.set_shader_parameter("glow", glow)
	mat.set_shader_parameter("window_glass", key == "glass")
	mat.set_shader_parameter("paved", tile == "setts")
	finishes[key] = mat


func _palette() -> void:
	for tile in ["brick","soil","slate","glass","flags","boards","iron","lime","setts"]:
		_paint(tile, tile)
	_paint("burnt","brick","b0a39d")
	_paint("ochre","brick","ffdbb0")
	_paint("ash","brick","88807e")
	_paint("coal","soil","484f59")
	_paint("steel","iron","81969b")
	_paint("green","boards","69927e")
	_paint("lit","glass","ffe4a0",1.3,1.35)
	_paint("stone","flags","c8c0b9",3.0)
	var tube := CylinderMesh.new()
	tube.height = 1
	tube.top_radius = .5
	tube.bottom_radius = .5
	tube.radial_segments = 12
	tube.rings = 1
	var stack := CylinderMesh.new()
	stack.height = 1
	stack.radial_segments = 24
	stack.top_radius = .31
	stack.bottom_radius = .5
	stack.rings = 1
	var sack := SphereMesh.new()
	sack.radius = .5
	sack.height = 1
	sack.radial_segments = 10
	sack.rings = 5
	var wheel := TorusMesh.new()
	wheel.inner_radius = .42
	wheel.outer_radius = .5
	wheel.rings = 24
	wheel.ring_segments = 6
	shapes = {"box":StaticDepth.unit_box(),"tube":tube,"stack":stack,"sack":sack,"wheel":wheel}


func _begin_compound() -> void:
	# Keep insertion order, shape owners and node paths. Adding a live shape
	# makes Jolt rebuild the compound for every new box (thousands per district).
	# DISABLE_MODE_REMOVE keeps it out of the space until _flush, synchronously
	# within _ready, before the first physics tick or the lamp visibility queries.
	solid.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(solid)


func _piece(mat: String, at: Vector3, size: Vector3, collide := false, rot := Vector3.ZERO, shape := "box", reach := 180) -> void:
	var tr := frame * Transform3D(Basis.from_euler(rot), at)
	if collide:
		var hit := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = size
		hit.shape = box
		hit.transform = tr
		solid.add_child(hit)
	var cell := (tr.origin / 48.0).floor()
	var key := [cell,mat,shape,reach]
	var transforms: Variant = batches.get(key)
	if transforms == null:
		transforms = []
		batches[key] = transforms
	transforms.append(tr.scaled_local(size))


func _flush() -> void:
	solid.process_mode = Node.PROCESS_MODE_INHERIT
	for key in batches:
		var transforms: Array = batches[key]
		var group := MultiMeshInstance3D.new()
		var mesh := MultiMesh.new()
		mesh.transform_format = MultiMesh.TRANSFORM_3D
		mesh.mesh = shapes[key[2]]
		mesh.instance_count = transforms.size()
		for i in mesh.instance_count:
			mesh.set_instance_transform(i, transforms[i])
		group.multimesh = mesh
		group.material_override = finishes[key[1]]
		group.visibility_range_end = key[3]
		group.visibility_range_end_margin = 6
		if key[3] < 70 or key[1] in ["distant","far_bark"]:
			group.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(group)
	batches.clear()


func _height(x: float, z: float) -> float:
	return town_grade(x,z)


static func town_grade(x: float,z: float) -> float:
	var slope := smoothstep(52,115,x)
	var hill := 1.65*slope + 1.35*smoothstep(153,219,x)
	var hollow := .68*sin(z*.049)*slope
	return .006 + hill + hollow + .068*sin(x*.32)*sin(z*.42)*slope


func _site(x: float, z: float, yaw := 0.0) -> void:
	frame = Transform3D(Basis(Vector3.UP,yaw),Vector3(x,_height(x,z),z))


func _point(x: float, z: float) -> Vector3:
	return Vector3(x,_height(x,z),z)


func _ground() -> void:
	var mesh := ArrayMesh.new()
	for road in [true,false]:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for x in range(0,244,2):
			for z in range(-90,90,2):
				if x < 64 and abs(z+1)>6:
					continue
				var paved: bool = abs(z+1)<=5 or abs(z-43)<=3 or abs(z+45)<=3 or abs(x-85)<=3 or abs(x-143)<=5 or abs(x-209)<=3
				if paved != road:
					continue
				for corner: Vector2 in [Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.ZERO,Vector2.ONE,Vector2.DOWN]:
					st.add_vertex(_point(x+corner.x*2,z+corner.y*2))
		st.generate_normals()
		st.set_material(finishes["setts" if road else "soil"])
		st.commit(mesh)
	var land := MeshInstance3D.new()
	land.name = "FoundryGround"
	land.mesh = mesh
	add_child(land)
	var floor_hit := CollisionShape3D.new()
	floor_hit.shape = mesh.create_trimesh_shape()
	solid.add_child(floor_hit)
	for side in [-1,1]:
		for x in range(69,244,10):
			if x in [79,89,209,219]:
				continue
			_site(x,89*side)
			_piece("burnt",Vector3(0,1.5,0),Vector3(10,4.4,.7),true)
			_piece("stone",Vector3(0,3.8,0),Vector3(10,.25,.9))
		for z in range(12,85,12):
			if side < 0 and z in [36,48]:
				continue
			_site(64.5,z*side)
			_piece("ash",Vector3(0,2,0),Vector3(1,5,12),true)
		for z in range(5,90,10):
			if z == 5 or (side < 0 and z in [35,45]):
				continue
			_site(243,z*side)
			_piece("burnt",Vector3(0,2,0),Vector3(1,5,10),true)
		for x in range(66,240,4):
			if abs(x-85)<7 or abs(x-143)<9 or abs(x-209)<7:
				continue
			_site(x,side*6.7)
			var grade := atan((_height(x+2,side*6.7)-_height(x-2,side*6.7))/4)
			_piece("flags",Vector3(0,-.1,0),Vector3(4,.4,1.9),true,Vector3(0,0,grade))
			_piece("stone",Vector3(0,-.06,-.93*side),Vector3(4,.35,.21),false,Vector3(0,0,grade))
			if x%16==2:
				for i in 9:
					_piece("steel",Vector3((i-4)*.079,.044,-1.23*side),Vector3(.048,.025,.32),false,Vector3.ZERO,"box",48)
	frame = Transform3D.IDENTITY


func _sign(title: String, at: Vector3, width: float, yaw := 0.0) -> void:
	var basis := Basis(Vector3.UP,yaw)
	_piece("green",at,Vector3(width,1,.15),false,Vector3(0,yaw,0))
	for y in [-.45,.45]:
		_piece("lime",at+Vector3.UP*y,Vector3(width,.042,.18),false,Vector3(0,yaw,0))
	var label := Label3D.new()
	label.font = preload("res://scripts/ui/period_theme.gd").typeface()
	label.text = title
	label.font_size = 84
	label.pixel_size = minf(.009,width/(title.length()*65.0))
	label.outline_size = 2
	label.modulate = Color("ecd39d")
	label.transform = frame*Transform3D(basis,at+basis*Vector3(0,0,.1))
	label.visibility_range_end = 73
	add_child(label)


func _light(at: Vector3) -> void:
	var gas := OmniLight3D.new()
	gas.position = frame*at
	gas.light_color = Color("ffae60")
	gas.light_energy = 3.4
	gas.omni_range = 9
	gas.distance_fade_enabled = true
	gas.distance_fade_begin = 36
	add_child(gas)


func _tunnel() -> void:
	for side in [-1,1]:
		_piece("ash",Vector3(32,1.35,side*5.55),Vector3(64,3.6,1.1),true)
		_piece("stone",Vector3(32,.3,side*5),Vector3(64,.65,.38),true)
		_piece("iron",Vector3(32,2.54,side*4.86),Vector3(.19,64,.19),false,Vector3(0,0,PI/2),"tube")
		_piece("burnt",Vector3(32,4,side*10),Vector3(58,9,10),true)
		_piece("soil",Vector3(32,3.4,side*21),Vector3(57,5,17),false,Vector3(side*.48,0,0))
	_piece("soil",Vector3(32,9,0),Vector3(58,1.2,30),true)
	for i in 24:
		var a := PI*(i+.5)/24
		var radial := Vector3(0,sin(a),cos(a))
		var center := Vector3(32,2.9,0)
		_piece("burnt",center+radial*5.24,Vector3(64,.76,.55),true,Vector3(-a,0,0))
		for x in range(0,65,8):
			_piece("stone",center+radial*4.94+Vector3.RIGHT*(x-32),Vector3(.62,.69,.36),false,Vector3(-a,0,0))
	for x in range(0,65,8):
		for side in [-1,1]:
			_piece("stone",Vector3(x,1.48,4.98*side),Vector3(.62,3,.44))
		var s := 1 if x%16 else -1
		var lamp := Vector3(x,2.9,s*4.42)
		_piece("lit",lamp,Vector3(.32,.54,.32))
		for y in [-.3,.3]:
			_piece("steel",lamp+Vector3.UP*y,Vector3(.45,.1,.45))
		_light(lamp-Vector3(0,0,s*.45))
	for x in [1,63]:
		for s in [-1,1]:
			_piece("brick",Vector3(x,4.6,s*8),Vector3(2,10,6),true)
			_piece("stone",Vector3(x,9.7,s*8),Vector3(2.4,.4,6.4))
			for j in 10:
				var z := .25+j*.5
				var bottom := 2.9+sqrt(25-z*z)
				_piece("brick",Vector3(x,(bottom+9.6)/2,z*s),Vector3(1.95,9.6-bottom,.5))
	_sign("ПЕТЕРБУРГЪ",Vector3(64.08,8.83,0),8,PI/2)
	_sign("БИРМЕНБУРГЪ",Vector3(66.5,2.1,9),5.2,-PI/2)
	for z in [7,11]:
		_piece("boards",Vector3(66.65,1.26,z),Vector3(.18,2.7,.18),true)

func _window(at: Vector3, factory: bool, door: bool) -> void:
	var w := 2.45 if factory else 1.18
	var h := 2.65 if factory else 1.68
	if door:
		h = 2.72 if factory else 2.35
		var doorstep := frame * at
		at.y = h*.5+.2+_height(doorstep.x,doorstep.z)-frame.origin.y
	rng.randf() # Preserve the seeded layout after moving the light schedule to the shader.
	_piece("steel",at,Vector3(w+.24,h+.22,.15))
	_piece("boards" if door else "glass",at+Vector3.BACK*.085,Vector3(w,h,.07))
	var trim := "steel" if factory else "green"
	for s in [-1,1]:
		_piece(trim,at+Vector3(s*w*.5,0,.15),Vector3(.09,h,.14))
		_piece("stone",at+Vector3(0,s*(h*.5+.075),.1),Vector3(w+.37,.15,.37))
	if door:
		for y in [-.82,.82]:
			_piece("iron",at+Vector3(0,y,.16),Vector3(w,.11,.08))
		_piece("iron",at+Vector3(.38,0,.24),Vector3(.12,.12,.13),false,Vector3.ZERO,"sack",55)
		_piece("stone",at+Vector3(0,-h*.5-.25,.34),Vector3(w+.36,.48,.68),true)
	else:
		var count := 5 if factory else 2
		for i in range(1,count):
			_piece(trim,at+Vector3(w*(float(i)/count-.5),0,.14),Vector3(.045,h,.064),false,Vector3.ZERO,"box",62)
		for i in range(1,count+1):
			_piece(trim,at+Vector3(0,h*(float(i)/(count+1)-.5),.14),Vector3(w,.055,.07),false,Vector3.ZERO,"box",62)
	if factory or door:
		var radius := w*.68
		for i in range(-4,5):
			var a := i*.2
			var p := at+Vector3(radius*sin(a),h*.5+.18+radius*(cos(a)-.65),.11)
			_piece("lime" if i==0 else "ochre",p,Vector3(radius*.19,.28,.29),false,Vector3(0,0,-a),"box",92)


func _range(x: float,z: float,width: float,depth: float,floors: int,yaw: float,factory := false,title := "") -> void:
	_site(x,z,yaw)
	footprints.append(frame.scaled_local(Vector3(width,1,depth)))
	var wall: String = ["brick","burnt","ochre","ash" if factory else "brick"][rng.randi()%4]
	var storey := 4.65 if factory else 3.35
	var height := floors*storey+.53
	_piece(wall,Vector3(0,height*.5-.6,0),Vector3(width,height+1.2,depth),true,Vector3.ZERO,"box",350)
	_piece("ash",Vector3(0,-.16,0),Vector3(width+.19,1.56,depth+.19),true)
	_piece("stone",Vector3(0,height-.32,0),Vector3(width+.46,.27,depth+.46))
	_piece("burnt",Vector3(0,height,0),Vector3(width+.33,.42,depth+.33))
	var base := frame
	for side in 4:
		frame = base.rotated_local(Vector3.UP,side*PI/2)
		var length := width if side%2==0 else depth
		var face := (depth if side%2==0 else width)*.5
		var bays := maxi(2,roundi(length/(4.5 if factory else 2.95)))
		var pitch := length/bays
		for i in bays:
			var u := (i+.5)*pitch-length*.5
			for floor_index in floors:
				var entry := floor_index==0 and side%2==0 and i%(6 if factory else 3)==1
				_window(Vector3(u,storey*(floor_index+.54),face+.025),factory,entry)
			if factory or i%3==0:
				_piece(wall,Vector3(u-pitch*.5+.18,height*.5,face+.13),Vector3(.4,height,.43))
				_piece("stone",Vector3(u-pitch*.5+.18,height-.8,face+.14),Vector3(.53,.26,.54))
		_piece("steel",Vector3(length*.5-.35,height*.49,face+.29),Vector3(.14,height,.14),false,Vector3.ZERO,"tube",85)
		for floor_index in range(1,floors):
			_piece("burnt",Vector3(0,storey*floor_index+.02,face+.04),Vector3(length,.21,.23))
	frame = base
	if title:
		_sign(title,Vector3(0,storey+.05,depth*.5+.49),minf(width-.6,13 if factory else 7))
		if not factory:
			_storefront(width,depth*.5)
	var ridges := maxi(1,roundi(depth/7)) if factory else 1
	var span := depth/ridges
	for i in ridges:
		var center := (i+.5)*span-depth*.5
		for s in [-1,1]:
			_piece("slate",Vector3(0,height+span*.126,center+s*span*.25),Vector3(width+.76,.22,span*.56+.38),false,Vector3(s*.46,0,0),"box",320)
		_piece("steel",Vector3(0,height+span*.25+.1,center),Vector3(width+.88,.19,.25))
		for s in [-1,1]:
			for j in 9:
				_piece(wall,Vector3(s*(width*.5-.18),height+span*j/72,center),Vector3(.32,span/36,span*(1-j/9.0)))
	if not factory:
		for i in range(3,int(width),6):
			var pos := Vector3(i-width*.5,height+span*.22,0)
			_piece("burnt",pos,Vector3(1,2.95,.68))
			_piece("stone",pos+Vector3.UP*1.52,Vector3(1.16,.22,.85))
			for s in [-.26,.26]:
				_piece("brick",pos+Vector3(s,1.88,0),Vector3(.32,.54,.32),false,Vector3.ZERO,"tube")


func _storefront(width: float, face: float) -> void:
	var cloth := "green" if width>18 else "brick"
	for i in 16:
		var x := (i-7.5)*.51
		var fabric := "lime" if i%2 else cloth
		_piece(fabric,Vector3(x,2.87,face+1),Vector3(.51,.07,1.56),false,Vector3(.23,0,0))
		_piece(fabric,Vector3(x,2.6,face+1.75),Vector3(.51,.21,.08))
	for side in [-1,1]:
		_piece("steel",Vector3(3.9*side,2.27,face+.94),Vector3(.07,.07,1.75),false,Vector3(-.51,0,0))
		_piece("green",Vector3(3.9*side,1.41,face+.35),Vector3(.19,2.92,.21))
		_piece("lit",Vector3(3.9*side,2.31,face+.64),Vector3(.25,.41,.27))
		_piece("steel",Vector3(3.9*side,2.55,face+.64),Vector3(.36,.09,.38))
	_light(Vector3(0,2.24,face+1.3))


func _works() -> void:
	_range(110,-18,42,19,4,0,true,"БИРМЕНБУРГСКІЙ   ЗАВОДЪ")
	_range(178,-18,46,19,3,0,true,"МЕХАНИЧЕСКІЙ   ЦЕХЪ")
	_range(96,-65,44,28,3,0,true)
	_range(154,-73,56,22,5,0,true,"ЛИТЕЙНЫЙ   ДВОРЪ   •   1874")
	_range(211,-72,45,24,2,0,true)
	_range(226,-23,21,30,3,-PI/2,true)
	_range(78,-24,24,11,2,PI/2,true)
	for pos: Vector3 in [Vector3(125,57,-54),Vector3(177,49,-55),Vector3(190,39,-34),Vector3(104,45,-35)]:
		_site(pos.x,pos.z)
		_piece("burnt",Vector3(0,4,0),Vector3(7,9,7),true)
		_piece("stone",Vector3(0,8.5,0),Vector3(7.4,.42,7.4))
		_piece("ash",Vector3.UP*(pos.y*.5),Vector3(5.9,pos.y,5.9),false,Vector3.ZERO,"stack",430)
		for y in [pos.y-2,pos.y-.4,pos.y-1]:
			_piece("iron",Vector3.UP*y,Vector3(4.15,.42,4.15),false,Vector3.ZERO,"tube",330)
		_smoke(Vector3.UP*pos.y,false)
	_site(143,-16)
	_piece("steel",Vector3(0,10,0),Vector3(25,4,5),true)
	for i in range(-5,6):
		_window(Vector3(i*2.85,10,2.54),false,false)
	for s in [-1,1]:
		_piece("brick",Vector3(7*s,3,9),Vector3(2,7,2),true)
		_piece("stone",Vector3(7*s,6.6,9),Vector3(2.38,.35,2.38))
		_piece("lit",Vector3(7*s,7.1,9),Vector3(.55,.75,.55),false,Vector3.ZERO,"sack")
		for i in 28:
			_piece("steel",Vector3(s*5.96,2,9-i*.22),Vector3(.064,4.2,.064))
		for y in [1,3.8]:
			_piece("steel",Vector3(s*5.96,y,6),Vector3(.12,.15,6))
		_piece("steel",Vector3(s*5.96,.5,6),Vector3(.13,1,6),true)
	_piece("steel",Vector3(0,6,9),Vector3(13,.45,.6),true)
	_sign("ВОРОТА   №  1",Vector3(0,6,9.42),7)
	for s in [-1,1]:
		for i in range(6):
			var x: float = s*(8.4+i*1.41)
			_piece("brick",Vector3(x,.3,9),Vector3(1.41,1.22,.58),true)
			_piece("stone",Vector3(x,.95,9),Vector3(1.41,.2,.72))
			for j in 7:
				_piece("steel",Vector3(x-.6+j*.2,1.93,9),Vector3(.052,1.91,.052))
			for y in [1.32,2.52]:
				_piece("steel",Vector3(x,y,9),Vector3(1.41,.072,.1))
		_light(Vector3(7*s,6.8,9.8))
	_site(155,-32)
	for y in [5,6]:
		_piece("iron",Vector3(0,y,0),Vector3(.65,60,.65),false,Vector3(0,0,PI/2),"tube")
		for x in range(-30,31,5):
			_piece("steel",Vector3(x,y,0),Vector3(.86,.2,.86),false,Vector3(0,0,PI/2),"tube")
	for x in [-28,-18,0,13,28]:
		_piece("steel",Vector3(x,3,0),Vector3(.44,7,.6),true)
	_smoke(Vector3(0,6,0),true)
	# Open moulding shed facing the works yard.
	_site(215,-51)
	_piece("brick",Vector3(0,3,-6),Vector3(24,7,.65),true)
	_piece("slate",Vector3(0,6.5,0),Vector3(25,.46,13),true,Vector3(.08,0,0))
	for x in range(-12,13,6):
		_piece("steel",Vector3(x,3,5),Vector3(.44,7,.44),true)
		_piece("iron",Vector3(x,6,0),Vector3(.27,.42,12))
		_piece("burnt",Vector3(x,1,-4),Vector3(3.2,3,3),true)
		_piece("lit",Vector3(x,1,-2.46),Vector3(2,.75,.12))
	_light(Vector3(0,2,0))
	var hum := AudioStreamPlayer3D.new()
	var sound := preload("res://resources/birmingham/mill.wav").duplicate() as AudioStreamWAV
	sound.loop_mode = AudioStreamWAV.LOOP_FORWARD
	sound.loop_end = sound.get_length()*sound.mix_rate
	hum.stream = sound
	hum.position = Vector3(150,6,-36)
	hum.unit_size = 22
	hum.max_distance = 122
	add_child(hum)
	hum.play()

func _town() -> void:
	for block in [[110,38],[176,44],[226,22]]:
		var x: float = block[0]
		var width: float = block[1]
		for row in [[13,PI],[33,0],[54,PI],[78,0]]:
			var z: float = row[0]
			var shop := ""
			if z==13:
				shop = {110:"ТРАКТИРЪ   «ЯКОРЬ»",176:"ХЛѢБНАЯ   ЛАВКА",226:"АПТЕКА"}[int(x)]
			if z==54 and x==176:
				shop = "ПРАЧЕЧНАЯ"
			var half := width*.5-1.6
			for s in [-1,1]:
				_range(x+s*(half*.5+1.6),z,half,10,rng.randi_range(2,3),row[1],false,shop if s==1 else "")
		for z in [23,66]:
			_site(x-7,z)
			for s in [-1,1]:
				_piece("boards",Vector3(0,1.52,s*3.6),Vector3(.1,3.38,.1))
			_piece("steel",Vector3(0,3,0),Vector3(.025,.025,7.3))
			for j in 5:
				_piece("lime" if j%2 else "slate",Vector3(0,2.52,-2.5+j*1.16),Vector3(.04,1,.92),false,Vector3(0,0,.13),"box",60)
			_crates(x+8,z)
	_range(73,24,29,11,2,PI/2,true,"СКЛАДЪ")
	_range(73,66,33,12,2,PI/2,true)
	_range(143,79,18,10,2,PI,false,"НОЧЛЕЖНЫЙ ДОМЪ")


func _crates(x: float,z: float) -> void:
	_site(x,z)
	for p: Vector3 in [Vector3(-.6,.47,0),Vector3(.6,.47,0),Vector3(0,1.45,0)]:
		_piece("boards",p,Vector3(1.13,.97,1),true)
		for s in [-1,1]:
			_piece("iron",p+Vector3(.4*s,0,0),Vector3(.07,1.01,1.04))
			_piece("boards",p+Vector3(0,0,.53*s),Vector3(1.32,.11,.08),false,Vector3(0,0,.68))
	for i in 3:
		var pos := Vector3(1.7,.53,i*.81)
		_piece("boards",pos,Vector3(.77,1.12,.77),true,Vector3.ZERO,"tube")
		for y in [-.42,0,.42]:
			_piece("steel",pos+Vector3.UP*y,Vector3(.81,.08,.81),false,Vector3.ZERO,"tube",65)


func _cart(x: float,z: float) -> void:
	_site(x,z)
	_piece("boards",Vector3(0,.8,0),Vector3(1.55,.18,2.8),true)
	for s in [-1,1]:
		_piece("boards",Vector3(.73*s,1.1,0),Vector3(.1,.57,2.8))
		_piece("boards",Vector3(.57*s,.82,-2),Vector3(.08,.09,3.6))
		for t in [-1,1]:
			var hub := Vector3(s*.86,.52,t*.93)
			_piece("steel",hub,Vector3.ONE,false,Vector3(0,0,PI/2),"wheel")
			for j in 6:
				_piece("boards",hub,Vector3(.06,.97,.05),false,Vector3(j*PI/6,0,0),"box",60)
		for j in 4:
			_piece("lime",Vector3(s*.31,1.1,j*.62-1),Vector3(.6,.5,.75),false,Vector3.ZERO,"sack")
	var horse := Horse.new()
	horse.harnessed = true
	horse.position = _point(x,z-3)
	add_child(horse)
	var hit := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(.82,1.65,2.4)
	hit.shape = box
	hit.position = horse.position+Vector3.UP*.8
	solid.add_child(hit)


func _furnish() -> void:
	_market()
	for p in [Vector2(95,-31),Vector2(113,-48),Vector2(163,-37),Vector2(200,-29),Vector2(228,-54),Vector2(77,47),Vector2(201,68),Vector2(134,20)]:
		_crates(p.x,p.y)
	for p in [Vector2(134,-38),Vector2(81,35),Vector2(196,-48)]:
		_cart(p.x,p.y)
	for x in [79,93,160]:
		_site(x,-38)
		_piece("coal",Vector3.ZERO,Vector3(9,5,7),false,Vector3.ZERO,"sack")
		var mound := CollisionShape3D.new()
		var hull := ConvexPolygonShape3D.new()
		var points := PackedVector3Array()
		for point in shapes.sack.get_faces():
			points.append(point*Vector3(9,5,7))
		hull.points = points
		mound.shape = hull
		mound.transform = frame
		solid.add_child(mound)
		for i in 45:
			var offset := Vector3(rng.randf_range(-4,4),0,rng.randf_range(-3,3))
			offset.y = 2.4*sqrt(maxf(0,1-pow(offset.x/4.5,2)-pow(offset.z/3.5,2)))
			_piece("coal",offset,Vector3.ONE*rng.randf_range(.24,.83),false,offset,"box",72)
	for x in [75,96,122,153,182,201,223]:
		for z in [-6.4,6.4,39,48]:
			var lamp := LAMP.instantiate() as Node3D
			lamp.position = _point(x,z)+Vector3.UP*(.1 if absf(z)<7 else 0)
			add_child(lamp)
	for x in [136,150,206]:
		for z in [18,37,53]:
			var bench := BENCH.instantiate() as Node3D
			bench.position = _point(x,z)
			add_child(bench)


func _market() -> void:
	for x in [133,154]:
		for z in [32,53]:
			_site(x,z,PI if z>40 else 0)
			_piece("boards",Vector3(0,.39,0),Vector3(4.5,1.03,1.56),true)
			for side in [-1,1]:
				_piece("boards",Vector3(2.12*side,1.28,0),Vector3(.14,2.85,.14))
				_piece("boards",Vector3(2.12*side,2.63,0),Vector3(.13,.14,3.2))
			for i in 12:
				var cloth := "lime" if i%2 else "green"
				_piece(cloth,Vector3((i-5.5)*.43,2.77,0),Vector3(.43,.06,3.28),false,Vector3(.13,0,0))
				_piece(cloth,Vector3((i-5.5)*.43,2.47,1.6),Vector3(.43,.26,.06))
			for i in 16:
				var bundle := Vector3((i%8-3.5)*.52,1.09,.34 if i<8 else -.34)
				_piece("boards" if z>40 else "lime",bundle,Vector3(.45,.37,.69),false,Vector3.ZERO,"sack",64)
	for x in [100,166,190]:
		_site(x,38.42)
		for row in 4:
			for j in 4-row:
				var log_pos := Vector3((j-(3-row)*.5)*.24,.105+row*.2,.48)
				_piece("boards",log_pos,Vector3(.23,1,.23),false,Vector3(PI/2,0,0),"tube",65)
		_piece("boards",Vector3(1,.93,0),Vector3(.12,2.1,.12),true)
		_sign("НАЁМЪ",Vector3(1,1.62,.1),.92)


func _smoke(at: Vector3, steam: bool) -> void:
	var plume := CPUParticles3D.new()
	plume.position = frame*at
	plume.amount = 22 if steam else 64
	plume.lifetime = 3 if steam else 11
	plume.preprocess = plume.lifetime
	plume.direction = Vector3.UP
	plume.initial_velocity_min = 1.6
	plume.initial_velocity_max = 2.7
	plume.gravity = Vector3(.65,.06,.22)
	plume.scale_amount_min = .7 if steam else 6.0
	plume.scale_amount_max = 1.8 if steam else 10
	plume.scale_amount_curve = Curve.new()
	plume.scale_amount_curve.add_point(Vector2(0,.5))
	plume.scale_amount_curve.add_point(Vector2(1,1))
	var color := Color("dddcd2") if steam else Color("383636")
	plume.color_ramp = Gradient.new()
	plume.color_ramp.colors = PackedColorArray([Color(color,.89),Color(color,.49),Color(color,0)])
	plume.color_ramp.offsets = PackedFloat32Array([0,.42,1])
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var puff := GradientTexture2D.new()
	puff.fill = GradientTexture2D.FILL_RADIAL
	puff.fill_from = Vector2(.5,.5)
	puff.fill_to = Vector2(1,.5)
	puff.gradient = Gradient.new()
	puff.gradient.colors = PackedColorArray([Color.WHITE,Color(1,1,1,0)])
	mat.albedo_texture = puff
	plume.mesh = QuadMesh.new()
	plume.mesh.material = mat
	plume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(plume)


func _life() -> void:
	var paths := [[91,5,130,5],[158,5,196,5],[87,-5,135,-5],[147,-5,203,-5],
		[145,-11,145,-56],[91,-42,131,-42],[151,-44,194,-44],[208,-39,208,-9],
		[85,12,85,79],[141,10,141,69],[91,41,194,41],[204,47,105,47],[209,73,209,8]]
	for i in paths.size():
		var ends: Array = paths[i]
		var path := Path3D.new()
		path.curve = Curve3D.new()
		path.curve.add_point(_point(ends[0],ends[1]))
		path.curve.add_point(_point(ends[2],ends[3]))
		add_child(path)
		var citizen := CITIZEN.instantiate()
		citizen.route = path
		citizen.position = path.curve.get_point_position(0)+Vector3.UP*.15
		citizen.outfit = Outfit.WORKER if i<8 else [Outfit.VENDOR,Outfit.ELDER,Outfit.TOWNSWOMAN,Outfit.CLERK,Outfit.OVERCOAT][i-8]
		citizen.variation_seed = 851+i
		citizen.wait_time = .35 + (i%4)*.26
		citizen.activity_radius = 86
		citizen.crowd_lod = true
		add_child(citizen)
