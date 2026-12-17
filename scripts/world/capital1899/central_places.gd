extends RefCounted

## Details carried by the same sector batches as the rest of the capital.
## Frames below refer to OSM shells fitted by modern_sites.py, not to the
## separate metre-scale scene. No lights or per-frame callbacks.
var city


func _init(host) -> void:
	city = host


func build() -> void:
	_hermitage_gallery()
	_museum()
	_duma()
	_construction()
	city.frame = Transform3D.IDENTITY


func _hermitage_gallery() -> void:
	# Enclosed gallery high above the Winter Canal, not a third street deck.
	city._site(-45.2,-625.95)
	city._piece("cream",Vector3.UP*7.8,Vector3(8.7,3.8,2.4),true)
	city._piece("trim",Vector3.UP*9.67,Vector3(8.8,.28,2.69))
	city._piece("slate",Vector3.UP*9.87,Vector3(8.8,.18,2.82))
	for i in 17:
		var x := (i-8)*.5
		var bottom := 5.85-1.76*pow(x/4.25,2)
		city._piece("trim",Vector3(x,(6.+bottom)*.5,0),Vector3(.51,6.-bottom,2.45))
		city._piece("stone",Vector3(x,bottom,0),Vector3(.74,.32,2.53),
				false,Vector3(0,0,-atan(.195*x)))
	for side in [-1,1]:
		for i in range(-2,3):
			var x := i*1.52
			city._piece("trim",Vector3(x,7.88,side*1.22),Vector3(1.13,2.55,.14))
			city._piece("panes",Vector3(x,7.88,side*1.31),Vector3(.92,2.34,.08))
			city._piece("boards",Vector3(x,7.88,side*1.38),Vector3(.057,2.36,.06))
			city._piece("boards",Vector3(x,8.29,side*1.38),Vector3(.94,.06,.06))


func _museum() -> void:
	# Rossi's south portico: eight shafts above the entrance arcade.
	city._site(18.9,-501)
	city._piece("boards",Vector3(0,1.58,-1.47),Vector3(1.84,3.2,.16))
	city._piece("iron",Vector3(0,1.58,-1.36),Vector3(.07,3.2,.07))
	for i in 4:
		city._piece("trim",Vector3((i-1.5)*2.3,1.63,0),Vector3(.66,3.26,.84),true)
	for i in range(-1,2):
		for j in 9:
			var a := (j+.5)*PI/9
			city._piece("trim",Vector3(i*2.3+.89*cos(a),2.27+.79*sin(a),0),
					Vector3(.39,.39,.86),false,Vector3(0,0,a+PI/2))
	city._piece("trim",Vector3(0,3.38,-.88),Vector3(7.8,.56,2.9))
	for i in 8:
		var x := (i-3.5)*.98
		city._piece("trim",Vector3(x,6.51,0),Vector3(.45,5.75,.45),false,Vector3.ZERO,"tube")
		for height in [3.81,9.25]:
			city._piece("chalk",Vector3(x,height,0),Vector3(.68,.35,.68))
	city._piece("cream",Vector3(0,9.79,-.85),Vector3(7.73,.85,2.9))
	city._piece("trim",Vector3(0,10.26,-.85),Vector3(8.09,.24,3.1))
	city._piece("cream",Vector3(0,10.37,-.85),Vector3(8.04,1.36,3),false,Vector3.ZERO,"gable")
	for signum in [-1,1]:
		city._piece("trim",Vector3(signum*2,11.06,.64),Vector3(4.44,.18,.44),
				false,Vector3(0,0,-signum*.33))


func build_gostiny(spacing: float) -> void:
	# Sukhonnaya Line after the 1880s remodelling. The 15 in-game piers
	# bound 14 openings, not 15: the old last arch hung over the street.
	const HALF_BAYS := 7
	var extent := HALF_BAYS*spacing
	var center := spacing*.5 # the four-column front is off the centre line
	for y in [3.23,6.6]:
		city._piece("cream",Vector3(0,y,12.58),Vector3(extent*2+.91,.34,4.62))
		city._piece("trim",Vector3(0,y+.171,14.61),Vector3(extent*2+.96,.13,.56))
	for i in range(-HALF_BAYS,HALF_BAYS+1):
		var x := i*spacing
		city._column(Vector3(x,0,14.4),6.6,.6)
		# Boxed lower piers use exactly the existing 0.6 m collider.
		city._piece("cream",Vector3(x,1.56,14.4),Vector3(.6,3.10,.6))
		for y in [1.97,5.32]:
			city._piece("trim",Vector3(x,y,14.43),Vector3(.75,.18,.77))
		if i < -1 or i > 2:
			city._piece("trim",Vector3(x,7.035,14.4),Vector3(.34,.55,.44))
		if i >= -1 and i <= 2:
			city._piece("trim",Vector3(x,4.93,14.65),Vector3(.46,3.04,.46),
					false,Vector3.ZERO,"tube")
			for y in [3.56,6.29]:
				city._piece("trim",Vector3(x,y,14.6),Vector3(.67,.27,.59))
		if i == HALF_BAYS:
			break
		var u := x+spacing*.5
		if i < -1 or i >= 2:
			city._piece("trim",Vector3(u,7.265,14.4),Vector3(spacing,.105,.25))
			for j in 5:
				city._piece("trim",Vector3(u+(j-2)*spacing/5.,6.996,14.4),
						Vector3(.11,.47,.12),false,Vector3.ZERO,"box",110)
		for spring in [1.97,5.32]:
			city._piece("cream",Vector3(u,spring,14.4),Vector3(spacing-.37,1.12,.55),
					false,Vector3.ZERO,"nevsky_arch")
			city._piece("trim",Vector3(u,spring+1.045,14.72),Vector3(.28,.29,.17))
		city._piece("iron",Vector3(u,4.04,14.41),Vector3(spacing,.085,.12))
		for j in 7:
			var rail_x := u+(j-3)*(spacing-.59)/7.
			city._piece("iron",Vector3(rail_x,3.715,14.41),Vector3(.045,.65,.063),
					false,Vector3.ZERO,"box",110)
	# Set the inscription into the centre frieze, below the sculpted crown;
	# do not use the post-war triangular pediment or obstruct the gallery.
	var span := 3.*spacing+.66
	city._piece("cream",Vector3(center,7.21,13.43),Vector3(span,1.1,2.77))
	city._sign("ГОСТИНЫЙ ДВОРЪ",Vector3(center,7.21,14.9),span-.17)
	city._piece("trim",Vector3(center,7.79,13.49),Vector3(span+.23,.19,2.79))
	city._piece("slate",Vector3(center,7.84,12.65),Vector3(.452,.309,.427),
			false,Vector3.ZERO,"kazan_dome")
	city._piece("iron",Vector3(center,9.78,12.65),Vector3(.092,.68,.092))
	city._piece("trim",Vector3(center,9.69,12.65),Vector3.ONE*.293,false,Vector3.ZERO,"sack")
	city._piece("cream",Vector3(center,7.86,14.46),Vector3(span,1.72,.59),
			false,Vector3.ZERO,"baroque_attic")
	city._piece("trim",Vector3(center,8.76,14.76),Vector3(1.33,1.43,.27),
			false,Vector3.ZERO,"sack")
	city._piece("ochre",Vector3(center,8.76,14.84),Vector3(.99,1.11,.16),
			false,Vector3.ZERO,"sack")
	for side in [-1,1]:
		var x: float = center+side*(span*.45)
		city._piece("trim",Vector3(x,8.11,14.43),Vector3(.68,.53,.73))
		city._piece("trim",Vector3(x,8.36,14.44),Vector3.ONE*.77,
				false,Vector3(0,-side*.33,0),"statue")


func _duma_corner() -> void:
	# Two short edges address Nevsky. The shared wall builder skips all
	# openings below 2.8 m, and fits just one axis on the long Duma face.
	# Follow the fitted OSM corner, including its splayed return, without
	# touching that shared metre-scale builder or moving any walls.
	var site: Dictionary = city.AddressBook.data.sites["16774540"]
	var shape := preload("res://scripts/world/isaac1899/frontages.gd").points(site.walls[0])
	var height := 3.2*float(site.levels)+.6
	var step := (height-1.6)/float(site.levels)
	for i in shape.size():
		var a := shape[i-1]
		var b := shape[i]
		var mid := (a+b)*.5
		var edge := b-a
		var width := edge.length()
		var outward := Vector2(edge.y,-edge.x).normalized()
		var north: bool = outward.y<-.9 and mid.y<site.center[1]
		var east := outward.x>.9 and width>5.
		var bevel := outward.x>.5 and outward.y<-.5
		if not (north or east or bevel):
			continue
		city._site(mid.x,mid.y,-edge.angle())
		for level in int(site.levels):
			var y := 1.+step*(level+.5)
			if not east:
				city._piece("trim",Vector3(0,y-step*.5,0),Vector3(width+.08,.19,.4))
			for side in [-1,1]:
				city._piece("trim",Vector3(side*(width*.5-.089),y,-.036),
						Vector3(.136,step-.12,.17))
			if bevel:
				continue
			var offset := width*.32 if east else 0.
			for j in (2 if east else 1):
				var x := offset*(j*2-1)
				var w := .92 if east else .59
				city._piece("trim",Vector3(x,y,-.04),Vector3(w+.16,2.1,.16))
				city._piece("panes",Vector3(x,y,-.14),Vector3(w,1.81,.05))
				city._piece("boards",Vector3(x,y,-.18),Vector3(.046,1.82,.06))
				city._piece("boards",Vector3(x,y+.46,-.18),Vector3(w,.055,.06))
				if level>0:
					city._piece("trim",Vector3(x,y+.46,-.211),
							Vector3(w+.055,.52,.094),false,Vector3.ZERO,"nevsky_arch")


func _duma() -> void:
	_duma_corner()
	# The 1890s view has a belfry above the four dials, then the open
	# signal frame. In particular the watch was not a golden finial.
	city._site(1.81,-422.67)
	var base: Transform3D = city.frame
	var y := 10.1
	for width in [2.4,2.23,2.09,1.99]:
		var height := 1.75 if width != 1.99 else 2.26
		city._piece("rose",Vector3.UP*(y+height*.5),Vector3(width,height,width))
		city._piece("trim",Vector3.UP*(y+height),Vector3(width+.29,.18,width+.29))
		for i in 4:
			city.frame = base.rotated_local(Vector3.UP,i*PI/2)
			if width == 1.99:
				build_clock(y+height*.5,width*.5)
			else:
				for side in [-1,1]:
					var x: float = side*.34
					city._piece("panes",Vector3(x,y+.83,width*.5+.03),Vector3(.44,1.12,.08))
					city._piece("trim",Vector3(x,y+1.16,width*.5+.093),
							Vector3(.5,.28,.09),false,Vector3.ZERO,"nevsky_arch")
				city._piece("trim",Vector3(0,y+.24,width*.5+.07),Vector3(1.31,.1,.2))
				city._piece("trim",Vector3(width*.5-.13,y+.85,width*.5+.01),Vector3(.24,1.67,.16))
		city.frame = base
		y += height
	# Leave light between the corner piers, including from the side.
	for i in 4:
		city.frame = base.rotated_local(Vector3.UP,i*PI/2)
		city._piece("rose",Vector3(.657,y+.82,.657),Vector3(.446,1.64,.446))
		city._piece("rose",Vector3(0,y+1.04,.67),Vector3(.91,.64,.401),
				false,Vector3.ZERO,"nevsky_arch")
	city.frame = base
	city._piece("copper",Vector3.UP*(y+.91),Vector3(.63,.77,.63),false,Vector3.ZERO,"stack")
	city._piece("copper",Vector3.UP*(y+.55),Vector3(.74,.11,.74),false,Vector3.ZERO,"tube")
	city._piece("iron",Vector3.UP*(y+1.46),Vector3(.09,.52,.09))
	y += 1.75
	city._piece("trim",Vector3.UP*y,Vector3(2.14,.24,2.14))
	city._piece("slate",Vector3.UP*(y+.17),Vector3(2.07,.15,2.07))
	for i in 4:
		city.frame = base.rotated_local(Vector3.UP,i*PI/2)
		city._piece("iron",Vector3(.49,y+1.21,.49),Vector3(.074,1.98,.074))
		city._piece("iron",Vector3(0,y+1.34,.49),Vector3(1.05,.065,.07))
		city._piece("iron",Vector3(0,y+.64,.943),Vector3(1.93,.054,.054))
		for j in 5:
			city._piece("iron",Vector3((j-2.5)*.378,y+.43,.943),Vector3(.045,.427,.045))
		for side in [-1,1]:
			city._piece("iron",Vector3(0,y+1.34,.49),Vector3(.044,1.86,.046),
					false,Vector3(0,0,side*.54))
	city.frame = base
	city._piece("iron",Vector3.UP*(y+2.17),Vector3(1.21,.123,1.21))
	city._piece("iron",Vector3.UP*(y+2.71),Vector3(.089,4.99,.089))
	city._piece("iron",Vector3.UP*(y+4.55),Vector3(1.12,.084,.085))


func build_clock(y: float, z: float) -> void:
	city._piece("trim",Vector3(0,y,z+.055),Vector3(1.84,.13,1.84),false,Vector3(PI/2,0,0),"tube")
	city._piece("iron",Vector3(0,y,z+.15),Vector3(1.61,.07,1.61),false,Vector3(PI/2,0,0),"tube")
	for i in 12:
		var angle := i*PI/6
		city._piece("trim",Vector3(.69*sin(angle),y+.69*cos(angle),z+.21),
				Vector3(.063,.15,.042),false,Vector3(0,0,-angle),"box",110)
	city._piece("trim",Vector3(-.2,y+.13,z+.23),Vector3(.082,.57,.046),false,Vector3(0,0,.98))
	city._piece("trim",Vector3(.24,y+.19,z+.26),Vector3(.071,.68,.046),false,Vector3(0,0,-.9))


func _construction() -> void:
	# In 1899 the cross was already in place; removal of the scaffolding
	# began in 1900. Leave the walking space beside the canal unobstructed.
	for side in [-1,1]:
		city._site(17.45+side*4.74,-537.5,side*PI/2)
		for i in range(-2,3):
			city._piece("boards",Vector3(i*2.55,6.32,0),Vector3(.14,12.7,.14),true)
		for level in 4:
			var y := level*3.+3.
			city._piece("boards",Vector3(0,y,-.28),Vector3(10.49,.12,.92))
			city._piece("boards",Vector3(0,y-.92,0),Vector3(10.49,.11,.12))
			for i in 4:
				var tilt := .865 if (level+i)%2 else -.865
				city._piece("boards",Vector3((i-1.5)*2.55,y-1.5,.1),
						Vector3(3.96,.14,.1),false,Vector3(0,0,tilt))
