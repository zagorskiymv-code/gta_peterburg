extends Node3D
## Original fictional landmark. Kresty is the visual reference for the red brick
## and crossed building silhouettes, not a reconstruction of its site or interior.
## The anchor is the centre of the SOUTH frontage; the public street is at +Z.
const Surfaces = preload("res://scripts/world/district_surfaces.gd")
const Citizen = preload("res://scripts/npc/citizen_npc.gd")
const Wardrobe = preload("res://scripts/npc/citizen_wardrobe.gd")
const GUARD := preload("res://scenes/npc/citizen_npc.tscn")
const FLOOR_Y := 0.025
const HALL_X := 11.9
const GUARD_ENTER := 60.0
const GUARD_LEAVE := 72.0

var _unit := BoxMesh.new()
var _materials: Dictionary = {}
var _sets: Dictionary = {}
var _collision := StaticBody3D.new()
var _interior := Node3D.new()
var _guards := Node3D.new()
var _observer: Node3D
var _guard_active := false
var _stream_time := 0.0
var window_count := 0
var grille_count := 0
var detail_batches := 0


func _ready() -> void:
	_unit.size = Vector3.ONE
	_materials = {
		&"Brick": Surfaces.brick(Color("#995641")),
		&"Arch": Surfaces.brick(Color("#ad674f")),
		&"Stone": Surfaces.make(Color("#60594f"), Surfaces.Finish.CUT_STONE),
		&"Zinc": Surfaces.make(Color("#4b5051"), Surfaces.Finish.SHEET_METAL),
		&"Floor": Surfaces.make(Color("#686361"), Surfaces.Finish.PAVEMENT),
		&"Glass": _plain(Color("#242b2c")),
		&"Grilles": _plain(Color("#616465")),
		&"Iron": _plain(Color("#373c3c")),
		&"Wood": Surfaces.make(Color("#50453b"), Surfaces.Finish.WOOD),
		&"Paper": _plain(Color("#a89a77")), &"Lamp": _lit(),
	}
	_collision.name = "PrisonMasonry"
	_collision.collision_mask = 0
	add_child(_collision)
	_interior.name = "GuardroomDressing"
	_interior.visible = false
	add_child(_interior)
	_guards.name = "Garrison"
	add_child(_guards)
	_yard()
	_cross_block(-11.9, 10.35, false)
	_cross_block(HALL_X, 11.1, true)
	_furnish()
	_flush()
	_observer = get_tree().get_first_node_in_group(&"district_explorer") as Node3D
	_stream()


func _plain(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.91
	return m


func _lit() -> StandardMaterial3D:
	var m := _plain(Color("#eac18a"))
	m.emission_enabled = true
	m.emission = Color("#d99b58")
	m.emission_energy_multiplier = 1.15
	return m


# Join equal finishes and LOD bands. Thousands of rods/brick voussoirs do not
# become thousands of independently drawn nodes or physics shapes.
func _part(finish: StringName, p: Vector3, size: Vector3, tier := 0,
		orientation := Basis.IDENTITY, room := false) -> void:
	var key := "%s:%d:%d" % [finish, tier, int(room)]
	if not _sets.has(key):
		_sets[key] = {"material": finish, "tier": tier, "room": room, "poses": []}
	_sets[key].poses.append(Transform3D(orientation * Basis.from_scale(size), p))


func _flush() -> void:
	for key: String in _sets:
		var record: Dictionary = _sets[key]
		var poses: Array = record.poses
		var m := MultiMesh.new()
		m.transform_format = MultiMesh.TRANSFORM_3D
		m.mesh = _unit
		m.instance_count = poses.size()
		for i in poses.size():
			m.set_instance_transform(i, poses[i])
		var node := MultiMeshInstance3D.new()
		node.name = key.replace(":", "_")
		node.multimesh = m
		node.material_override = _materials[record.material]
		node.visibility_range_end = [480.0, 175.0, 80.0][int(record.tier)]
		node.visibility_range_end_margin = 8.0
		if record.tier > 0 or record.room:
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		(_interior if record.room else self).add_child(node)
		detail_batches += 1
	_sets.clear()


func _solid(label: String, finish: StringName, p: Vector3, size: Vector3) -> void:
	_part(finish, p, size)
	_box_collision(label, p, size)


func _box_collision(label: String, p: Vector3, size: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var collider := CollisionShape3D.new()
	collider.name = label
	collider.shape = shape
	collider.position = p
	_collision.add_child(collider, true)


func _yard() -> void:
	_solid("YardPaving", &"Floor", Vector3(0, FLOOR_Y - 0.06, -21.4), Vector3(54.1, 0.12, 42.8))
	for side in [-1, 1]:
		var x := 26.65 * float(side)
		_solid("SideWall", &"Brick", Vector3(x, 1.95, -21.55), Vector3(0.7, 3.9, 41.5))
		_part(&"Stone", Vector3(x, 3.98, -21.55), Vector3(0.83, 0.18, 41.65))
		_solid("GateWing", &"Brick", Vector3(side * 14.68, 1.70, -1.05), Vector3(23.95, 3.40, 0.78))
		_part(&"Stone", Vector3(side * 14.68, 3.46, -1.05), Vector3(23.98, 0.18, 0.93))
		_solid("GatePier", &"Arch", Vector3(side * 2.85, 2.52, -1.05), Vector3(1.05, 5.04, 1.34))
		_part(&"Stone", Vector3(side * 2.85, 5.10, -1.05), Vector3(1.35, 0.24, 1.55))
		for k in range(5, 40, 7):
			_part(&"Arch", Vector3(x, 2.07, -k), Vector3(0.94, 4.12, 0.8), 1)
		for k in [8, 16, 24]:
			_part(&"Arch", Vector3(side * k, 1.79, -1.05), Vector3(0.68, 3.58, 1.02), 1)
	_solid("NorthWall", &"Brick", Vector3(0, 1.93, -42.40), Vector3(54.0, 3.86, 0.76))
	_part(&"Stone", Vector3(0, 3.92, -42.4), Vector3(54.08, 0.17, 0.89))
	# Open, walk-through portal; folded leaves lie along the side, not across the path.
	_solid("GateLintel", &"Arch", Vector3(0, 4.55, -1.05), Vector3(5.65, 0.93, 1.08))
	_plate("GateTitle", "ТЮРЕМНЫЙ ЗАМОК", Vector3(0, 4.58, -0.46), 0.009)
	for side in [-1, 1]:
		for i in 12:
			_part(&"Iron", Vector3(side * 2.52, 1.58, -1.9 - i * 0.18), Vector3(0.048, 3.02, 0.048), 2)
		for y in [0.35, 1.58, 2.92]:
			_part(&"Iron", Vector3(side * 2.52, y, -2.91), Vector3(0.064, 0.067, 2.23), 2)
		_box_collision("FoldedLeaf", Vector3(side * 2.52, 1.55, -2.91), Vector3(0.09, 3.05, 2.23))


func _cross_block(cx: float, h: float, public_hall: bool) -> void:
	var half := 3.4
	var north := -40.0
	var south := -18.4
	var cross_s := -25.6
	var cross_n := -32.4
	if public_hall:
		_solid("RearSpine", &"Brick", Vector3(cx,h/2,(north+cross_s)/2), Vector3(half*2,h,cross_s-north))
		_solid("HallCeiling", &"Brick", Vector3(cx,(3.65+h)/2,(cross_s+south)/2),Vector3(half*2,h-3.65,south-cross_s))
		# Actual openings through the southern door and east window, not dark pictures on a box.
		for side in [-1, 1]:
			_solid("HallPortalSide", &"Brick", Vector3(cx + side*2.35,1.825,south-0.18),Vector3(2.1,3.65,0.36))
		_solid("HallPortalLintel", &"Brick", Vector3(cx,3.20,south-0.18),Vector3(2.62,0.90,0.36))
		_solid("HallWestWall", &"Brick", Vector3(cx-half+0.18,1.825,-22.0),Vector3(0.36,3.65,7.2))
		var wx := cx + half - 0.18
		for z in [-24.375, -19.625]:
			_solid("HallWindowJamb", &"Brick", Vector3(wx,1.825,z),Vector3(0.36,3.65,2.45))
		_solid("HallWindowSill", &"Brick", Vector3(wx,0.57,-22),Vector3(0.36,1.14,2.30))
		_solid("HallWindowHead", &"Brick", Vector3(wx,3.10,-22),Vector3(0.36,1.10,2.30))
		for i in 8:
			_part(&"Grilles",Vector3(wx,1.84,-23.05+i*0.30),Vector3(0.072,1.42,0.046),1)
		for y in [1.50,2.20]:
			_part(&"Grilles",Vector3(wx,y,-22),Vector3(0.065,0.055,2.30),1)
		_box_collision("HallWindowGrille",Vector3(wx,1.84,-22),Vector3(0.08,1.42,2.30))
		window_count += 1
		grille_count += 1
		_plate("GuardroomTitle","КАРАУЛЬНАЯ",Vector3(cx,3.14,south+0.06),0.0065)
	else:
		_solid("Spine", &"Brick", Vector3(cx,h/2,(north+south)/2),Vector3(half*2,h,south-north))
	var roof_parent := Node3D.new()
	roof_parent.name = "EastCrossRoofs" if public_hall else "WestCrossRoofs"
	add_child(roof_parent)
	_roof(roof_parent, Vector3(cx,h,(north+south)/2), half*2+0.28,south-north+0.28,1.62,0.0)
	for side in [-1,1]:
		var arm_x: float = cx + side * 6.72
		_solid("TransverseWing", &"Brick", Vector3(arm_x,h/2,-29),Vector3(6.64,h,6.8))
		_roof(roof_parent,Vector3(arm_x,h,-29),7.08,6.91,1.62,PI/2)
	_cupola(roof_parent, Vector3(cx,h+1.55,-29))
	var end := 10.04
	var outline := PackedVector2Array([
		Vector2(cx-half,south),Vector2(cx+half,south),Vector2(cx+half,cross_s),
		Vector2(cx+end,cross_s),Vector2(cx+end,cross_n),Vector2(cx+half,cross_n),
		Vector2(cx+half,north),Vector2(cx-half,north),Vector2(cx-half,cross_n),
		Vector2(cx-end,cross_n),Vector2(cx-end,cross_s),Vector2(cx-half,cross_s)])
	for i in outline.size():
		var a := outline[i]
		var b := outline[(i+1)%outline.size()]
		var t := (b-a).normalized()
		var n := Vector2(-t.y,t.x)
		var orientation := Basis(Vector3(t.x,0,t.y),Vector3.UP,Vector3(n.x,0,n.y))
		var midpoint := (a+b)*0.5
		var w := a.distance_to(b)
		var p := Vector3(midpoint.x,0,midpoint.y)
		_part(&"Arch",p+Vector3.UP*(h-0.20),Vector3(w+0.10,0.37,0.31),0,orientation)
		_part(&"Stone",p+Vector3.UP*(h+0.025),Vector3(w+0.13,0.12,0.36),1,orientation)
		_part(&"Arch",p+Vector3.UP*3.59,Vector3(w,0.11,0.14),1,orientation)
		for y in [1.93,5.08,8.36]:
			for j in 3:
				if public_hall and y < 3 and (i == 1 or (i == 0 and j == 1)):
					continue
				var spot := a.lerp(b,(j+0.5)/3.0) + n*0.014
				_window(Vector3(spot.x,y,spot.y),orientation)
		# Narrow pilasters and differing eaves keep the skyline readable beyond the bars' LOD.
		_part(&"Arch",Vector3(a.x,h*0.5,a.y),Vector3(0.40,h,0.40),1)

func _window(p: Vector3, b: Basis) -> void:
	window_count += 1
	grille_count += 1
	_part(&"Glass",p+b.z*0.032,Vector3(0.91,1.35,0.06),1,b)
	_part(&"Stone",p-Vector3.UP*0.71+b.z*0.07,Vector3(1.15,0.105,0.22),1,b)
	for j in 3:
		_part(&"Grilles",p + b.x*((j-1)*0.25)+b.z*0.081,Vector3(0.043,1.36,0.052),2,b)
	for y in [-0.29,0.33]:
		_part(&"Grilles",p+Vector3.UP*y+b.z*0.089,Vector3(0.94,0.046,0.047),2,b)
	# Terracotta segmental arch, deliberately warmer than the weathered brick below it.
	for j in 5:
		var angle := deg_to_rad((j-2.0)*13.0)
		var off := b.x*sin(angle)*1.0+Vector3.UP*(0.66+(cos(angle)-0.89))
		_part(&"Arch",p+off+b.z*0.060,Vector3(0.21,0.17,0.16),2,b*Basis(Vector3.BACK,-angle))


func _roof(parent: Node3D, at: Vector3, w: float, d: float, rise: float, yaw: float) -> void:
	var s:=SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	var a:=Vector3(-w/2,0,-d/2)
	var b:=Vector3(w/2,0,-d/2)
	var c:=Vector3(w/2,0,d/2)
	var e:=Vector3(-w/2,0,d/2)
	var back:=Vector3(0,rise,-d/2+0.64)
	var front:=Vector3(0,rise,d/2-0.64)
	_triangle(s,a,e,front,Vector3.LEFT)
	_triangle(s,a,front,back,Vector3.LEFT)
	_triangle(s,b,back,front,Vector3.RIGHT)
	_triangle(s,b,front,c,Vector3.RIGHT)
	_triangle(s,a,back,b,Vector3.FORWARD)
	_triangle(s,e,c,front,Vector3.BACK)
	var roof := MeshInstance3D.new()
	roof.name = "HippedRoof"
	roof.mesh = s.commit()
	roof.material_override = _materials[&"Zinc"]
	roof.position = at
	roof.rotation.y = yaw
	roof.visibility_range_end = 480
	parent.add_child(roof,true)
	# Finite physics mesh also receives the game's existing physical rain traces.
	var outer := StaticBody3D.new()
	outer.name = "RoofSupport"
	outer.collision_mask = 0
	var shape := CollisionShape3D.new()
	shape.shape = roof.mesh.create_trimesh_shape()
	outer.add_child(shape)
	roof.add_child(outer)


func _triangle(s: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,outside: Vector3) -> void:
	var normal := (b-a).cross(c-a).normalized()
	var reverse := normal.dot(outside) > 0
	if not reverse:
		normal = -normal
	for v: Vector3 in ([a,c,b] if reverse else [a,b,c]):
		s.set_normal(normal)
		s.set_uv(Vector2(v.x,v.z))
		s.add_vertex(v)


func _cupola(parent: Node3D, at: Vector3) -> void:
	# Two small industrial roof lanterns, not an imitation of the real site's chapel.
	for spec: Array in [[1.95,1.95,1.16,0.55,&"Brick"], [2.28,0.52,1.72,1.92,&"Zinc"],
			[0.46,0.46,0.36,2.90,&"Stone"]]:
		var cyl := CylinderMesh.new()
		cyl.bottom_radius = spec[0]
		cyl.top_radius = spec[1]
		cyl.height = spec[2]
		cyl.radial_segments = 8
		cyl.rings = 0
		var mi := MeshInstance3D.new()
		mi.mesh = cyl
		mi.material_override = _materials[spec[4]]
		mi.position = at + Vector3.UP*float(spec[3])
		mi.visibility_range_end = 480.0
		parent.add_child(mi)
		# An octagonal solid below the cap also catches physical rain over its outline.
		var collider := CollisionShape3D.new()
		collider.name = "RoofLanternSupport"
		collider.shape = cyl.create_convex_shape()
		collider.position = mi.position
		_collision.add_child(collider, true)


func _plate(label:String, inscription:String, at:Vector3, scale_m:float) -> void:
	var plate := Label3D.new()
	plate.name = label
	plate.text = inscription
	plate.position = at
	plate.pixel_size = scale_m
	plate.font_size = 27
	plate.outline_size = 5
	plate.modulate = Color("#d8c6a6")
	plate.outline_modulate = Color("#3d302a")
	plate.visibility_range_end = 28
	add_child(plate)


func _furnish() -> void:
	# A shadowed, accessible waiting/guard hall; the yard remains under open sky.
	for z in [-24.6,-22,-19.5]:
		_part(&"Wood",Vector3(HALL_X,3.44,z),Vector3(6.46,0.28,0.18),1,Basis.IDENTITY,true)
	for x in [9.25,14.40]:
		_part(&"Wood",Vector3(x,0.47,-23.45),Vector3(0.53,0.12,2.45),1,Basis.IDENTITY,true)
		_box_collision("Bench",Vector3(x,0.27,-23.45),Vector3(0.51,0.54,2.45))
		for z in [-24.27,-22.63]:
			_part(&"Iron",Vector3(x,0.21,z),Vector3(0.44,0.42,0.09),1,Basis.IDENTITY,true)
	_part(&"Wood",Vector3(14.20,0.88,-19.85),Vector3(1.42,0.12,0.87),1,Basis.IDENTITY,true)
	_box_collision("LedgerDesk",Vector3(14.20,0.47,-19.85),Vector3(1.40,0.94,0.85))
	_part(&"Paper",Vector3(14.20,0.98,-19.85),Vector3(0.48,0.055,0.34),2,Basis.IDENTITY,true)
	_part(&"Iron",Vector3(12.55,2.27,-25.34),Vector3(0.16,0.27,0.34),1,Basis.IDENTITY,true)
	_part(&"Lamp",Vector3(12.55,2.41,-25.18),Vector3(0.17,0.25,0.15),1,Basis.IDENTITY,true)
	var glow:=OmniLight3D.new()
	glow.name = "GuardroomLamp"
	glow.position = Vector3(12.55,2.42,-25.05)
	glow.light_color = Color("#edb879")
	glow.light_energy = 0.92
	glow.omni_range = 5.45
	glow.shadow_enabled = false
	glow.distance_fade_enabled = true
	glow.distance_fade_begin = 20
	glow.distance_fade_length = 7
	_interior.add_child(glow)


func _physics_process(delta:float) -> void:
	_stream_time -= delta
	if _stream_time <= 0.0:
		_stream_time = 0.32
		_stream()


func _stream() -> void:
	if not is_instance_valid(_observer):
		_observer = get_tree().get_first_node_in_group(&"district_explorer") as Node3D
	if not is_instance_valid(_observer):
		return
	var loc := to_local(_observer.global_position)
	var distance := loc.distance_to(Vector3(0,1,-17))
	var active := distance < (GUARD_LEAVE if _guard_active else GUARD_ENTER)
	_interior.visible = loc.distance_to(Vector3(HALL_X,1,-22)) < 46
	if active == _guard_active:
		return
	_guard_active = active
	if active and _guards.get_child_count() == 0:
		_spawn_guard("YardWalker",false,[Vector2(-15,-9),Vector2(5,-9)])
		_spawn_guard("YardCorporal",false,[Vector2(5,-14),Vector2(14,-14)])
		_spawn_guard("YardDoorman",false,[Vector2(-3.9,-4.4)])
		_spawn_guard("HallOrderly",true,[Vector2(10.55,-20.3),Vector2(10.55,-24.3)])
		_spawn_guard("HallClerk",true,[Vector2(12.85,-23.8)])
	_guards.visible = active
	_guards.process_mode = Node.PROCESS_MODE_INHERIT if active else Node.PROCESS_MODE_DISABLED


func _spawn_guard(label:String, inside:bool, points:Array[Vector2]) -> void:
	var anchor := points[0]
	var npc:Citizen = GUARD.instantiate()
	npc.name = label
	npc.position = Vector3(anchor.x, FLOOR_Y+0.08, anchor.y)
	npc.outfit = Wardrobe.Outfit.SENTRY
	npc.citizen_type = Citizen.CitizenType.SOLDIER
	npc.retaliates = false
	npc.variation_seed = absi(hash(label))
	npc.crowd_lod = true
	npc.activity_radius = 62.0
	npc.open_itinerary = true
	npc.walk_speed = 1.17
	npc.wait_time = 1.8
	npc.coat_color = Color("#34433a")
	npc.waistcoat_color = Color("#753f36")
	npc.trousers_color = Color("#303735")
	if points.size() > 1:
		var route := Path3D.new()
		route.name = label+"Walk"
		route.curve = Curve3D.new()
		for p in points:
			route.curve.add_point(Vector3(p.x,FLOOR_Y,p.y))
		_guards.add_child(route)
		npc.route = route
		var heading := points[1]-points[0]
		npc.rotation.y = atan2(-heading.x,-heading.y)
	else:
		npc.rotation.y = PI*0.87
	npc.add_to_group(&"east_prison_guards")
	npc.add_to_group(&"east_prison_interior_guards" if inside else &"east_prison_yard_guards")
	_guards.add_child(npc)
