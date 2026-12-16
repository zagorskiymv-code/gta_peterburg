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


func _duma() -> void:
	# Corner tower on the Duma site, visible above the row from the avenue.
	city._site(1.81,-422.67)
	var base: Transform3D = city.frame
	var y := 10.1
	for width in [2.4,2.23,2.09,1.99,1.76]:
		var height := 1.75 if width != 1.99 else 2.26
		city._piece("burnt",Vector3.UP*(y+height*.5),Vector3(width,height,width))
		city._piece("trim",Vector3.UP*(y+height),Vector3(width+.29,.18,width+.29))
		for i in 4:
			city.frame = base.rotated_local(Vector3.UP,i*PI/2)
			if width == 1.99:
				_clock(y+height*.5,width*.5)
			else:
				city._piece("panes",Vector3(0,y+.87,width*.5+.03),Vector3(.59,1.14,.08))
				city._piece("trim",Vector3(0,y+1.49,width*.5+.1),Vector3(.85,.12,.19))
		city.frame = base
		y += height
	city._piece("slate",Vector3.UP*(y+.17),Vector3(2,.22,2))
	city._piece("iron",Vector3.UP*(y+1.9),Vector3(.095,3.42,.095))
	city._piece("gold",Vector3.UP*(y+3.68),Vector3.ONE*.28,false,Vector3.ZERO,"sack")


func _clock(y: float, z: float) -> void:
	city._piece("iron",Vector3(0,y,z+.055),Vector3(1.84,.13,1.84),false,Vector3(PI/2,0,0),"tube")
	city._piece("trim",Vector3(0,y,z+.15),Vector3(1.61,.07,1.61),false,Vector3(PI/2,0,0),"tube")
	for i in 12:
		var angle := i*PI/6
		city._piece("iron",Vector3(.69*sin(angle),y+.69*cos(angle),z+.21),
				Vector3(.063,.15,.042),false,Vector3(0,0,-angle),"box",110)
	city._piece("iron",Vector3(-.2,y+.13,z+.23),Vector3(.082,.57,.046),false,Vector3(0,0,.98))
	city._piece("iron",Vector3(.24,y+.19,z+.26),Vector3(.071,.68,.046),false,Vector3(0,0,-.9))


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
