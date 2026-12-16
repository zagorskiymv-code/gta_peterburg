extends RefCounted

## Compressed forms, using the capital's palette, collisions and MultiMesh cells.
## The bridge slab itself belongs to the terrain. No second, raised collider.
var city


func _init(host) -> void:
	city = host


func build() -> void:
	for link in city.survey.timber_spans:
		_crossing(link)
	_vatny()
	_trinity_square()
	_quay_landmarks()
	city.frame = Transform3D.IDENTITY


func _crossing(link: Array) -> void:
	var a := Vector3(link[0],0,link[1])
	var b := Vector3(link[2],0,link[3])
	var w: float = link[4]
	var length := a.distance_to(b)
	var pontoon := bool(link[5])
	city.frame = Transform3D(Basis.looking_at(b-a),(a+b)*.5)
	city._piece("boards",Vector3.DOWN*.20,Vector3(w,.4,length+.1),false,Vector3.ZERO,"box",310)
	var bays := maxi(2,roundi(length/(9.5 if pontoon else 7.5)))
	for i in range(1,bays):
		var z := length*(float(i)/bays-.5)
		if pontoon:
			# Broad flat-bottomed barges transverse to the traffic axis.
			city._piece("boards",Vector3(0,-1.7,z),Vector3(w+3.1,2.7,2.9),false)
			for side in [-1,1]:
				city._piece("boards",Vector3(side*(w*.5+1.53),-1.6,z),Vector3(.32,2.42,2.91),false,Vector3(0,0,-.35*side))
		else:
			city._piece("boards",Vector3(0,-.52,z),Vector3(w+.46,.43,.48),false)
			for side in [-1,1]:
				city._piece("boards",Vector3(side*(w*.5-.25),-1.96,z),Vector3(.44,3.55,.44),false,Vector3.ZERO,"tube",220)
				city._piece("boards",Vector3(side*(w*.5-1.04),-1.41,z),Vector3(.24,2.18,.24),false,Vector3(0,0,-PI*.25*side),"box",130)


func _vatny() -> void:
	for lot in city.survey.vatny_works:
		city._house(lot,"brick",city.Facade.MONUMENT)
		city._site(lot[0],lot[1],lot[4])
		# Low industrial roof ridge, vents and a masonry stack.
		for u in [-.3,0.,.15]:
			city._piece("slate",Vector3(lot[2]*u,7.36,0),Vector3(2,.76,1.3))
		city._piece("brick",Vector3(lot[2]*.4,10,0),Vector3(1.05,7,1.05),false,Vector3.ZERO,"tube",260)
		city._piece("burnt",Vector3(lot[2]*.4,13.43,0),Vector3(1.24,.42,1.24),false,Vector3.ZERO,"tube",260)


func _pavilion(lot: Array, wall: String, height: float) -> void:
	var w: float = lot[2]
	var d: float = lot[3]
	city._site(lot[0],lot[1],lot[4])
	var pose: Transform3D = city.frame
	city.footprints.append(pose.scaled_local(Vector3(w,1,d)))
	city._piece(wall,Vector3.UP*(height*.5-.05),Vector3(w,height+.1,d),true,Vector3.ZERO,"box",260)
	city._piece("stone",Vector3.UP*.24,Vector3(w+.24,.55,d+.24))
	city._piece("trim",Vector3.UP*(height-.15),Vector3(w+.33,.28,d+.33))
	for side in [-1,1]:
		city._piece("slate",Vector3(0,height+d*.084,side*d*.25),Vector3(w+.54,.21,d*.57),false,Vector3(side*.31,0,0),"box",250)
		for index in [-2,-1,1,2]:
			var x: float = w*index*.194
			city._piece("trim",Vector3(x,1.81,side*(d*.5+.03)),Vector3(1.38,1.99,.16))
			city._piece("panes",Vector3(x,1.81,side*(d*.5+.09)),Vector3(1.12,1.76,.11))
			city._piece("boards",Vector3(x,1.81,side*(d*.5+.17)),Vector3(.07,1.77,.05))


func _trinity_square() -> void:
	var church: Array = city.survey.trinity[0]
	_pavilion(church,"chalk",4.35)
	# Wooden Holy Trinity church with a western belfry and central cupola.
	city._piece("boards",Vector3(0,1.43,3.7),Vector3(1.87,2.88,.18))
	city.front_doors.append(city.frame.translated_local(Vector3(0,0,3.7)))
	city._piece("chalk",Vector3(1.7,5.25,0),Vector3(5,3.15,5),false,Vector3.ZERO,"tube",260)
	city._piece("copper",Vector3(1.7,6.65,0),Vector3.ONE*.53,false,Vector3.ZERO,"kazan_dome",280)
	city._piece("gold",Vector3(1.7,10.36,0),Vector3(.11,1.5,.11))
	city._piece("gold",Vector3(1.7,10.64,0),Vector3(.82,.11,.11))
	for x in [-5.7,-3.3]:
		for z in [-1.25,1.25]:
			city._piece("cream",Vector3(x,7,z),Vector3(.57,5.9,.57))
	for h in [5,9.7]:
		city._piece("trim",Vector3(-4.5,h,0),Vector3(3.6,.41,3.6))
	city._piece("copper",Vector3(-4.5,9.74,0),Vector3.ONE*.35,false,Vector3.ZERO,"kazan_dome",280)
	city._piece("gold",Vector3(-4.5,12.51,0),Vector3(.1,1.3,.1))
	city._piece("gold",Vector3(-4.5,12.73,0),Vector3(.75,.1,.1))

	# In 1899 the cabin was already covered by the brick gallery (1844)
	# and the two porches (1889), not an exposed log cabin on the river.
	var cabin: Array = city.survey.trinity[1]
	_pavilion(cabin,"brick",3.3)
	for side in [-1,1]:
		city.footprints.append(city.frame.translated_local(Vector3(0,0,side*3.1)).scaled_local(Vector3(2.2,1,1.35)))
		city._piece("brick",Vector3(0,1.57,side*3.1),Vector3(2.2,3.18,1.35),true)
		city._piece("boards",Vector3(0,1.28,side*3.8),Vector3(1.36,2.53,.1))
		city._piece("slate",Vector3(0,3.21,side*3.12),Vector3(2.47,.2,1.71))
	city.front_doors.append(city.frame.translated_local(Vector3(0,0,3.8)))


func _quay_landmarks() -> void:
	# Leave the Academy's five OSM courtyard holes open, including its
	# circular court. The drum sits over the river-facing entrance only.
	var sites: Dictionary = city.AddressBook.data.sites
	var academy: Array = sites["165182"].center
	city._site(academy[0],academy[1],atan(16./23.))
	city._piece("cream",Vector3(0,10.95,6.27),Vector3(3.8,1.74,3.1),false,Vector3.ZERO,"tube",280)
	city._piece("slate",Vector3(0,11.67,6.27),Vector3(.41,.34,.33),false,Vector3.ZERO,"kazan_dome",280)
	# The former port customs house is on the Malaya Neva, behind
	# the northern exchange warehouse, not by the university steps.
	var customs: Array = sites["28566721"].center
	city._site(customs[0],customs[1],-atan(16./33.))
	city._piece("ochre",Vector3.UP*11.05,Vector3(3.67,2.2,3.67),false,Vector3.ZERO,"tube",280)
	city._piece("trim",Vector3.UP*12.23,Vector3(4,.3,4),false,Vector3.ZERO,"tube",280)
	city._piece("copper",Vector3.UP*12.38,Vector3.ONE*.39,false,Vector3.ZERO,"kazan_dome",280)
