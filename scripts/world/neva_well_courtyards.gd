@tool
extends RefCounted

const Cadastre := preload("res://scripts/world/cadastral_blocks.gd")
const Geometry = preload("res://scripts/world/district_geometry.gd")
const Facades = preload("res://scripts/world/district_facades.gd")
const Courtyards = preload("res://scripts/world/petersburg_courtyards.gd")
const LAMP := preload("res://scenes/world/props/gas_lamp.tscn")
const ARCH_HALF_SPAN := 3.19


func build(parent: Node3D, paving: Material, stone: Material) -> void:
	var district := Geometry.group(parent, "NevaWellCourtyards")
	var facades := Facades.new()
	var arches := Courtyards.new()
	for span: Vector2 in [Vector2(-87.5, -68), Vector2(-62, -32), Vector2(-22, -0.5),
			Vector2(3.1, 18), Vector2(24, 55), Vector2(62, 70.2), Vector2(73.8, 86)]:
		Geometry.box(district, "InlandFootway", Vector3(-61.35, -0.044, (span.x + span.y) * 0.5),
				Vector3(1.7, 0.2, span.y - span.x), stone, true)
	# Paired contours run clockwise in plan, from the north-west corner.
	_court(district, facades, arches, "IsaacSquareCourt", -87.0,
			PackedVector2Array([Vector2(0, 0), Vector2(15, 0), Vector2(15, 18.5), Vector2(0, 18.5)]),
			PackedVector2Array([Vector2(4, 5), Vector2(11, 5), Vector2(11, 12), Vector2(4, 12)]),
			{1: 8.5}, 4, Color("#c4b598"), paving)
	_court(district, facades, arches, "MarketTrapezoidCourt", -61.5,
			PackedVector2Array([Vector2(0, 0), Vector2(14, 2), Vector2(15, 28), Vector2(0, 28)]),
			PackedVector2Array([Vector2(4, 5), Vector2(9, 6), Vector2(11, 23), Vector2(4, 23)]),
			{3: 14.0}, 3, Color("#c19a84"), paving)
	_court(district, facades, arches, "NevaHexagonalCourt", -21,
			PackedVector2Array([Vector2(0, 0), Vector2(11, 0), Vector2(15, 5),
				Vector2(15, 38), Vector2(4, 38), Vector2(0, 34)]),
			PackedVector2Array([Vector2(4, 5), Vector2(8, 5), Vector2(11, 10),
				Vector2(11, 33), Vector2(7, 33), Vector2(4, 29)]),
			{2: 22.3, 5: 22.3}, 4, Color("#adb8a4"), paving)
	_court(district, facades, arches, "MerchantPentagonalCourt", 24.5,
			PackedVector2Array([Vector2(0, 0), Vector2(15, 0), Vector2(15, 25),
				Vector2(10, 30), Vector2(0, 30)]),
			PackedVector2Array([Vector2(4, 4), Vector2(11, 4), Vector2(11, 22),
				Vector2(8, 25), Vector2(4, 25)]),
			{1: 8.15}, 3, Color("#d0b38b"), paving)
	_court(district, facades, arches, "WorkshopOctagonalCourt", 62.5,
			PackedVector2Array([Vector2(2, 0), Vector2(13, 0), Vector2(15, 2), Vector2(15, 20),
				Vector2(13, 23), Vector2(2, 23), Vector2(0, 20), Vector2(0, 2)]),
			PackedVector2Array([Vector2(5, 4), Vector2(9, 4), Vector2(11, 6), Vector2(11, 17),
				Vector2(9, 19), Vector2(5, 19), Vector2(4, 17), Vector2(4, 6)]),
			{2: 9.5, 6: 9.5}, 4, Color("#b5a69a"), paving)


func _court(parent: Node3D, facades: RefCounted, arches: RefCounted, title: String, north: float,
		outer: PackedVector2Array, inner: PackedVector2Array, gates: Dictionary,
		floors: int, tint: Color, paving: Material) -> void:
	var court := Geometry.group(parent, title, Vector3(-77.2, 0, north))
	Cadastre.admit(court,outer)
	var actual_gates: Array[Dictionary]=[]
	var height := 0.48 + floors * 2.65
	var roof := Color("#555d5d")
	var min_z := outer[0].y
	var max_z := outer[0].y
	for point in outer:
		min_z = minf(min_z, point.y)
		max_z = maxf(max_z, point.y)
	# Keep the courtyard and every arch on the same paving level.
	Geometry.box(court, "CourtPaving", Vector3(7.5, -0.075, (min_z + max_z) * 0.5),
			Vector3(15, 0.2, max_z - min_z), paving, true)
	for edge in outer.size():
		var next := (edge + 1) % outer.size()
		var a := outer[edge]
		var b := outer[next]
		var c := inner[next]
		var d := inner[edge]
		var wall_color := tint.lightened(0.035 * (edge % 3))
		if title=="NevaHexagonalCourt" and edge in [0,3] and court.has_meta(&"ap4_parcel"):
			var public_street: MeshInstance3D
			if edge==0:
				var world: Node = parent
				while world!=null and not world.has_node("Streets/CrossStreet"): world=world.get_parent()
				if world: public_street=world.get_node("Streets/CrossStreet") as MeshInstance3D
			else:
				public_street=parent.get_node_or_null("../NewStreets/MerchantCourtCrossStreet") as MeshInstance3D
			var new_gate:=_public_arcade(court,facades,arches,public_street,a,b,c,d,
				floors,wall_color,paving)
			if not new_gate.is_empty():
				actual_gates.append(new_gate)
				continue
		if not gates.has(edge):
			facades.add_polygon_building(court, "Range", PackedVector2Array([a, b, c, d]),
					height, floors, wall_color, roof, 1.35)
			continue
		# Arch-bearing walls run north-south, with parallel inner and outer faces.
		var z: float = gates[edge]
		actual_gates.append(Cadastre.gate("StreetGate%d"%edge,Vector2(a.x,z),Vector2(d.x,z),3.6))
		var offset := signf(b.y - a.y) * ARCH_HALF_SPAN
		var first := z - offset
		var last := z + offset
		facades.add_polygon_building(court, "GateWing", PackedVector2Array([
			a, Vector2(a.x, first), Vector2(d.x, first), d]), height, floors, wall_color, roof, 1.35)
		facades.add_polygon_building(court, "GateWing", PackedVector2Array([
			Vector2(b.x, last), b, c, Vector2(c.x, last)]), height, floors, wall_color, roof, 1.35)
		arches.add_passage(court, "CourtArch", Vector2((a.x + d.x) * 0.5, z),
				90 if a.x > d.x else -90, floors, absf(a.x - d.x))
		# Extend the courtyard paving to the road on both sides of the parcel.
		var entry_x := 15.85 if a.x > d.x else -0.65
		Geometry.box(court, "CourtEntry", Vector3(entry_x, -0.075, z),
				Vector3(1.7 if a.x > d.x else 1.3, 0.2, 3.6), paving, true)
	var lamp := LAMP.instantiate() as Node3D
	lamp.position = Vector3(8.7, 0.025, inner[0].y + 0.85)
	court.add_child(lamp)
	Cadastre.make(court,inner,actual_gates,0.025,false)

## Connect the ends of the deep river parcel to TWO DIFFERENT surveyed streets.
## The ancestral doorless range keeps its original ID/identity centre. Only the
## brickwork on either side of the new opening is solid. Leave the old range
## alone if the target public road has been moved out of reach.
func _public_arcade(court: Node3D,facades: RefCounted,arches: RefCounted,road: MeshInstance3D,
		a: Vector2,b: Vector2,c: Vector2,d: Vector2,floors: int,tint: Color,paving: Material)->Dictionary:
	if not road: return {}
	var along:=a.direction_to(b)
	var n:=Vector2(-along.y,along.x)
	var inside:=(c+d)*0.5
	var outside:=inside-n*absf((inside-a).dot(n))
	var road_bounds:=road.global_transform*road.get_aabb()
	var at:=court.to_global(Vector3(outside.x,0,outside.y))
	if at.x<=road_bounds.position.x or at.x>=road_bounds.end.x: return {}
	var seam:=court.to_local(Vector3(at.x,road_bounds.end.y,
		road_bounds.end.z if n.y>0 else road_bounds.position.z))
	var approach:=Vector2(seam.x,seam.z)
	if (outside-approach).dot(n)<0.0 or outside.distance_to(approach)>1.30: return {}
	var span:=minf(c.distance_to(d)-0.6,6.38)
	if span*3.6/6.38<1.8: return {}
	var ends:=along*span*0.5
	var original_bounds:=Rect2(a,Vector2.ZERO).expand(b).expand(c).expand(d)
	var height:=0.48+floors*2.65
	facades.add_polygon_building(court,"Range",PackedVector2Array([a,outside-ends,inside-ends,d]),
		height,floors,tint,Color("#555d5d"),1.35,[],-0.05,[1,3],-1,original_bounds.get_center())
	var label:="NorthCrossReturn" if n.y>0 else "SouthCrossReturn"
	facades.add_polygon_building(court,label,PackedVector2Array([outside+ends,b,c,inside+ends]),
		height,floors,tint,Color("#555d5d"),1.35,[],-0.05,[1,3])
	var mid:=(inside+outside)*0.5
	var portal:=Geometry.group(court,label+"Arc",Vector3(mid.x,0,mid.y))
	portal.rotation.y=atan2(n.x,n.y)
	portal.scale.x=span/6.38
	portal.set_meta(&"ap4_frontages",true)
	arches.add_passage(portal,"PublicArch",Vector2.ZERO,0,floors,inside.distance_to(outside))
	var width:=span*3.6/6.38
	# On the north street the old flagstones already pass through the facade
	# plane. Meet their back edge, not the carriageway: do not double-pave the
	# sidewalk or leave its 27 mm lip across the new route.
	var gate_start:=approach
	var ramp_start:=approach
	var ramp_end:=outside
	var start_height:=seam.y
	if n.y>0:
		for item in road.get_parent().get_children():
			if not item is MeshInstance3D or not String(item.name).begins_with("CrossStreetFlagstones"): continue
			var curb:AABB=item.global_transform*item.get_aabb()
			if at.x<=curb.position.x or at.x>=curb.end.x or at.z<=curb.position.z or at.z>=curb.end.z: continue
			var tip:=court.to_local(Vector3(at.x,curb.end.y,curb.end.z))
			var walk:=court.to_local(Vector3(at.x,curb.end.y,curb.get_center().z))
			gate_start=Vector2(walk.x,walk.z)
			ramp_start=Vector2(tip.x,tip.z)
			ramp_end=ramp_start+n*0.85
			start_height=tip.y
			break
	var apron:=Rect2(Vector2(ramp_start.x-width*0.5,minf(ramp_start.y,ramp_end.y)),
		Vector2(width,absf(ramp_start.y-ramp_end.y)))
	var delta:=ramp_end-ramp_start
	Geometry.graded_surface(court,label+"Entry",apron,Vector2i.ONE,
		func(p:Vector2)->float: return lerpf(start_height,0.025,(p-ramp_start).dot(delta)/delta.length_squared()),paving)
	for lip:Vector2 in [ramp_start,ramp_end]:
		var y:=start_height if lip==ramp_start else 0.025
		Geometry.collider(court,label+"Bedding",Vector3(lip.x,y-0.048,lip.y),Vector3(width-0.08,0.10,0.18))
	return Cadastre.gate(String(road.name),gate_start,inside,width)
