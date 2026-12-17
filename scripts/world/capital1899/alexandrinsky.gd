extends RefCounted

## Karl Schmidt's 1897–99 Alexandrinsky shelter. Three separately roofed
## wings around a carriage forecourt, approached from 14th Line.
const Finish := preload("res://scripts/world/district_surfaces.gd")
const Buff := "alex_buff"
const Red := "alex_red"
const Body := 10.28
const Sides := [[0, 1, 2, 3], [0, 2, 3], [0, 1, 2]]


static func build(city, parts: Array) -> void:
	city.finishes[Buff] = Finish.brick(Color("ba8e53"))
	city.finishes[Red] = Finish.brick(Color("89432f"))
	for i in parts.size():
		var wing: Array = parts[i]
		var w: float = wing[2]
		var d: float = wing[3]
		city._register_lot(wing[0], wing[1], w, d, wing[4])
		var pose: Transform3D = city.frame
		_piece(city, Buff, Vector3.UP*5.03, Vector3(w,10.48,d), true)
		city._piece("slate", Vector3.UP*Body, Vector3(w+.20,1.42,d+.22),
				false, Vector3.ZERO, "island_hip", 320)
		for edge in Sides[i]:
			city.frame = pose.rotated_local(Vector3.UP, edge*PI*.5)
			var width := w if edge%2 == 0 else d
			if i==0 and edge==0:
				width -= float(parts[1][3])+float(parts[2][3])
			var face := (d if edge%2 == 0 else w)*.5
			_facade(city, width, face, i==0 and edge==0, i!=0 and edge==2)
			if i==1 and edge==0:
				for x in [-7.8, 0.0, 7.8]:
					_gable(city, x, face, 3.9 if x!=0 else 4.6)
			elif i==0 and edge==1:
				_gable(city, 0., face, 4.12)
			elif i==2 and edge==0:
				_gable(city, -.2, face, 4.4)
	_garden(city)
	city.frame = Transform3D.IDENTITY


static func _piece(city, material: String, p: Vector3, size: Vector3, collide := false,
		roll := 0.0, reach := 138) -> void:
	city._piece(material, p, size, collide, Vector3(0,0,roll), "box", reach)


static func _facade(city, width: float, face: float, portal: bool, service: bool) -> void:
	var pose: Transform3D = city.frame
	# Face brick, with full projecting courses above window heads. The
	# narrow base courses stop at the portal instead of crossing its leaves.
	_piece(city, Red, Vector3(0,1.69,face+.015), Vector3(width,3.39,.075))
	var stone_span := 1.24 if portal else .91 if service else 0.0
	for side in [-1, 1]:
		var remaining := width*.5-stone_span
		_piece(city, "stone", Vector3(side*(width*.5+stone_span)*.5,.30,face+.065),
				Vector3(remaining,.60,.23))
	for y in [3.44, 6.96, 9.43, 9.93]:
		_piece(city, Red, Vector3(0,y,face+.067), Vector3(width+.06,.117,.20))
	_piece(city, Red, Vector3(0,10.08,face+.13), Vector3(width+.2,.23,.36), false, 0, 260)
	for j in maxi(2,floori(width/.47)):
		var x := -.5*width+.25+j*.47
		_piece(city, Red, Vector3(x,9.79,face+.09), Vector3(.21,.32,.24), false, 0, 100)
	var count := maxi(3,roundi(width/2.7))
	if (portal or service) and count%2 == 0:
		count -= 1
	var pitch := width/count
	for j in count:
		var x := (j+.5)*pitch-width*.5
		if portal and absf(x)<2.57:
			continue
		for i in 3:
			if service and absf(x)<.01 and i==0:
				continue
			_window(city,x,1.06+i*3.23,face,minf(1.43,pitch*.61),i==1)
	if portal:
		_entrance(city, face)
	elif service:
		city.front_doors.append(pose.translated_local(Vector3(0,0,face)))
		_piece(city,"boards",Vector3(0,1.17,face+.085),Vector3(1.58,2.34,.16))
		_arch(city,0,2.34,face, .89, .42, "stone", .10)


static func _window(city, x: float, base: float, face: float, width: float, paired: bool) -> void:
	const Tall := 1.61
	_piece(city, "stone", Vector3(x,base-.077,face+.12), Vector3(width+.24,.13,.28))
	_piece(city, "panes", Vector3(x,base+Tall*.5,face+.061), Vector3(width,Tall,.075))
	_piece(city, "boards", Vector3(x,base+Tall*.63,face+.108), Vector3(width,.042,.037))
	if paired:
		_piece(city, Red, Vector3(x,base+Tall*.5,face+.103), Vector3(.145,Tall,.126))
		# Painted dark roundels in the Romanesque spandrel.
		city._piece("boards", Vector3(x,base+Tall+.10,face+.061), Vector3(.24,.09,.24),
				false,Vector3(PI/2,0,0),"tube",95)
	_arch(city,x,base+Tall+.035,face,width*.5+.08,.31 if paired else .20,Red,.09)
	for side in [-1,1]:
		_piece(city, Red if base>3.0 else "stone", Vector3(x+side*(width*.5+.086),base+Tall*.5,face+.081),
				Vector3(.13,Tall+.10,.19))


static func _arch(city, x: float, top: float, face: float, half: float, rise: float,
		material: String, band: float) -> void:
	# Two shallow curves meeting at a pointed crown, never drawn across
	# the opening. The same segmented profile works for brick and cut stone.
	for side in [-1, 1]:
		for i in 5:
			var a := i/5.0
			var b := (i+1)/5.0
			var p := Vector2(x+side*half*(1-a),top+rise*a*(1.58-.58*a))
			var q := Vector2(x+side*half*(1-b),top+rise*b*(1.58-.58*b))
			var c := (p+q)*.5
			_piece(city,material,Vector3(c.x,c.y,face+.11),
					Vector3(p.distance_to(q)+band*.37,band,.24),false,(q-p).angle(),105)


static func _entrance(city, face: float) -> void:
	var pose: Transform3D = city.frame
	city.front_doors.append(pose.translated_local(Vector3(0,0,face)))
	_piece(city,Buff,Vector3(0,7.05,face+.17),Vector3(5.2,6.42,.43))
	_piece(city,"boards",Vector3(0,1.44,face+.19),Vector3(2.06,2.89,.16))
	_piece(city,"iron",Vector3(0,1.44,face+.277),Vector3(.048,2.89,.05))
	for order in 3:
		var spread := 1.15 + order*.145
		var forward := face+.22+order*.039
		var spring := 2.74+order*.29
		for side in [-1,1]:
			_piece(city,"trim",Vector3(side*spread,spring*.5,forward+.085),Vector3(.125,spring,.23))
		_arch(city,0,spring,forward,spread,.67,"trim" if order%2==0 else Red,.14)
	_piece(city, "stone", Vector3(0,.026,face+.37), Vector3(2.35,.10,.55), true)
	city._sign("АЛЕКСАНДРИНСКІЙ ПРІЮТЪ",Vector3(0,4.52,face+.42),4.63)
	for x in [-1.65,0,1.65]:
		_window(city,x,5.23,face+.40,1.03,false)
		_window(city,x,7.45,face+.40,1.07,true)
		_gable(city,x,face+.23,1.57)


static func _gable(city, x: float, face: float, width: float) -> void:
	var rise := 1.52 if width>3. else 1.05
	var p := Vector3(x,10.10,face+.085)
	city._piece(Buff,p,Vector3(width,rise,.42),false,Vector3.ZERO,"gable",257)
	for side in [-1,1]:
		var slope: float = -side*atan2(rise,width*.5)
		_piece(city,Red,p+Vector3(side*width*.25,rise*.52,.24),
				Vector3(Vector2(width*.5,rise).length()+.10,.145,.38),false,slope,205)
		_piece(city,Red,p+Vector3(side*(width*.5+.035),.33,.06),Vector3(.25,.91,.52))
		city._piece("stone",p+Vector3(side*(width*.5+.035),.78,.07),
				Vector3(.29,.27,.54),false,Vector3.ZERO,"gable",145)
	_piece(city,"stone",p+Vector3(0,rise+.07,.11),Vector3(.18,.37,.31))


static func _garden(city) -> void:
	var yaw := atan(.4)
	city._site(-550,-501,yaw)
	# Behind the period palisade along Bolshoy, outside the carriage court.
	_piece(city,"iron",Vector3(-118.8,.56,-7.68),Vector3(31.3,.085,.074))
	_piece(city,"iron",Vector3(-118.8,.22,-7.68),Vector3(31.3,.065,.074))
	for i in 102:
		_piece(city,"iron",Vector3(-134.37+i*.308,.38,-7.68),Vector3(.04,.71,.045),false,0,76)
	for i in 7:
		_piece(city,"stone",Vector3(-134.42+i*5.20,.41,-7.68),Vector3(.24,.83,.26),true)
	for x in [-132.25,-125.,-118.,-110.,-104.7]:
		_piece(city,"far_bark",Vector3(x,1.26,-9.07),Vector3(.12,2.54,.12))
		city._piece("leaves",Vector3(x,1.93,-9.07),Vector3(.41,.44,.47),false,Vector3.ZERO,"birch",138)
