@tool
extends RefCounted

const Geometry := preload("res://scripts/world/district_geometry.gd")

## Authored exterior growth, in original survey-corner order. No RNG, new
## addresses, thresholds moved into the street, or shrinking a court garden.
static func outward_offsets(label: String) -> PackedVector2Array:
	var zero := Vector2.ZERO
	match label:
		"LindenFountainCourt": return PackedVector2Array([Vector2(0,-3.1),Vector2(0,-3.1),zero,zero])
		"OrangeryLodgings": return PackedVector2Array([zero,zero,Vector2(0,2.55),Vector2(0,2.55)])
		"EastGardenStreetCourt": return PackedVector2Array([Vector2(-4.7,0),Vector2(4.7,0),Vector2(4.7,0),Vector2(-4.7,0)])
		"CompositorsCourt": return PackedVector2Array([zero,Vector2(4,0),zero,zero])
		"OuterRowCourt": return PackedVector2Array([Vector2(0,-2.6),Vector2(0,-2.6),zero,zero])
		"MillionnayaLaneCourt": return PackedVector2Array([zero,zero,Vector2(0,3),Vector2(0,3)])
		"WestBoundaryCourt": return PackedVector2Array([Vector2(0,-4.4),Vector2(0,-4.4),zero,zero])
		"SouthQuayCourt": return PackedVector2Array([zero,zero,Vector2(0,2.45),Vector2(0,2.45)])
	return PackedVector2Array()

## Surveyed in world XZ. Flush, non-overlapping strips reuse the district stone
## and cost only one surface and one static collider per block, not per slab.
var _triangles: PackedVector3Array

func add_pavement(block: Node3D, stone: Material) -> void:
	_triangles.clear()
	match String(block.name):
		"LindenFountainCourt":
			_rect(104,-79.50,141.4,-78.10,0.025)
			_rect(140,-78.10,141.4,-39,0.025)
			_quad(Vector3(140,.025,-39),Vector3(141.4,.025,-39),Vector3(141.4,.045,-35),Vector3(140,.045,-35))
		"OrangeryLodgings":
			# Connects both lane edges, without overlaying either carriageway.
			_rect(102,45.05,145,46.45,0.006)
		"EastGardenStreetCourt":
			_rect(107.95,58,109.3,69,0.031)
			_rect(140.7,58,142.05,69,0.031)
			_rect(107.95,69,142.05,70.25,0.031)
			_gate_to_z(block,58,0.031)
		"CompositorsCourt":
			# A mitred corner at the NE facade, with a square end on SouthStreetWalk.
			_quad(Vector3(172,.031,58),Vector3(174.8,.031,58),Vector3(188.42,.031,62.47),Vector3(188,.031,63.75))
			_tri(Vector3(172,.031,58),Vector3(188,.031,63.75),Vector3(172,.031,58.5))
			_gate_to_z(block,58,0.031)
		"OuterRowCourt":
			_rect(75.05,-0.95,88.85,.45,.025)
			_rect(75.05,.45,76.45,10.55,.025)
			_quad(Vector3(74.15,.043,10.55),Vector3(76.45,.025,10.55),Vector3(76.45,.025,12.55),Vector3(74.15,.043,12.55))
		"MillionnayaLaneCourt":
			_rect(44,-157.4,55.075,-155.8,0.0)
			_gate_to_x(block,44,0.0)
		"WestBoundaryCourt":
			_rect(-87.675,-287.10,-76.025,-285.70,.025)
			# Narrowest site: 1.10 m clear between two historic masonry blocks.
			_rect(-77.125,-285.70,-76.025,-261.90,.025)
		"SouthQuayCourt":
			_rect(74.2,69.95,88.85,71.35,.043)
		"IsaacGardenLaneCourt":
			# The opposite side adjoins Isaac Garden and the cross-street.
			# Only improve access here; do not extend buildings into either.
			_rect(-12.55,-91.35,-11.2,-86.70,.025)
			_gate_to_x(block,-11,.087)
		"NorthMerchantCourt":
			_gate_to_x(block,-11,.087)
		_: return
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for v in _triangles:
		surface.set_normal(Vector3.UP)
		surface.add_vertex(v - block.position)
	var mesh := surface.commit()
	var walk := Geometry.mesh_part(block, "FrontagePavement", Vector3.ZERO, mesh, stone)
	walk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	walk.add_to_group(&"residential_front_walks")
	var body := StaticBody3D.new()
	body.name = "FrontagePavementCollision"
	body.collision_mask = 0
	var collider := CollisionShape3D.new()
	collider.shape = mesh.create_trimesh_shape()
	body.add_child(collider)
	block.add_child(body)

func _rect(x0: float,z0: float,x1: float,z1: float,y: float) -> void:
	_quad(Vector3(x0,y,z0),Vector3(x1,y,z0),Vector3(x1,y,z1),Vector3(x0,y,z1))

func _gate_to_x(block: Node3D, street_x: float, y: float) -> void:
	var local: Vector2 = block.get_meta(&"court_gate_outer")
	var p := Vector2(block.position.x,block.position.z) + local
	_quad(Vector3(p.x,.025,p.y-1),Vector3(street_x,y,p.y-1),Vector3(street_x,y,p.y+1),Vector3(p.x,.025,p.y+1))

func _gate_to_z(block: Node3D, street_z: float, y: float) -> void:
	var local: Vector2 = block.get_meta(&"court_gate_outer")
	var outward: Vector2 = block.get_meta(&"court_gate_outward")
	var p := Vector2(block.position.x,block.position.z) + local
	var a := p + outward.orthogonal()
	var b := p - outward.orthogonal()
	# Clip EACH side against the straight edge of the old pavement; the
	# rhombus entrance is not perpendicular to it. Never cover that pavement.
	var end_a := a + outward * ((street_z-a.y)/outward.y)
	var end_b := b + outward * ((street_z-b.y)/outward.y)
	_quad(Vector3(a.x,.025,a.y),Vector3(b.x,.025,b.y),Vector3(end_b.x,y,end_b.y),Vector3(end_a.x,y,end_a.y))

func _quad(a: Vector3,b: Vector3,c: Vector3,d: Vector3) -> void:
	_tri(a,b,c)
	_tri(a,c,d)

func _tri(a: Vector3,b: Vector3,c: Vector3) -> void:
	# Godot fronts are clockwise as seen from above.
	if (b-a).cross(c-a).y > 0.0:
		_triangles.append_array(PackedVector3Array([a,c,b]))
	else:
		_triangles.append_array(PackedVector3Array([a,b,c]))
