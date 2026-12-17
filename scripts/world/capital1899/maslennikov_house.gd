extends RefCounted

## The earlier three-storey version at Slonovaya / 4th Rozhdestvenskaya.
## The archival plan is fitted to the compressed road grid. All pieces
## use the same material/cell batches as the surrounding campaign houses.
const SPRING := 2.04
const RISE := 1.53
const STOREY := 3.14
const EAVE := 10.34
const GAP := 3.84
const THICK := 3.85


static func build(city: Node3D, lot: Array) -> void:
	var w: float = lot[2]
	var d: float = lot[3]
	city._site(lot[0],lot[1],lot[4])
	var base: Transform3D = city.frame
	var front := d*.5
	var side_span := d-2*THICK
	var shoulder := (w-GAP)*.5
	for signum in [-1,1]:
		var x: float = signum*(w+GAP)*.25
		_range(city,Vector3(x,0,front-THICK*.5),shoulder,THICK)
		_range(city,Vector3(signum*(w-THICK)*.5,0,0),THICK,side_span)
	_range(city,Vector3(0,0,-front+THICK*.5),w,THICK)
	_arch(city,front-THICK*.5)
	# The survey drawings show 13 bays on Slonovaya. The six outer
	# bays have restrained relief, with each window face moved with it.
	_facade(city,w,front,13,true)
	city.frame = base.rotated_local(Vector3.UP,PI*.5)
	_facade(city,d,w*.5,10,false)
	city.frame = base.rotated_local(Vector3.UP,-PI*.5)
	_service_face(city,side_span,-w*.5+THICK)
	city.frame = base.rotated_local(Vector3.UP,PI*.5)
	_service_face(city,side_span,-w*.5+THICK)
	city.frame = base
	_service_face(city,w-THICK*2,-front+THICK)
	city.frame = base.rotated_local(Vector3.UP,PI)
	_service_entry(city,-w*.24,-front+THICK)
	city.frame = base
	city.front_doors.append(base.translated_local(Vector3(0,0,front)))
	city.court_floors.append(base.scaled_local(Vector3(w-.2,1,d-.2)))
	city._piece("setts",Vector3(0,-.041,0),Vector3(w-.2,.11,d-.2),true)
	for side in [-1,1]:
		var bench := Vector3(side*(w*.5-THICK-.52),.48,-1.7)
		city._piece("boards",bench,Vector3(.66,.16,1.74),true)
		city._piece("iron",bench-Vector3.UP*.2,Vector3(.53,.44,1.38))
		city._piece("brick",Vector3(side*w*.33,EAVE+1,front-THICK*.54),Vector3(.73,2.1,.68))
	city.frame = Transform3D.IDENTITY


static func _range(city: Node3D, at: Vector3, w: float, d: float) -> void:
	city.footprints.append(city.frame.translated_local(at).scaled_local(Vector3(w,1,d)))
	city._piece("cream",at+Vector3.UP*(EAVE*.5-.05),Vector3(w,EAVE+.12,d),true,Vector3.ZERO,"box",310)
	city._piece("stone",at+Vector3.UP*.31,Vector3(w+.065,.65,d+.075))
	city._piece("trim",at+Vector3.UP*(EAVE-.32),Vector3(w+.26,.25,d+.25))
	city._piece("slate",at+Vector3.UP*(EAVE+.01),Vector3(w+.25,.20,d+.23),false,Vector3.ZERO,"box",310)
	for signum in [-1,1]:
		city._piece("slate",at+Vector3(0,EAVE+.34,d*.25*signum),Vector3(w+.21,.13,d*.55),
			false,Vector3(.30*signum,0,0),"box",250)


static func _arch(city: Node3D, z: float) -> void:
	# Leave the clearance under the arch genuinely hollow. The solid
	# crown is 15 short strips rather than a collision box across it.
	var step := GAP/15.
	var crown := SPRING+RISE+.30
	city._piece("cream",Vector3(0,(EAVE+crown)*.5,z),Vector3(GAP,EAVE-crown,THICK),true,
		Vector3.ZERO,"box",310)
	city._piece("slate",Vector3(0,EAVE+.09,z),Vector3(GAP,.32,THICK+.19))
	for i in 15:
		var x := -GAP*.5+(i+.5)*step
		var t := minf(1.,(absf(x)+step*.5)/(GAP*.5))
		var y := SPRING+RISE*sqrt(1.-t*t)
		city._piece("cream",Vector3(x,(crown+y)*.5,z),Vector3(step,crown-y,THICK),true)
		var a := PI/15.*(i+.5)
		city._piece("trim",Vector3(-cos(a)*GAP*.5,SPRING+sin(a)*RISE,z),
			Vector3(.20,.39,THICK+.19),false,Vector3(0,0,PI*.5-a),"box",124)


static func _facade(city: Node3D, span: float, face: float, bays: int, gateway: bool) -> void:
	var rhythm := span/bays
	for i in bays:
		var x := (i+.5)*rhythm-span*.5
		var end := gateway and (i < 3 or i >= bays-3)
		var z := face+(.09 if end else .018)
		if end:
			city._piece("cream",Vector3(x,EAVE*.5,face+.043),Vector3(rhythm,EAVE-.64,.13))
			# Rustication in the upright between windows, not over glazing.
			for spring in range(5):
				city._piece("trim",Vector3(x-rhythm*.41,.76+spring*.48,z+.05),
					Vector3(.23,.044,.08),false,Vector3.ZERO,"box",100)
		for level in 3:
			if gateway and level == 0 and absf(x)<GAP*.5+rhythm*.25:
				continue
			_window(city,x,1.66+STOREY*level,z,.96 if gateway else 1.08,level!=0)
	for y in [3.69,6.83,9.68]:
		city._piece("trim",Vector3(0,y,face+.095),Vector3(span,.12,.19))
	if gateway:
		for x in [-GAP*.5,GAP*.5]:
			city._piece("trim",Vector3(x,1.03,face+.1),Vector3(.19,2.06,.22))


static func _window(city: Node3D, x: float, y: float, face: float, w: float, crown: bool) -> void:
	city._piece("trim",Vector3(x,y,face+.045),Vector3(w+.19,1.72,.13),false,Vector3.ZERO,"box",145)
	city._piece("panes",Vector3(x,y,face+.11),Vector3(w,1.47,.062),false,Vector3.ZERO,"box",164)
	city._piece("boards",Vector3(x,y,face+.15),Vector3(.044,1.48,.04),false,Vector3.ZERO,"box",83)
	city._piece("boards",Vector3(x,y+.21,face+.15),Vector3(w,.043,.04),false,Vector3.ZERO,"box",83)
	if crown:
		city._piece("trim",Vector3(x,y+.898,face+.10),Vector3(w+.30,.13,.24),false,Vector3.ZERO,"box",117)


static func _service_face(city: Node3D, span: float, face: float) -> void:
	var bays := maxi(2,roundi(span/2.8))
	for i in bays:
		var x := (i+.5)*span/bays-span*.5
		for level in range(1,3):
			_window(city,x,1.65+STOREY*level,face-.025,.93,false)
	_service_entry(city,0,face)


static func _service_entry(city: Node3D, x: float, face: float) -> void:
	city.front_doors.append(city.frame.translated_local(Vector3(x,0,face)))
	city._piece("boards",Vector3(x,1.08,face+.065),Vector3(1.19,2.15,.12))
	city._piece("stone",Vector3(x,.045,face+.20),Vector3(1.34,.11,.44))
