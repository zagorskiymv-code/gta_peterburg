@tool
extends RefCounted

## A playable continuation of Millionnaya, replacing the near decorative blocks.
## Streets are flat through every junction; only the outer kerb rises (3.3 cm).
const G := preload("res://scripts/world/district_geometry.gd")
const Finishes := preload("res://scripts/world/district_surfaces.gd")
const Court := preload("res://scripts/world/perimeter_court.gd")
const Trees := preload("res://scripts/world/district_vegetation.gd")
const Citizen := preload("res://scripts/npc/citizen_npc.gd")
const Townsman := preload("res://scenes/npc/citizen_npc.tscn")
const Lamp := preload("res://scenes/world/props/gas_lamp.tscn")
const Prison := preload("res://scenes/city/east_prison.tscn")
const PLOT := Rect2(90, -290, 112, 113)
const GATE := Vector3(158, 0, -191)
const GRADE := 0.037
const CURB_WIDTH := 0.26
const WALK_WIDTH := 1.8
const RISE := 0.033
# East and west lanes close the loop; the cross lane serves the residential archways.
const STREETS := [
	Rect2(194, -290, 7.5, 34.6), Rect2(90.25, -255.4, 111.75, 8), Rect2(93.5, -189, 103, 6),
	Rect2(93.5, -247.4, 7, 58.4), Rect2(190, -247.4, 6.5, 58.4),
	Rect2(122.5, -247.4, 6, 58.4),
]
const APRONS := [
	Rect2(100, -259, 94, 3.6), Rect2(100.5, -243, 2.5, 45),
	Rect2(155.5, -191.05, 5, 2.05),
]
const COURTS := [
	["BindersCourt", Vector2(114, -271.3), Vector2(32,26), &"rectangle", 2, 3, Color("#c8ad83")],
	["JoinersCourt", Vector2(149,-272.4), Vector2(28,28), &"square", 2, 3, Color("#a9aba0")],
	["DyersCourt", Vector2(181,-272.25), Vector2(25,28), &"rectangle", 2, 2, Color("#bf9584")],
	["CartersCourt", Vector2(111.8,-222), Vector2(17.6,42), &"rectangle", 3, 2, Color("#b49b79")],
]


func build(world: Node3D, paving: Material, flagstone: Material) -> void:
	var quarter := G.group(world, "PalaceEastQuarter")
	var gravel := Finishes.make(Color("#999084"), Finishes.Finish.GRAVEL)
	var granite := Finishes.make(Color("#847f79"), Finishes.Finish.CUT_STONE)
	var mid := PLOT.get_center()
	G.box(quarter, "QuarterGround", Vector3(mid.x,-0.535,mid.y),
			Vector3(PLOT.size.x,1,PLOT.size.y), gravel, true)
	_streets(quarter, [paving, granite, flagstone])
	_boundary(quarter, granite)
	var builder := Court.new()
	for lot: Array in COURTS:
		builder.build(quarter, lot[0], lot[1], lot[2], lot[3], lot[4], lot[5], lot[6],
				flagstone, 0.0, 3.3)
	var jail: Node3D = Prison.instantiate()
	jail.name = "EastPrison"
	jail.position = GATE
	quarter.add_child(jail)
	# Lime-tree walk between the north wall and the avenue. Keep the public gate clear.
	var garden := G.box(quarter, "PlantingBed", Vector3(158, -0.07, -240.5),
			Vector3(49, 0.10, 5.2), Finishes.make(Color("#667455"), Finishes.Finish.LAWN))
	garden.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for x: float in [138, 150, 164, 178]:
		Trees.tree(quarter, Vector3(x,-0.02,-240.5), 4.8 + fmod(x,3.0)*0.25, Vector3(0.36,2.0,0.36))
	for p: Vector2 in [Vector2(103,-256.7), Vector2(131,-246.2), Vector2(170,-256.6),
			Vector2(188.8,-231), Vector2(188.8,-201), Vector2(175,-181.8),
			Vector2(139,-189.42), Vector2(101.6,-230), Vector2(95,-190.1)]:
		var lamp: Node3D = Lamp.instantiate()
		lamp.name = "GasLamp"
		lamp.position = Vector3(p.x, GRADE+RISE, p.y)
		quarter.add_child(lamp, true)
	_plaque(quarter, Vector3(89.25,2.10,-256.55), -PI/2,
			"КИРПИЧНАЯ СЛОБОДА")
	_plaque(quarter, Vector3(158,1.52,-190.94), 0.0, "ТЮРЕМНЫЙ ПЕРЕУЛОКЪ", true)

	if not Engine.is_editor_hint():
		_postal_walk(quarter)


# Sample the union, not the individual streets, so there is no kerb across a junction.
static func _distance(p: Vector2) -> float:
	var distance := INF
	for r: Rect2 in STREETS:
		var dx := maxf(maxf(r.position.x-p.x, p.x-r.end.x), 0)
		var dz := maxf(maxf(r.position.y-p.y, p.y-r.end.y), 0)
		distance = minf(distance, maxf(dx,dz))
	return distance


func _streets(parent: Node3D, materials: Array) -> void:
	var xs: Array[float] = [PLOT.position.x,PLOT.end.x]
	var zs: Array[float] = [PLOT.position.y,PLOT.end.y]
	for rect: Rect2 in STREETS:
		for width: float in [0.0,CURB_WIDTH,WALK_WIDTH]:
			_cuts(rect.grow(width).intersection(PLOT),xs,zs)
	for apron: Rect2 in APRONS:
		_cuts(apron,xs,zs)
	xs.sort()
	zs.sort()
	var batches: Array[SurfaceTool] = []
	for i in 3:
		var batch := SurfaceTool.new()
		batch.begin(Mesh.PRIMITIVE_TRIANGLES)
		batches.append(batch)
	for ix in xs.size()-1:
		for iz in zs.size()-1:
			var a := Vector2(xs[ix],zs[iz])
			var b := Vector2(xs[ix+1],zs[iz+1])
			var middle := (a+b)*0.5
			# The existing MillionnayaSeam already covers this narrow threshold.
			if middle.x < 90.25 and middle.y > -255.4 and middle.y < -247.4:
				continue
			var distance := _distance(middle)
			var layer := 0 if distance <= 0.0001 else (1 if distance <= CURB_WIDTH else 2)
			if distance > WALK_WIDTH and not APRONS.any(func(r: Rect2) -> bool: return r.has_point(middle)):
				continue
			var points := [a,Vector2(b.x,a.y),b,Vector2(a.x,b.y)]
			for index: int in [0,1,2,0,2,3]:
				var p: Vector2 = points[index]
				var y := GRADE + RISE * clampf(_distance(p)/CURB_WIDTH,0,1)
				batches[layer].add_vertex(Vector3(p.x,y,p.y))
	for i in batches.size():
		var batch := batches[i]
		batch.generate_normals()
		batch.index()
		var mesh := batch.commit()
		var label: String = ["MillionnayaCarriageway","GraniteKerb","QuarterFootway"][i]
		var item := G.mesh_part(parent,label,Vector3.ZERO,mesh,materials[i])
		item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var body := StaticBody3D.new()
		body.name = label+"Collision"
		body.collision_mask = 0
		if i == 0:
			body.add_to_group(&"traffic_drivable_surface")
		var collision := CollisionShape3D.new()
		collision.shape = mesh.create_trimesh_shape()
		body.add_child(collision)
		parent.add_child(body)


func _cuts(r: Rect2, xs: Array[float], zs: Array[float]) -> void:
	for x: float in [r.position.x,r.end.x]:
		var value := snappedf(x,0.001)
		if value not in xs:
			xs.append(value)
	for z: float in [r.position.y,r.end.y]:
		var value := snappedf(z,0.001)
		if value not in zs:
			zs.append(value)


func _boundary(parent: Node3D, cap: Material) -> void:
	var brick := Finishes.brick(Color("#987665"))
	# Three solid outer garden/back-lot walls end the playable ground, not invisible stops.
	for r: Rect2 in [Rect2(90,-290,104,0.45),Rect2(201.55,-289.55,0.45,34.15),
			Rect2(201.55,-247.4,0.45,56.4),
			Rect2(90,-177.45,2,0.45),Rect2(102,-177.45,19,0.45),Rect2(130,-177.45,58,0.45),Rect2(198,-177.45,4,0.45)]:
		var mid := r.get_center()
		G.box(parent,"GardenBoundary",Vector3(mid.x,1.12,mid.y),Vector3(r.size.x,2.32,r.size.y),brick,true)
		G.box(parent,"StoneCoping",Vector3(mid.x,2.32,mid.y),Vector3(r.size.x+0.12,0.12,r.size.y+0.12),cap)


func _plaque(parent: Node3D, pos: Vector3, yaw: float, words: String, on_posts := false) -> void:
	var board := G.group(parent,"StreetPlaque",pos)
	board.rotation.y = yaw
	var sign_mat := G.solid_material(Color("#344748"))
	if on_posts:
		# Stand well to one side of the entrance, never across its centre.
		board.position.x += 5.6
		G.box(board,"IronPost",Vector3(0,-0.72,0),Vector3(0.08,1.55,0.08),sign_mat)
	G.box(board,"Enamel",Vector3.ZERO,Vector3(1.34,0.29,0.043),sign_mat)
	var nameplate := Label3D.new()
	nameplate.text = words
	nameplate.font_size = 30
	nameplate.pixel_size = 0.0031
	nameplate.modulate = Color("#e5d7af")
	nameplate.position.z = 0.032
	nameplate.visibility_range_end = 48
	board.add_child(nameplate)

# A single, distance-throttled walker connects the existing square graph to the
# residential frontage and public prison lane. He retraces his verified route;
# he never cuts diagonally across the block to get back to the first point.
func _postal_walk(quarter: Node3D) -> void:
	var residents := G.group(quarter,"PalaceEastResidents")
	var path := Path3D.new()
	path.name = "PrintersErrand"
	path.curve = Curve3D.new()
	var stops := [Vector2(50,-253.7),Vector2(69,-253.7),Vector2(90.9,-253.7),
			Vector2(94,-256.1),Vector2(115,-256.1),Vector2(126,-256.1),
			Vector2(126,-246.2),Vector2(129.6,-244.7),Vector2(129.6,-190.1),
			Vector2(152,-190.1),Vector2(158,-190.15)]
	for p: Vector2 in stops:
		path.curve.add_point(Vector3(p.x,0.07,p.y))
	residents.add_child(path)
	var clerk := Townsman.instantiate() as Citizen
	clerk.name = "BindersClerk"
	clerk.outfit = Citizen.Wardrobe.Outfit.CLERK
	clerk.open_itinerary = true
	clerk.crowd_lod = true
	clerk.activity_radius = 86
	clerk.route = path
	clerk.wait_time = 1.0
	clerk.walk_speed = 1.32
	clerk.position = path.curve.get_point_position(0)
	residents.add_child(clerk)
