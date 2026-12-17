extends RefCounted

## Former Lopez house, Bolshoy Prospekt 28 / 9th Line 12. Reuse the island
## roof and eleven-bay house openings; six Ionic shafts sit between the bays.
## The later press balcony projects *inside* the order, clear of the doorway.
static func build(city, lot: Array) -> void:
	var w: float = lot[2]
	var d: float = lot[3]
	var height: float = city.island_residential.STORY * lot[5] + .52
	city._register_lot(lot[0],lot[1],w,d,lot[4])
	var pose: Transform3D = city.frame
	city._piece("ochre",Vector3.UP*(height*.5-.09),Vector3(w,height+.27,d),true,Vector3.ZERO,"box",310)
	city.island_residential.build(city,lot,"vasily","ochre",false,false,"")
	city.frame = pose
	var pitch := w / 11.0
	var face := d * .5
	var depth := 1.8
	var rhythm := 5.0 * pitch
	# Existing compound batches and shared tapered column, volute and gable
	# meshes. The six actual shafts also block the player, not the doorway.
	city.island_landmarks._order(Vector3(0,0,face),rhythm,depth,6,.05,height-.15,1.8,true)
	var shaft := CylinderShape3D.new()
	shaft.radius = .215
	shaft.height = height - .15
	for i in 6:
		var col := CollisionShape3D.new()
		col.shape = shaft
		col.transform = pose.translated_local(Vector3((i-2.5)*pitch,shaft.height*.5,face+depth))
		city.solid.add_child(col)
	for y in [3.23,4.0]:
		var sill: bool = y < 3.5
		city._piece("trim" if sill else "iron",Vector3(0,y,face+(.67 if sill else 1.29)),
				Vector3(rhythm+.06,.17 if sill else .065,1.38 if sill else .06),false,Vector3.ZERO,"box",155)
	for i in 51:
		city._piece("iron",Vector3((i/50.0-.5)*rhythm,3.64,face+1.29),Vector3(.045,.76,.045),
				false,Vector3.ZERO,"box",82)
	city._sign("ТИПОГРАФІЯ АКАДЕМІИ НАУКЪ",Vector3(0,3.6,face+1.38),7.65)
	city.frame = Transform3D.IDENTITY
