@tool
extends RefCounted

const Cadastre := preload("res://scripts/world/cadastral_blocks.gd")
const Geometry := preload("res://scripts/world/district_geometry.gd")
const Facades := preload("res://scripts/world/district_facades.gd")
const Passages := preload("res://scripts/world/petersburg_courtyards.gd")
const GROUP := &"perimeter_courtyards"
const ARCH_WIDTH := 6.38 # Outside faces of the two inherited masonry piers.
const PAVING_Y := 0.025

var _facades := Facades.new()
var _passages := Passages.new()


## Build on a surveyed parcel, with a walkable gate facing its street.
## Rectangle/square side order: N,E,S,W. Rhombus: NE,SE,SW,NW.
## All footprints and opening metadata use local XZ, including rotated plots.
func build(parent: Node3D, label: String, center: Vector2, size: Vector2, shape: StringName,
		gate_side: int, floors: int, tint: Color, paving: Material, yaw_degrees := 0.0,
		wing_depth := 3.0, grade := 0.0, outward_offsets := PackedVector2Array()) -> Node3D:
	if minf(size.x, size.y) < 10.0 or floors < 1 or gate_side < 0 or gate_side >= 4 \
			or shape not in [&"rectangle", &"square", &"rhombus"]:
		push_error("Invalid perimeter court: " + label)
		return null
	var half := size * 0.5
	if shape == &"square":
		half = Vector2.ONE * minf(half.x, half.y)
	# Concentric, parallel courtyard faces. A rhombus has four equal sides;
	# unlike a rotated rectangle, its two diagonals can differ in length.
	var inradius := half.x * half.y / half.length() if shape == &"rhombus" else minf(half.x, half.y)
	var depth := clampf(wing_depth, 1.4, inradius - 2.0)
	var inner_half := half * (1.0 - depth / inradius) if shape == &"rhombus" else half - Vector2.ONE * depth
	var outer := _outline(half, shape)
	var inner := _outline(inner_half, shape)
	var next := (gate_side + 1) % outer.size()
	var along := outer[gate_side].direction_to(outer[next])
	var inward := Vector2(-along.y, along.x)
	# Project the inner face midpoint, not the midpoint of the outer face:
	# on a skewed wing only this produces a normal, constant-width passage.
	var inside := (inner[gate_side] + inner[next]) * 0.5
	var outside := inside - inward * depth
	var room := minf(outer[gate_side].distance_to(outside), outside.distance_to(outer[next]))
	room = minf(room, inside.distance_to(inner[gate_side]))
	var vaulted := room >= ARCH_WIDTH * 0.5 + 0.55
	var gate_width := ARCH_WIDTH if vaulted else minf(3.2, 2.0 * (room - 0.22))
	if gate_width < 1.8: # A squeezed plot is not a traversable двор-колодец.
		push_error("Insufficient gate clearance: " + label)
		return null
	# Keep the well, arch, door locations and saved lot identities on the original
	# survey. Only the street-facing envelope takes up unused strips of the lot.
	var design := outer.duplicate()
	if not outward_offsets.is_empty():
		assert(outward_offsets.size() == outer.size())
		for i in outer.size():
			outer[i] += outward_offsets[i]
	var block := Geometry.group(parent, label, Vector3(center.x, grade, center.y))
	block.rotation_degrees.y = yaw_degrees
	Cadastre.admit(block,outer)
	block.add_to_group(GROUP)
	block.set_meta(&"court_shape", shape)
	block.set_meta(&"court_outer", outer)
	block.set_meta(&"court_survey", design)
	block.set_meta(&"court_inner", inner)
	block.set_meta(&"court_gate_outer", outside)
	block.set_meta(&"court_gate_inner", inside)
	block.set_meta(&"court_gate_outward", -inward)
	block.set_meta(&"court_gate_width", 2.0 * Passages.OPENING_HALF_WIDTH if vaulted else gate_width)
	var ends := along * (gate_width * 0.5)
	var height := 0.48 + 2.65 * floors
	for edge in outer.size():
		var j := (edge + 1) % outer.size()
		var wall := tint.lightened(0.028 * (edge % 3))
		if edge != gate_side:
			_wing(block, "Range%d" % edge, PackedVector2Array([outer[edge], outer[j],
					inner[j], inner[edge]]), height, floors, wall, [1, 3], design[edge], design[j])
		else:
			_wing(block, "GateWingA", PackedVector2Array([outer[edge], outside - ends,
					inside - ends, inner[edge]]), height, floors, wall, [1, 3] if vaulted else [3], design[edge], outside - ends)
			_wing(block, "GateWingB", PackedVector2Array([outside + ends, outer[j],
					inner[j], inside + ends]), height, floors, wall, [1, 3] if vaulted else [1], outside + ends, design[j])
	if vaulted:
		_passages.add_passage(block, "StreetArch", (outside + inside) * 0.5,
				rad_to_deg(atan2(inward.x, inward.y)), floors, depth)
	# Neither an enclosing bounding box nor a full roof: the well stays open
	# to the sky; the paving stops precisely at the gate and courtyard walls.
	if paving != null:
		_paving(block, paving, inner, PackedVector2Array([outside - ends,
				outside + ends, inside + ends, inside - ends]))
	Cadastre.make(block,inner,[Cadastre.gate("StreetGate",outside,inside,block.get_meta(&"court_gate_width"))],PAVING_Y,true)
	return block


func _outline(half: Vector2, shape: StringName) -> PackedVector2Array:
	if shape == &"rhombus":
		return PackedVector2Array([Vector2(0, -half.y), Vector2(half.x, 0),
				Vector2(0, half.y), Vector2(-half.x, 0)])
	return PackedVector2Array([Vector2(-half.x, -half.y), Vector2(half.x, -half.y),
			Vector2(half.x, half.y), Vector2(-half.x, half.y)])


func _wing(parent: Node3D, label: String, outline: PackedVector2Array, height: float,
		floors: int, tint: Color, party_edges: Array, first: Vector2, second: Vector2) -> void:
	var address_center := Rect2(first, Vector2.ZERO).expand(second).expand(outline[2]).expand(outline[3]).get_center()
	_facades.add_polygon_building(parent, label, outline, height, floors, tint,
			Color("#535955"), 1.08, [], -0.05, party_edges, 2, address_center)


func _paving(parent: Node3D, paving: Material, well: PackedVector2Array,
		passage: PackedVector2Array) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for quad: PackedVector2Array in [well, passage]:
		for i: int in [0, 1, 2, 0, 2, 3]:
			var p := quad[i]
			surface.set_normal(Vector3.UP)
			surface.add_vertex(Vector3(p.x, PAVING_Y, p.y))
	var mesh := surface.commit()
	Geometry.mesh_part(parent, "CourtPaving", Vector3.ZERO, mesh, paving)
	var body := StaticBody3D.new()
	body.name = "CourtPavingCollision"
	body.collision_mask = 0
	var collider := CollisionShape3D.new()
	collider.shape = mesh.create_trimesh_shape()
	body.add_child(collider)
	parent.add_child(body)
