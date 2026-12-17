extends RefCounted

## The Fontanka crossing in 1899 was Tretter's suspended bridge, not
## the steel arch completed in 1908. Reuse the host's cells and colliders.
## See docs/petersburg1899/street-links-1899.md for the compressed portal.
var city


func _init(host) -> void:
	city = host


static func is_chain_rail(span: Array, middle: Vector3) -> bool:
	var a := Vector2(span[0],span[1])
	var b := Vector2(span[2],span[3])
	var point := Vector2(middle.x,middle.z)
	return point.distance_to(Geometry2D.get_closest_point_to_segment(point,a,b)) < 5.1


func build() -> void:
	var span: Array = city.survey.garden_spans[1]
	var a := Vector3(span[0],0,span[1])
	var b := Vector3(span[2],0,span[3])
	var length := a.distance_to(b)
	city.frame = Transform3D(Basis.looking_at(b-a),(a+b)*.5)
	city._piece("boards",Vector3.DOWN*.18,Vector3(9.46,.36,length+.1))
	for signum in [-1,1]:
		_portal(signum*length*.5)
		for edge in [3.15,4.76]:
			_suspend(signum*edge,length)
	city.frame = Transform3D.IDENTITY


func _portal(z: float) -> void:
	# Two pedestrian passages and one shared carriageway; no centre
	# bollard across the game's drivable centreline.
	for x in [-4.76,-3.15,3.15,4.76]:
		city._piece("iron",Vector3(x,2.77,z),Vector3(.23,5.5,.36),true)
		city._piece("iron",Vector3(x,.46,z),Vector3(.38,.84,.6))
		for y in [.87,5.27]:
			city._piece("gold",Vector3(x,y,z),Vector3(.32,.11,.5))
	city._piece("iron",Vector3(0,5.71,z),Vector3(9.94,.56,.58),true)
	for y in [5.47,5.96]:
		city._piece("gold",Vector3(0,y,z),Vector3(10,.055,.61))
	for j in range(-10,11):
		city._piece("gold",Vector3(j*.47,5.71,z),Vector3(.17,.17,.61),false,Vector3(0,0,PI/4),"box",105)
	for side in [-1,1]:
		for i in 7:
			var angle := (i+.5)*PI/14
			city._piece("iron",Vector3(side*(2.07+cos(angle)),4.45+sin(angle),z),
					Vector3(.26,.12,.32),false,Vector3(0,0,-side*angle+PI/2))
		var x: float = side*1.55
		city._piece("iron",Vector3(x,5.09,z),Vector3(.045,.72,.045))
		city._piece("gold",Vector3(x,4.55,z),Vector3(.29,.38,.29),false,Vector3.ZERO,"tube")
		city._piece("iron",Vector3(x,4.75,z),Vector3(.4,.1,.4))


func _suspend(x: float, length: float) -> void:
	var last := Vector3(x,5.35,-length*.5)
	for i in range(1,17):
		var t := i/16.
		var point := Vector3(x,5.35-3.85*4.*t*(1.-t),length*(t-.5))
		var slope := -atan2(point.y-last.y,point.z-last.z)
		var bar := Vector3(.075,.078,point.distance_to(last)+.045)
		for side in [-1,1]:
			city._piece("iron",(last+point)*.5+Vector3.RIGHT*(side*.062),bar,false,Vector3(slope,0,0))
		if i<16:
			city._piece("iron",Vector3(x,point.y*.5,point.z),Vector3(.045,point.y,.045))
		last = point
