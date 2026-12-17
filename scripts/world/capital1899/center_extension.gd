extends RefCounted

## Kolomna mills and Gurdin's baths. Share the city's masonry bays, custom
## shadow meshes, opening registry, static collision and spatial batching.
func build(city) -> void:
	var works: Array = city.survey.matisov_works
	for i in works.size():
		var lot: Array = works[i]
		city.island_landmarks.build_brick_hall(lot,i == 1)
		city._site(lot[0],lot[1],lot[4])
		var face: float = lot[3]*.5
		if i == 0:
			_bathhouse(city,face)
		elif i == 1:
			city._sign("ФРАНКО-РУССКІЙ ЗАВОДЪ",Vector3(0,3.32,face+.34),7.8)
	city.frame = Transform3D.IDENTITY


func _bathhouse(city,face: float) -> void:
	# Two bays flank the raised central attic. The 1887 brick facade had
	# a segmental head, a sunk sign panel and a stepped corbelled cap.
	city._piece("brick",Vector3(0,7.53,face-.18),Vector3(4.05,1.98,.93))
	for side in [-1,1]:
		var x: float = side*1.72
		city._piece("burnt",Vector3(x,7.51,face+.29),Vector3(.51,1.84,.41))
		city._piece("brick",Vector3(side*3.1,7.05,face-.14),Vector3(2.2,.98,.79))
		for y in [7.03,7.49]:
			city._piece("burnt",Vector3(side*3.06,y,face+.28),Vector3(2.24,.14,.24))
	for i in 3:
		city._piece("burnt" if i==0 else "brick",Vector3(0,8.35+i*.13,face-.11),
				Vector3(4.17+i*.21,.16,1.27+i*.12))
	for i in range(-5,6):
		city._piece("burnt",Vector3(i*.36,8.14,face+.35),Vector3(.18,.29,.24),
				false,Vector3.ZERO,"box",99)
	city._sign("БАНИ",Vector3(0,7.39,face+.4),2.72)
