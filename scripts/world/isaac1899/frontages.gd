extends RefCounted

const G = preload("res://scripts/world/district_geometry.gd")
const S = preload("res://scripts/world/district_surfaces.gd")
# Height to cornice, levels and colours are reconstruction choices, not survey data.
const HOUSES := {
	"2612859": ["Admiralty", 17.5, 3, "dcb478"],
	"216655164": ["Menshikov", 14.8, 2, "c4985d"],
	"28567241": ["CadetHall", 12.5, 1, "b69f7e"],
	"28567239": ["Rector", 14.0, 3, "c7a882"],
	"2870005": ["University", 17.5, 3, "c79c84"],
	"3170387": ["Collegia", 18.5, 3, "ae6953"],
	"28566714": ["Academy", 16.4, 3, "d6af7e"],
	"1374229": ["Senate", 19.5, 3, "e3bd82"],
	"1604296": ["Synod", 19.5, 3, "e3bd82"],
	"11284410": ["Manege", 13.4, 1, "e9c88d"],
	"3077276": ["Lobanov", 18.4, 3, "e6c593"],
	"69741370": ["Zubov", 17.2, 4, "c59779"],
	"69741401": ["MillerWing", 16.8, 4, "caba9c"],
	"284113": ["Miller", 19.5, 5, "caba9c"],
	"1101408": ["Pochtamtskaya1", 18.2, 4, "ccc2a5"],
	"1101405": ["Myatlev", 13.8, 3, "caa98c"],
	"1026243": ["MalayaMorskaya23", 17.2, 4, "c9b394"],
	"171470722": ["WestWing", 14.5, 3, "c2ad92"],
	"94946484": ["Galernaya3", 15.0, 3, "c3ad92"],
	"1374228": ["EnglishQuay4", 15.4, 3, "e4cfa8"],
}

var stone := S.make(Color("ede2ca"), S.Finish.CUT_STONE)
var plinth := S.make(Color("998b7c"), S.Finish.QUAY_STONE)
var glass := S.glazing()
var oak := S.make(Color("513628"), S.Finish.WOOD)
var roof := S.make(Color("52615e"), S.Finish.SHEET_METAL)
var unit := BoxMesh.new()
var batches := {}


static func points(raw: Array) -> PackedVector2Array:
	var result := PackedVector2Array()
	for i in range(0, raw.size(), 2):
		result.append(Vector2(raw[i], raw[i+1]))
	return result


static func sheet(parent: Node3D, title: String, triangles: PackedVector2Array, y: float, mat: Material) -> MeshInstance3D:
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	mesh.set_normal(Vector3.UP)
	for p in triangles:
		mesh.add_vertex(Vector3(p.x, y, p.y))
	return G.mesh_part(parent, title, Vector3.ZERO, mesh.commit(), mat)


func build(parent: Node3D, lots: Dictionary) -> void:
	for key in HOUSES:
		var spec: Array = HOUSES[key]
		build_house(parent,spec[0],lots[key],spec[1],spec[2],Color(spec[3]))
	_classical_details(parent)


func build_house(parent: Node3D, title: String, data: Dictionary, height: float, floors: int, color: Color, detailed := false) -> void:
	var house := G.group(parent, title)
	var plaster := S.make(color, S.Finish.PLASTER)
	sheet(house, "Masonry", points(data.roof), height, roof)
	for ring in data.walls:
		var polygon := points(ring)
		for i in polygon.size():
			_wall(house, polygon[i-1], polygon[i], height, floors, plaster, detailed)
	for mat in batches:
		G.batch(house, "Frontage", unit, mat, batches[mat])
	batches.clear()



func _part(pose: Transform3D, at: Vector3, size: Vector3, mat: Material) -> void:
	if not batches.has(mat):
		var instances: Array[Transform3D] = []
		batches[mat] = instances
	batches[mat].append(pose * G.box_transform(at, size))


func _wall(house: Node3D, a: Vector2, b: Vector2, h: float, floors: int, plaster: Material, detailed: bool) -> void:
	var width := a.distance_to(b)
	var yaw := -(b-a).angle()
	var mid := (a+b)*0.5
	var pose := Transform3D(Basis(Vector3.UP, yaw), Vector3(mid.x, 0, mid.y))
	if width > .01:
		var body := G.collider(house, "Wall", pose * Vector3(0,h/2,.19), Vector3(width+.1,h,.4))
		body.rotation.y = yaw
	_part(pose, Vector3(0,h/2,.19), Vector3(width+.12,h,.4), plaster)
	_part(pose, Vector3(0,.54,0), Vector3(width+.16,1.08,.27), plinth)
	_part(pose, Vector3(0,h-.3,0), Vector3(width+.6,.54,.9), stone)
	_part(pose, Vector3(0,h+.16,0), Vector3(width+.7,.32,1.04), roof)
	if width < 2.8 or mid.y < -840 or mid.x > 430:
		return
	if (mid.y < -440 or mid.x > 139) and not detailed:
		var bays := maxi(1, roundi(width/4.0))
		for j in floors:
			for i in bays:
				var x := width*((i+.5)/bays-.5)
				_part(pose,Vector3(x,1+(h-1)*(j+.5)/floors,-.1),Vector3(1.7,2.7,.3),glass)
		return
	var count := maxi(1, roundi(width / (5.8 if floors == 1 else 3.65)))
	var pitch := (h-1.6)/floors
	for level in floors:
		var y := 1.0 + pitch*(level+.5)
		var size := minf(2.85, pitch*.63)
		if level > 0:
			_part(pose, Vector3(0,y-pitch*.5,0), Vector3(width+.2,.19,.4), stone)
		for i in count:
			var x := width*((i+.5)/count-.5)
			if level == 0 and i == count/2 and width > 19:
				_part(pose, Vector3(x,1.9,-.08), Vector3(2.7,3.8,.26), stone)
				_part(pose, Vector3(x,1.76,-.23), Vector3(2.25,3.52,.1), oak)
				_part(pose, Vector3(x,1.76,-.3), Vector3(.055,3.52,.08), plinth)
				continue
			_part(pose, Vector3(x,y,-.04), Vector3(1.65,size+.32,.16), stone)
			_part(pose, Vector3(x,y,-.14), Vector3(1.37,size,.05), glass)
			_part(pose, Vector3(x,y,-.18), Vector3(.055,size,.06), stone)
			_part(pose, Vector3(x,y+.28,-.18), Vector3(1.4,.065,.06), stone)
			_part(pose, Vector3(x,y+size*.5+.2,-.12), Vector3(1.92,.17,.48), stone)
			if floors == 1:
				_part(pose, Vector3(x-2.2,h*.5,0), Vector3(.84,h-.65,.48), stone)


func _portico(parent: Node3D, at: Vector3, degrees: float, width: float, base: float, top: float, count: int) -> void:
	var row := G.group(parent, "Portico", at)
	row.rotation_degrees.y = degrees
	if base > 0 and base < 10:
		G.box(row,"RusticatedBase",Vector3(0,base/2,-1),Vector3(width+2,base,3.8),plinth,true)
		for j in 7:
			G.box(row,"Course",Vector3(0,(j+1)*base/7,.9),Vector3(width+2.2,.12,.19),stone)
	if base == 0:
		var gable := PrismMesh.new()
		gable.size = Vector3(width+2,width*.16,4.6)
		G.mesh_part(row,"Pediment",Vector3(0,top+.51+width*.08,-1.35),gable,stone)
		for side in [-1,1]:
			var rake := G.box(row,"Rake",Vector3(side*(width+2)*.25,top+.64+width*.08,1.1),
					Vector3((width+2)*.535,.32,.54),stone)
			rake.rotation.z = -side*atan(width*.32/(width+2))
	for i in count:
		var x := width*(float(i)/(count-1)-.5)
		var shaft := CylinderMesh.new()
		shaft.top_radius = .48
		shaft.bottom_radius = .62
		shaft.height = top-base-1.45
		G.mesh_part(row, "Column", Vector3(x,(top+base)*.5,0), shaft, stone)
		G.box(row, "Base", Vector3(x,base+.4,0), Vector3(1.5,.8,1.5), stone)
		G.box(row, "Capital", Vector3(x,top-.5,0), Vector3(1.55,1,1.55), stone)
		G.collider(row, "Shaft", Vector3(x,(top+base)*.5,0), Vector3(1.15,top-base,1.15))
	G.box(row, "Architrave", Vector3(0,top,0), Vector3(width+2,1.1,2.2), stone, true)


func _classical_details(parent: Node3D) -> void:
	_portico(parent, Vector3(137,0,-283), -89, 26, 0, 17, 8)
	var tower := G.group(parent,"AdmiraltyTower",Vector3(346,0,-207))
	G.box(tower,"Tower",Vector3(0,22,0),Vector3(19,12,19),stone)
	G.box(tower,"Belfry",Vector3(0,34,0),Vector3(12,13,12),plinth)
	for side in 4:
		var row := G.group(tower,"Columns")
		row.rotation.y = side*PI*.5
		_portico(row,Vector3(0,0,7),0,13,28,40,6)
	var spire := CylinderMesh.new()
	spire.height = 31
	spire.bottom_radius = 4
	spire.top_radius = .14
	G.mesh_part(tower,"Spire",Vector3(0,55.5,0),spire,G.solid_material(Color("e5b54e")))
	_portico(parent, Vector3(-95,0,-108), 82, 26, 0, 13, 8)
	_portico(parent, Vector3(94,0,.2), -89, 21, 0, 18, 8)
	_portico(parent, Vector3(145,0,-60), 180, 22, 0, 18, 8)
	for at: Vector3 in [Vector3(-81,0,-360), Vector3(-84,0,-290),
			Vector3(-85,0,-265), Vector3(-89,0,-197)]:
		_portico(parent, at, 87, 12, 5.2, 18.8, 8)
	# Keep Galernaya open under Rossi's link. The lintel is above the carriageway.
	var span := G.group(parent, "GalernayaArch", Vector3(-92.85,0,-278.8))
	span.rotation_degrees.y = -7.5
	G.box(span, "Attic", Vector3(0,16.3,0), Vector3(11,7.3,10.2), stone, true)
	G.box(span, "Cornice", Vector3(0,20,0), Vector3(12,.6,11), stone)
	for i in 32:
		var z := (i-15.5)*.32
		var bottom := 8.35 + sqrt(maxf(0, 5.32*5.32-z*z))
		G.box(span,"Spandrel",Vector3(0,(14+bottom)/2,z),Vector3(10.95,14-bottom,.33),stone)
	for i in 20:
		var angle := PI*(i+.5)/20
		var voussoir := G.box(span, "ArchStone", Vector3(0,8.35+4.9*sin(angle),4.9*cos(angle)),
				Vector3(11.25,1.08,.86), stone)
		voussoir.rotation.x = PI/2-angle
	for i in [-1,1]:
		var statue := preload("res://scripts/world/landmark_sculpture.gd").new().roof_figure()
		var figure := G.mesh_part(span, "Allegory", Vector3(1,20.3,i*1.6), statue, S.make(Color("425349"), S.Finish.BRONZE))
		figure.scale = Vector3.ONE*1.7
