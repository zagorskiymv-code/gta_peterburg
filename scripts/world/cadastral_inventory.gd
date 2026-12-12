@tool
extends RefCounted
## Existing authored compounds use the same portal/cell schema. Read dimensions
## from their real walls, paving and vaults rather than a second coordinate list.
const Infill:=preload("res://scripts/world/cadastral_infill.gd")
const G:=preload("res://scripts/world/district_geometry.gd")
const Cad:=preload("res://scripts/world/cadastral_blocks.gd")
const P:=preload("res://scripts/world/courtyard_partition.gd")
const Guard:=preload("res://scripts/world/protected_zones.gd")
const SITES:={
	"Infill/UrbanBlocks/WesternResidentialBlock":"WestCourt",
	"Infill/UrbanBlocks/MainStreetWesternBlock":"NevskyWellCourt",
	"Infill/UrbanBlocks/QuayRentalCourt":"InteriorCourt",
}
static func _clockwise(r:Rect2)->PackedVector2Array:
	return PackedVector2Array([r.position,Vector2(r.end.x,r.position.y),r.end,Vector2(r.position.x,r.end.y)])

static func _bounds(parent:Node3D,child:Node3D,points:PackedVector2Array)->Rect2:
	var rect:=Rect2()
	for i in points.size():
		var p:=parent.to_local(child.to_global(Vector3(points[i].x,0,points[i].y)))
		var q:=Vector2(p.x,p.z)
		rect=Rect2(q,Vector2.ZERO) if i==0 else rect.expand(q)
	return rect

static func authored(world: Node3D)->void:
	for path:String in SITES:
		var block:=world.get_node_or_null(NodePath(path)) as Node3D
		if not block:continue
		var floor_mesh:=block.get_node_or_null(NodePath(SITES[path])) as MeshInstance3D
		if not floor_mesh:continue
		var parcels:=Rect2()
		for h in block.get_children():
			if not h.has_meta(&"city_building"):continue
			var r=h.get_meta(&"city_building")
			var box:=_bounds(block,h,r.footprint)
			parcels=box if parcels.size==Vector2.ZERO else parcels.merge(box)
		if not Cad.admit(block,_clockwise(parcels)):continue
		var box:=floor_mesh.get_aabb()
		var floor:=_bounds(block,floor_mesh,_clockwise(Rect2(Vector2(box.position.x,box.position.z),Vector2(box.size.x,box.size.z))))
		var inner:=_clockwise(floor)
		var walk:=floor.get_center()
		var gates:Array=[]
		for child in block.get_children():
			if not child is Node3D or not child.has_node("VaultCollision"):continue
			# Shared-party-wall gates deliberately omit the redundant pair of
			# solid piers. The vault mesh and its collision define BOTH kinds.
			var vault:=child.get_node_or_null("BrickVault") as MeshInstance3D
			if not vault:continue
			var p:=Vector2(child.position.x,child.position.z)
			var dir:=Vector2(child.basis.z.x,child.basis.z.z).normalized()
			if dir.dot(walk-p)<0: dir=-dir
			var depth:float=vault.get_aabb().size.z*child.scale.z
			var outside:Vector2=p-dir*depth*0.5
			var inside:Vector2=p+dir*depth*0.5
			# Join the actual elevated public pavement rather than stating the
			# vertical collision edge of the sidewalk is a pedestrian station.
			var curb:=block.get_node_or_null("LinkStreetFootway" if child.name==&"LinkStreetArch" else "LaneEastFootway" if child.name==&"BaranovCourtArch" else "") as MeshInstance3D if child.name in [&"LinkStreetArch",&"BaranovCourtArch"] else null
			var station:=outside
			if curb:
				var upper:float=(curb.transform*curb.get_aabb()).end.y
				var bedding:=G.collider(block,"LegacyGateBedding",Vector3(outside.x,upper-0.048,outside.y),Vector3(3.0,0.10,0.32))
				bedding.rotation.y=atan2(dir.x,dir.y)
				station-=dir*0.40
			gates.append(Cad.gate(String(child.name),station,inside,3.6))
			inner=P.cut(inner,dir,inside.dot(dir),false)
		if inner.size()>=3 and not gates.is_empty():
			var grade:=block.to_local(floor_mesh.to_global(Vector3(0,box.end.y,0))).y
			Cad.make(block,inner,gates,grade,false)

static func finalize(world:Node3D)->void:
	authored(world)
	Infill.build(world)
	# Freeze keys AFTER 18 predecessor remaps. Expose houses, lots and original
	# gate counts for the Lab and comparison, never introduce another registry.
	for block:Node3D in world.get_tree().get_nodes_in_group(&"ap4_city_block"):
		if not world.is_ancestor_of(block):continue
		var households:Array[Dictionary]=[]
		for h in block.get_children():
			if not h.has_meta(&"city_building"):continue
			var r=h.get_meta(&"city_building")
			households.append({"id":r.id,"polygon":Cad.outline(h,r.footprint),"has_entry":r.has_main_entrance,"entry":r.main_entrance})
		block.set_meta(&"ap4_households",households)
		block.set_meta(&"ap4_before_courts",1)
