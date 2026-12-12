@tool
extends RefCounted
## A return wing belongs to the existing household (not a fictitious new
## address). Its vaulted tunnel uses the same visible/physical/audio module
## as our street arches. Its two closed ends never span the open courtyard.
const P := preload("res://scripts/world/courtyard_partition.gd")
const G := preload("res://scripts/world/district_geometry.gd")
const Arches := preload("res://scripts/world/petersburg_courtyards.gd")
const Finishes := preload("res://scripts/world/district_surfaces.gd")
const H := 5.78 # two modest service storeys, less than the surrounding houses
var arches := Arches.new()
var brick := Finishes.brick(Color("#967662"))
var metal := G.solid_material(Color("#545956"))

func build(block: Node3D, short_id: String, data: Dictionary) -> void:
	var range_root := G.group(block,short_id)
	range_root.set_meta(&"ap4_frontages",true)
	var n: Vector2 = data.n
	var pivot := G.group(range_root,"PassageModule",Vector3(data.mid.x,0,data.mid.y))
	pivot.rotation.y = atan2(n.x,n.y)
	pivot.scale.x = float(data.span) / P.ARCH_SPAN
	arches.add_passage(pivot,"CrossArch",Vector2.ZERO,0,2,P.HALF_DEPTH*2.0)
	var index := 0
	for outline: PackedVector2Array in [data.left,data.right]:
		if outline.size()<3 or P.area(outline)<0.001: continue
		_end(range_root,outline,index)
		index+=1

func _end(parent: Node3D, polygon: PackedVector2Array, index: int) -> void:
	var wall := SurfaceTool.new()
	var roof := SurfaceTool.new()
	wall.begin(Mesh.PRIMITIVE_TRIANGLES)
	roof.begin(Mesh.PRIMITIVE_TRIANGLES)
	var order := Geometry2D.triangulate_polygon(polygon)
	for i in polygon.size():
		var a := Vector3(polygon[i].x,-0.05,polygon[i].y)
		var b := Vector3(polygon[(i+1)%polygon.size()].x,-0.05,polygon[(i+1)%polygon.size()].y)
		var top := Vector3.UP*H
		for point: Vector3 in [a,b,b+top,a,b+top,a+top]:
			wall.add_vertex(point)
	for k in range(0,order.size(),3):
		for j in [0,1,2]:
			var p := polygon[order[k+j]]
			roof.add_vertex(Vector3(p.x,H-0.05,p.y))
	wall.generate_normals()
	roof.generate_normals()
	var shell := wall.commit()
	var body := StaticBody3D.new()
	body.name = "ServiceWingCollision%d"%index
	body.collision_mask=0
	var points := PackedVector3Array()
	for p in polygon:
		points.append(Vector3(p.x,-0.05,p.y))
		points.append(Vector3(p.x,H-0.05,p.y))
	var solid := ConvexPolygonShape3D.new()
	solid.points=points
	var shape := CollisionShape3D.new()
	shape.shape=solid
	body.add_child(shape)
	parent.add_child(body)
	# Keep the stable physics paths; each detached masonry half contributes only
	# its own exact wall & roof to the distant tile. Never merge across a gate.
	var section := G.group(parent,"UnaddressedServiceWing%d"%index)
	section.set_meta(&"ap4_service_shell",true)
	section.set_meta(&"plan_polygon",polygon)
	section.add_to_group(&"ap4_service_shells")
	G.mesh_part(section,"ServiceBrick",Vector3.ZERO,shell,brick)
	G.mesh_part(section,"ServiceMetalRoof",Vector3.ZERO,roof.commit(),metal)
