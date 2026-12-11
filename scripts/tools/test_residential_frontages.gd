extends SceneTree
## Independently chosen points in the *added* strips, not just the original houses.
## Tests the real scene / collision world and all frontage centre lines, in metres.
const LOTS := {
	"LindenFountainCourt": [Vector2(119,-77),111.6,[Vector2(105,-78.8),Vector2(140.7,-78.8),Vector2(140.7,-35.05)]],
	"OrangeryLodgings": [Vector2(121,44),96.9,[Vector2(102.05,45.75),Vector2(144.95,45.75)]],
	"EastGardenStreetCourt": [Vector2(138.3,64),98.7,[Vector2(108.625,58.03),Vector2(108.625,69.625),Vector2(141.375,69.625),Vector2(141.375,58.03)]],
	"CompositorsCourt": [Vector2(185.1,63.8),21.,[Vector2(173.6,58.04),Vector2(187.25,62.9)]],
	"OuterRowCourt": [Vector2(82.65,1.8),32.24,[Vector2(88.65,-.25),Vector2(75.75,-.25),Vector2(75.75,11.55),Vector2(74.19,11.55)]],
	"MillionnayaLaneCourt": [Vector2(50,-158.7),30.75,[Vector2(44.05,-156.6),Vector2(54.95,-156.6)]],
	"WestBoundaryCourt": [Vector2(-82,-284),46.42,[Vector2(-87.25,-286.4),Vector2(-76.575,-286.4),Vector2(-76.575,-261.93)]],
	"SouthQuayCourt": [Vector2(82.65,68.9),30.38,[Vector2(74.25,70.65),Vector2(88.6,70.65)]],
}
const GATES := {"NorthMerchantCourt":Vector2(-10.8,-65.8),"MillionnayaLaneCourt":Vector2(43.8,-171.4),
		"EastGardenStreetCourt":Vector2(125,57.8),"CompositorsCourt":Vector2(166.20,57.8)}

var failures := 0
var count := 0
var problems := {}
var space: PhysicsDirectSpaceState3D
var omit: Array[RID] = []
var walker := PhysicsShapeQueryParameters3D.new()

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	change_scene_to_file("res://scenes/world/petersburg_district.tscn")
	await scene_changed
	await physics_frame
	await physics_frame
	space = (current_scene as Node3D).get_world_3d().direct_space_state
	for obj: CollisionObject3D in current_scene.find_children("*","CollisionObject3D",true,false):
		if not obj is StaticBody3D or obj is AnimatableBody3D: omit.append(obj.get_rid())
	var capsule := CapsuleShape3D.new()
	capsule.height=1.72
	capsule.radius=.32
	walker.shape=capsule
	walker.collision_mask=1
	walker.exclude=omit
	var total := 0.0
	for label: String in LOTS:
		var block := current_scene.get_node("ResidentialCourts/"+label) as Node3D
		var point: Vector2 = LOTS[label][0]
		var roof := ray(point,30,1)
		check(not roof.is_empty() and block.is_ancestor_of(roof.collider) and roof.position.y > 7,
				label + " full-height physical building in the former void")
		var area := polygon_area(block.get_meta(&"court_outer"))-polygon_area(block.get_meta(&"court_survey"))
		check(absf(area-float(LOTS[label][1]))<.03, label+" actual built-up area")
		total += area
		var walk: Array = LOTS[label][2]
		for i in range(1,walk.size()):
			var a:Vector2=walk[i-1]
			var b:Vector2=walk[i]
			var steps:=ceili(a.distance_to(b)/.28)
			for k in range(steps+1):
				var q:=a.lerp(b,float(k)/steps)
				var floor_hit:=ray(q,.65,-.3)
				var available:bool=not floor_hit.is_empty() and floor_hit.collider == block.get_node("FrontagePavementCollision")
				check(available,label+" sidewalk support",q,floor_hit)
				if available:
					walker.transform=Transform3D(Basis.IDENTITY,floor_hit.position+Vector3.UP*.89)
					check(space.intersect_shape(walker,1).is_empty(),label+" usable width",q)
	for label:String in GATES:
		var block:=current_scene.get_node("ResidentialCourts/"+label) as Node3D
		var n:Vector2=block.get_meta(&"court_gate_outward")
		var start:=Vector2(block.position.x,block.position.z) + Vector2(block.get_meta(&"court_gate_outer"))-n*.2
		var end:Vector2=GATES[label]
		var last_height:=INF
		for k in 81:
			var q:=start.lerp(end,k/80.0)
			var floor_hit:=ray(q,.65,-.3)
			check(not floor_hit.is_empty(),label+" graded gate not supported",q)
			if not floor_hit.is_empty():
				var h:float=floor_hit.position.y
				check(last_height==INF or absf(h-last_height)<.009,label+" abrupt step at gate",q)
				last_height=h
	var front_walks:=get_nodes_in_group(&"residential_front_walks")
	check(front_walks.size()==10,"one pavement batch per addressed site")
	var faces:=0
	var stone:Material=front_walks[0].material_override
	for walk:MeshInstance3D in front_walks:
		check(walk.mesh.get_surface_count()==1 and walk.material_override==stone and walk.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,"shared stone and no shadow")
		faces+=walk.mesh.get_faces().size()/3
	print("RESIDENTIAL FRONTAGES: %d expanded courts, +%.2f m2, %d shared-material patches, %d triangles, %d checks, %d failures."%[LOTS.size(),total,front_walks.size(),faces,count,failures])
	quit(int(failures>0))

func polygon_area(points:PackedVector2Array)->float:
	var doubled:=0.0
	for i in points.size(): doubled+=points[i].cross(points[(i+1)%points.size()])
	return absf(doubled)*.5

func ray(p:Vector2,y0:float,y1:float)->Dictionary:
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x,y0,p.y),Vector3(p.x,y1,p.y),1,omit))

func check(ok:bool,label:String,point:=Vector2.ZERO,hit:Dictionary={})->void:
	count+=1
	if not ok:
		failures+=1
		if not problems.has(label):
			printerr(label," at ",point, " ", hit.get("collider"))
			problems[label]=true
