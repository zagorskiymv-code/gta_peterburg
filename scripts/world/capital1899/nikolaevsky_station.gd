extends RefCounted

## Nikolaevsky terminus, square elevation. The OSM address identifies
## the site; the tower, arches and storeys follow the pre-1900 views.
## +Z faces the forecourt. Reuse city batches and the Duma clock relief.
const Central = preload("res://scripts/world/capital1899/central_places.gd")
const FACE := 6.5
var city


func _init(host) -> void:
	city = host


func build() -> void:
	city._register_lot(166,-360,28,2*FACE,PI)
	var base: Transform3D = city.frame
	# Main two-storey block with the slightly taller end pavilions.
	city._piece("ochre",Vector3.UP*3.48,Vector3(22,7.44,2*FACE),true,Vector3.ZERO,"box",310)
	city._piece("slate",Vector3.UP*7.22,Vector3(22,.17,13.28),false,Vector3.ZERO,"box",300)
	for side in [-1,1]:
		var x: float = side*12.5
		city._piece("cream",Vector3(x,4,0),Vector3(3,8.48,2*FACE),true,Vector3.ZERO,"box",310)
		city._piece("trim",Vector3(x,8.15,0),Vector3(3.21,.26,13.43))
		city._piece("slate",Vector3(x,8.36,0),Vector3(3.31,.19,13.51),false,Vector3.ZERO,"box",300)
		city.frame = base.rotated_local(Vector3.UP,side*PI/2)
		for j in 6:
			_pavilion_windows((j-2.5)*2.12,14)
		city.frame = base
	for side in [0,1]:
		city.frame = base.rotated_local(Vector3.UP,side*PI)
		for x in [-12.5,12.5]:
			_pavilion_windows(x,FACE)
		for x in [-13.84,-11.17,11.17,13.84]:
			city._piece("trim",Vector3(x,4.,FACE+.06),Vector3(.28,8.,.21))
		city._piece("trim",Vector3(0,3.37,FACE+.12),Vector3(22,.24,.31))
		city._piece("trim",Vector3(0,6.99,FACE+.14),Vector3(22,.23,.39))
		for s in [-1,1]:
			for i in 5:
				var x: float = s*(3.25+1.71*i)
				_round_head(x,.55,2.52,1.08,FACE,false)
				_light(x,4.92,FACE,1.07,1.83)
				city._piece("trim",Vector3(x,5.99,FACE+.145),Vector3(1.37,.13,.26))
				city._piece("trim",Vector3(x,7.53,FACE+.05),Vector3(.25,.58,.24))
				for k in [-1,1]:
					city._piece("cream",Vector3(x+k*.5,7.53,FACE+.05),
							Vector3(.098,.58,.12),false,Vector3.ZERO,"box",110)
			city._piece("trim",Vector3(6.7*s,7.86,FACE+.05),Vector3(8.7,.14,.29))
		# Three paired bays on the tower axis. Only the north side opens
		# on Znamenskaya; no added door destinations on the track side.
		for x in [-1.4,0,1.4]:
			_round_head(x,0. if side==0 else .55,2.52,1.11,FACE,side==0)
			_round_head(x,3.83,5.51,1.04,FACE,false)
		for x in [-2.26,-.70,.70,2.26]:
			for y in [1.64,4.89]:
				city._piece("trim",Vector3(x,y,FACE+.14),Vector3(.23,2.87,.36),
						false,Vector3.ZERO,"tube")
				for cap in [-1,1]:
					city._piece("cream",Vector3(x,y+cap*1.46,FACE+.14),Vector3(.29,.19,.39))
	city.frame = base
	city._sign("НИКОЛАЕВСКІЙ ВОКЗАЛЪ",Vector3(0,6.66,FACE+.45),8.74)
	_clock_tower(base.translated_local(Vector3(0,0,4.08)))
	city.frame = Transform3D.IDENTITY


func _pavilion_windows(x: float, z: float) -> void:
	for floor_index in 3:
		_light(x,1.63+floor_index*2.7,z,1.22,1.71)


func _light(x: float, y: float, z: float, width: float, height: float) -> void:
	city._piece("trim",Vector3(x,y,z+.04),Vector3(width+.18,height+.2,.12))
	city._piece("panes",Vector3(x,y,z+.12),Vector3(width,height,.07))
	city._piece("boards",Vector3(x,y,z+.175),Vector3(.069,height,.04),false,Vector3.ZERO,"box",110)
	city._piece("boards",Vector3(x,y+.22,z+.175),Vector3(width,.068,.04),false,Vector3.ZERO,"box",110)


func _round_head(x: float, sill: float, spring: float, width: float, z: float, entry: bool) -> void:
	var crown := width*.57
	var h := spring-sill
	var panel := Vector3(x,sill+h*.5,z+.073)
	if entry:
		city.front_doors.append(city.frame.translated_local(Vector3(x,0,z)))
		city._piece("boards",panel,Vector3(width,h,.14))
		city._piece("iron",Vector3(x,panel.y,z+.154),Vector3(.054,h,.03))
	else:
		city._piece("panes",panel,Vector3(width,h,.083))
		city._piece("boards",Vector3(x,panel.y,z+.13),Vector3(.058,h,.04),false,Vector3.ZERO,"box",110)
	city._piece("panes",Vector3(x,spring+.5*crown,z+.073),Vector3(width,crown,.083))
	city._piece("trim",Vector3(x,spring,z+.16),Vector3(width,crown,.12),
			false,Vector3.ZERO,"nevsky_arch")
	city._piece("trim",Vector3(x,spring,z+.131),Vector3(width,.074,.12))


func _clock_tower(base: Transform3D) -> void:
	var central := Central.new(city)
	city.frame = base
	city._piece("ochre",Vector3.UP*9.39,Vector3(3.81,4.38,3.81),true,Vector3.ZERO,"box",310)
	city._piece("cream",Vector3.UP*13.03,Vector3(3.43,2.9,3.43),true,Vector3.ZERO,"box",310)
	for y in [7.6,11.58,14.48]:
		city._piece("trim",Vector3.UP*y,Vector3(4.21,.23,4.21),false,Vector3.ZERO,"box",300)
	for i in 4:
		city.frame = base.rotated_local(Vector3.UP,i*PI/2)
		for x in [-.94,0,.94]:
			_round_head(x,8.57,10.64,.58,1.905,false)
		for side in [-1,1]:
			city._piece("trim",Vector3(side*1.61,9.58,1.95),Vector3(.21,3.75,.22))
			city._piece("trim",Vector3(side*1.49,13.03,1.76),Vector3(.22,2.72,.24))
		central.build_clock(13.03,1.715)
	city.frame = base
	city._piece("slate",Vector3.UP*14.68,Vector3(4.28,.19,4.28),false,Vector3.ZERO,"box",300)
	city._piece("iron",Vector3.UP*16.36,Vector3(.089,3.23,.089),false,Vector3.ZERO,"box",300)
