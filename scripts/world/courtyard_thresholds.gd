@tool
extends RefCounted

## The old east-west entrance paving in the Neva court is a raised island.
## New north-south movement reaches its long edges for the first time. Bevel
## those two lips onto the actual court floor only, never modify the original
## pavement/road or place a plate across the open street outside the block.
const Geometry:=preload('res://scripts/world/district_geometry.gd')
const Guard:=preload('res://scripts/world/protected_zones.gd')
const Profiles:=preload('res://scripts/world/street_profiles.gd')
static func neva(world:Node3D,courts:Array[Dictionary],parent:Node3D)->int:
	var strip:=world.get_node_or_null('QuayAndCourtyardRoutes/CourtyardWalkToCanal/QuayArchApproach') as MeshInstance3D
	if not strip:return 0
	var bounds:=strip.global_transform*strip.get_aabb();var n:=0
	var floor_areas:Array[Dictionary]=[];var included:={}
	for c:Dictionary in courts:
		if c.block_id!='NevaHexagonalCourt':continue
		floor_areas.append({"grade":c.grade,"polygon":c.polygon})
		# The transverse range is not part of either yard polygon. Include
		# the inside of its real arched void, never the surrounding masonry.
		for gate:Dictionary in c.gates:
			if gate.external or included.has(gate.id):continue
			included[gate.id]=true
			var a:Vector2=gate.inner;var b:Vector2=gate.outer;var offset:=a.direction_to(b).orthogonal()*(float(gate.width)*.5-.06)
			floor_areas.append({"grade":c.grade,"polygon":PackedVector2Array([a-offset,b-offset,b+offset,a+offset])})
	for c:Dictionary in floor_areas:
		var h:=bounds.end.y-float(c.grade);if h<=.015 or h>.15:continue
		var run:=maxf(.65,h*12)
		for side:int in [-1,1]:
			var line:=bounds.position.z if side==-1 else bounds.end.z
			var rect:=Rect2(bounds.position.x,minf(line,line+side*run),bounds.size.x,run)
			for polygon in Geometry2D.intersect_polygons(c.polygon,Profiles.rectangle(rect)):
				if polygon.size()<3 or not Guard.allows_polygon(polygon):continue
				var ids:=Geometry2D.triangulate_polygon(polygon);if ids.size()<3:continue
				var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
				for j in range(0,ids.size(),3):
					var face:=PackedVector3Array()
					for k in 3:
						var p:Vector2=polygon[ids[j+k]];face.append(Vector3(p.x,lerpf(bounds.end.y,float(c.grade),clampf(absf(p.y-line)/run,0,1)),p.y))
					if (face[1]-face[0]).cross(face[2]-face[0]).y>0:face.reverse()
					for v in face:st.add_vertex(v)
				st.generate_normals();var mesh:=st.commit();var part:=Geometry.mesh_part(parent,'SplayedGraniteSill',Vector3.ZERO,mesh,strip.material_override);part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				var body:=StaticBody3D.new();body.name='SplayedSillCollision';body.collision_mask=0;var shape:=CollisionShape3D.new();shape.shape=mesh.create_trimesh_shape();body.add_child(shape);parent.add_child(body,true);n+=1
	return n
