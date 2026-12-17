extends RefCounted

## P. Egorov's late-18th-century church, with Ropet's 1886 vestibule
## and sacristy. See docs/petersburg1899/nativity-parish.md.
## The dimensions are compressed but the east/west order of the masses
## follows the historical description, not the current reconstruction.
const Historic := preload("res://scripts/world/capital1899/historic_architecture.gd")


static func build(city: Node3D, pose: Array, fence: Array) -> void:
	city._site(pose[0],pose[1],pose[2])
	var yard: Transform3D = city.frame
	var turn := Historic.new(city)
	city.shapes.parish_dome = turn._turned([
		[.5,0],[.5,.04],[.484,.20],[.437,.40],[.367,.61],
		[.28,.77],[.187,.91],[.079,.98],[.005,1.]],40)
	city.shapes.parish_spire = turn._turned([
		[.37,0],[.37,.11],[.31,.16],[.27,.28],[.28,.38],
		[.167,.50],[.107,.61],[.06,.87],[.009,1.]],18)
	_shell(city,Vector3.ZERO,Vector3(10.6,7.88,21.22))
	_shell(city,Vector3(0,0,-3.84),Vector3(16.75,7.77,6.54))
	city._piece("zinc",Vector3(0,7.91,-.76),Vector3(10.79,1.75,20.0),false,
		Vector3.ZERO,"gable",348)
	city._piece("zinc",Vector3(0,7.83,-3.84),Vector3(6.76,1.37,16.91),false,
		Vector3(0,PI*.5,0),"gable",348)
	for side in [-1,1]:
		# Side entrances are shorter and carry a separate triangular hood.
		var yaw: float = side*PI*.5
		city.frame = yard.translated_local(Vector3(side*8.375,0,-3.84)).rotated_local(Vector3.UP,yaw)
		_door(city,0,.08,0,1.64,2.77)
		city._piece("trim",Vector3(0,3.30,.16),Vector3(2.42,.51,.47),false,Vector3.ZERO,"gable",174)
		city._piece("stone",Vector3(0,.068,.40),Vector3(2.04,.136,.86),true)
		city.front_doors.append(city.frame)
		for p in [-2.27,2.27]:
			_glazing(city,Vector3(p,4.95,.004),.82,1.89)
		city.frame = yard.rotated_local(Vector3.UP,yaw)
		for z in [-9.36,-7.47,.72,3.02,5.75]:
			var x: float = -z*side
			_glazing(city,Vector3(x,4.58,5.30),1.04,2.13)
		city.frame = yard
		_belfry(city,Vector3(side*5.64,0,8.48))
	_porch(city)
	_sacristy(city)
	_dome(city,Vector3(0,10.15,-3.32),7.37,2.03,4.58,2.58,true)
	for pt in [Vector3(-7.62,0,13.07),Vector3(7.84,0,12.88),Vector3(-7.81,0,-9.85),Vector3(7.72,0,-9.96)]:
		city._piece("far_bark",pt+Vector3.UP*2.35,Vector3(.28,4.7,.28),false,Vector3.ZERO,"tube",130)
		city._piece("leaves",pt+Vector3.UP*2.4,Vector3(.66,.76,.66),false,Vector3.ZERO,"birch",182)
		city._piece("lawn",pt+Vector3.UP*.021,Vector3(1.75,.072,1.75))
	_fence(city,fence)
	city.frame = Transform3D.IDENTITY


static func _shell(city: Node3D, at: Vector3, size: Vector3) -> void:
	var plan := Vector3(size.x,1,size.z)
	city.footprints.append(city.frame.translated_local(at).scaled_local(plan))
	city._piece("cream",at+Vector3.UP*(size.y*.5),size,true,Vector3.ZERO,"box",360)
	city._piece("stone",at+Vector3.UP*.32,Vector3(size.x+.18,.69,size.z+.15))
	for band in [3.16,size.y-.36,size.y-.08]:
		city._piece("trim",at+Vector3.UP*band,Vector3(size.x+.23,.15,size.z+.22),false,
			Vector3.ZERO,"box",310)


static func _door(city: Node3D, x: float, base: float, z: float, w: float, h: float) -> void:
	city._piece("trim",Vector3(x,base+h*.5,z+.02),Vector3(w+.24,h+.17,.20))
	city._piece("boards",Vector3(x,base+h*.5,z+.135),Vector3(w,h,.115))
	for side in [-1,1]:
		for y in [.37,.73]:
			city._piece("green",Vector3(x+side*w*.256,base+h*y,z+.206),
				Vector3(w*.39,h*.25,.055),false,Vector3.ZERO,"box",122)
		city._piece("iron",Vector3(x+side*.12,base+h*.44,z+.247),
			Vector3(.067,.10,.063),false,Vector3.ZERO,"box",71)


static func _glazing(city: Node3D, at: Vector3, w: float, h: float) -> void:
	city._piece("trim",at+Vector3(0,0,.052),Vector3(w+.17,h+.21,.13),false,
		Vector3.ZERO,"box",148)
	city._piece("panes",at+Vector3(0,0,.132),Vector3(w,h,.068),false,Vector3.ZERO,"box",185)
	city._piece("boards",at+Vector3(0,0,.176),Vector3(.056,h,.028),false,
		Vector3.ZERO,"box",107)
	for step in [-.24,0.,.24]:
		city._piece("boards",at+Vector3(0,h*step,.176),Vector3(w,.044,.035),false,
			Vector3.ZERO,"box",110)


static func _porch(city: Node3D) -> void:
	# The architrave shelter encloses the 1886 masonry vestibule; the
	# photographic frontal order has four columns and three entrances.
	city.footprints.append(city.frame.translated_local(Vector3(0,0,11.06)).scaled_local(Vector3(8.9,1,1.22)))
	city._piece("cream",Vector3(0,3.52,11.06),Vector3(8.9,7.04,1.22),true)
	for i in 4:
		var y := (i+1)*.117*.5
		city._piece("flags",Vector3(0,y,13.07-i*.225),Vector3(9.30,(i+1)*.117,2.58-i*.45),true)
	for i in 4:
		var x := (i-1.5)*2.12
		city._piece("trim",Vector3(x,.46,12.38),Vector3(.70,.19,.68))
		city._piece("trim",Vector3(x,.545,12.38),Vector3(.77,.91,.77),false,
			Vector3.ZERO,"kazan_shaft",212)
		for s in [-1,1]:
			city._piece("trim",Vector3(x+s*.205,5.89,12.73),Vector3(.18,.18,.1),false,
				Vector3(PI*.5,0,0),"tube",130)
		city._piece("trim",Vector3(x,6.02,12.38),Vector3(.68,.175,.73))
		var col := CollisionShape3D.new()
		var shaft := CylinderShape3D.new()
		shaft.radius = .21
		shaft.height = 5.42
		col.shape = shaft
		col.transform = city.frame.translated_local(Vector3(x,3.25,12.38))
		city.solid.add_child(col)
	city._piece("trim",Vector3(0,6.26,12.02),Vector3(9.45,.36,2.74),false,
		Vector3.ZERO,"box",295)
	city._piece("cream",Vector3(0,6.45,12.02),Vector3(9.39,1.52,2.63),false,
		Vector3.ZERO,"gable",355)
	for side in [-1,1]:
		city._piece("trim",Vector3(side*2.40,7.24,13.41),Vector3(5.04,.14,.24),false,
			Vector3(0,0,-.309*side),"box",254)
	for x in [-2.12,0.,2.12]:
		_door(city,x,.47,11.69,1.27 if x!=0 else 1.65,2.68 if x!=0 else 2.92)
		city._piece("trim",Vector3(x,3.65,11.9),Vector3(1.76,.39,.33),false,
			Vector3.ZERO,"gable",188)
	_glazing(city,Vector3(0,4.58,11.69),1.21,.93)


static func _belfry(city: Node3D, at: Vector3) -> void:
	var saved: Transform3D = city.frame
	city.frame = saved.translated_local(at)
	_shell(city,Vector3.ZERO,Vector3(4.44,7.79,4.20))
	_glazing(city,Vector3(0,4.76,2.11),1.13,1.94)
	for x in [-1.56,1.56]:
		for z in [-1.49,1.49]:
			city._piece("cream",Vector3(x,9.47,z),Vector3(1.07,3.46,1.03))
	for face in 4:
		var basis := Basis(Vector3.UP,float(face)*PI*.5)
		for i in 12:
			var a := PI/12.*(i+.5)
			city._piece("trim",basis*Vector3(cos(a)*1.30,9.39+sin(a)*1.36,2.06),
				Vector3(.34,.32,.61),false,Vector3(0,float(face)*PI*.5,PI*.5-a),"box",177)
		city._piece("cream",basis*Vector3(0,10.99,1.81),Vector3(3.84,.77,.71))
	city._piece("trim",Vector3.UP*11.38,Vector3(4.66,.25,4.45),false,Vector3.ZERO,"box",311)
	city._piece("boards",Vector3.UP*10.36,Vector3(2.87,.18,.19))
	city._piece("iron",Vector3.UP*9.52,Vector3(.95,1.41,.94),false,Vector3.ZERO,"parish_spire",144)
	city._piece("iron",Vector3.UP*9.61,Vector3(1.04,.13,1.04),false,Vector3.ZERO,"tube",144)
	_dome(city,Vector3.UP*11.51,3.98,.17,2.86,2.11,false)
	city.frame = saved


static func _dome(city: Node3D, at: Vector3, width: float, drum: float, rise: float,
		spire: float, main: bool) -> void:
	city._piece("cream",at+Vector3.UP*(drum*.5),Vector3(width,drum,width),
		false,Vector3.ZERO,"tube",352)
	city._piece("trim",at+Vector3.UP*drum,Vector3(width+.18,.22,width+.18),
		false,Vector3.ZERO,"tube",352)
	if main:
		var saved: Transform3D = city.frame
		for i in 4:
			city.frame = saved.translated_local(at).rotated_local(Vector3.UP,PI*.5*i)
			_glazing(city,Vector3(0,.92,width*.5-.064),.68,1.06)
		city.frame = saved
	city._piece("zinc",at+Vector3.UP*(drum+.10),Vector3(width,rise,width),
		false,Vector3.ZERO,"parish_dome",370)
	var crest := at+Vector3.UP*(drum+rise)
	city._piece("cream",crest+Vector3.UP*.24,Vector3(width*.24,.65,width*.24),
		false,Vector3.ZERO,"tube",335)
	city._piece("zinc",crest+Vector3.UP*.50,Vector3(width*.24,spire,width*.24),
		false,Vector3.ZERO,"parish_spire",360)
	var needle := crest+Vector3.UP*(.60+spire)
	city._piece("gold",needle,Vector3.ONE*.20,false,Vector3.ZERO,"sack",280)
	city._piece("gold",needle+Vector3.UP*.44,Vector3(.075,.91,.075),false,Vector3.ZERO,"box",340)
	city._piece("gold",needle+Vector3.UP*.61,Vector3(.55,.073,.08),false,Vector3.ZERO,"box",330)
	city._piece("gold",needle+Vector3.UP*.30,Vector3(.32,.058,.068),false,Vector3(0,0,-.26),"box",260)


static func _sacristy(city: Node3D) -> void:
	# Closed half-round eastern room; 18 short walls preserve its bowed
	# silhouette and use physical boxes along the curve, not a blocking cube.
	var saved: Transform3D = city.frame
	for i in 17:
		var a := PI*(i+.5)/17.
		var mid := Vector3(3.30*cos(a),0,-10.51-2.86*sin(a))
		var tangent := Vector3(-3.30*sin(a),0,-2.86*cos(a))
		city.frame = saved.translated_local(mid).rotated_local(Vector3.UP,-atan2(tangent.z,tangent.x))
		city._piece("cream",Vector3.UP*2.15,Vector3(.67,4.3,.28),true)
		city._piece("stone",Vector3.UP*.24,Vector3(.70,.48,.34))
		city._piece("trim",Vector3.UP*4.25,Vector3(.68,.21,.37))
		if i in [3,8,13]:
			_glazing(city,Vector3(0,2.62,.165),.49,1.05)
	city.frame = saved
	city._piece("zinc",Vector3(0,4.19,-10.45),Vector3(6.86,1.16,6.10),false,
		Vector3.ZERO,"parish_dome",272)


static func _fence(city: Node3D, sections: Array) -> void:
	for section in sections:
		var a := Vector3(section[0][0],0,section[0][1])
		var b := Vector3(section[1][0],0,section[1][1])
		var span := a.distance_to(b)
		var heading := a.direction_to(b)
		city.frame = Transform3D(Basis(Vector3(heading.x,0,heading.z),Vector3.UP,heading.cross(Vector3.UP)),(a+b)*.5)
		city._piece("stone",Vector3.UP*.115,Vector3(span,.23,.26),true)
		# Match the collision panel to the actual iron fence and leave the
		# two omitted gate spans entirely clear at foot height.
		var barrier := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(span,1.07,.072)
		barrier.shape = shape
		barrier.transform = city.frame.translated_local(Vector3.UP*.68)
		city.solid.add_child(barrier)
		for y in [.34,1.07]:
			city._piece("iron",Vector3.UP*y,Vector3(span,.052,.054),false,
				Vector3.ZERO,"box",140)
		var count := ceili(span*5.35)
		for i in count:
			var x := (float(i)+.5)*span/count-span*.5
			city._piece("iron",Vector3(x,.74,0),Vector3(.039,1.10,.049),false,
				Vector3.ZERO,"box",131)
		for x in [-span*.5,span*.5]:
			city._piece("stone",Vector3(x,.67,0),Vector3(.33,1.34,.32),true)
