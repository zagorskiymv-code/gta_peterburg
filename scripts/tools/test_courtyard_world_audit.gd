extends SceneTree

## Compare the shipped world, not a feature-only fixture. -- baseline suppresses
## only the expectation of new courtyards, never the existing landmark checks.
const PROTECTED := {
	"Landmarks/SaintIsaacsCathedral": Vector3(-48.2,0,-145.6),
	"Landmarks/PalaceSquare": Vector3(17,0,-222),
	"Landmarks/PalaceSquare/AlexanderColumn": Vector3(17,0,-220),
	"Landmarks/WinterPalace": Vector3(17,0,-271),
	"Landmarks/NewHermitage": Vector3(78,0,-278),
	"Landmarks/SaintIsaacGarden": Vector3(-49,0,-93)
}
const PAVING := preload("res://materials/cobblestone.gdshader")
const ROAD_WORDS := ["lane","road","street","approach","drive","junction","link","bend","main","carriageway"]
const PLAZA := Rect2(-36.0, -258.5, 106.0, 73.0)
var failed := 0
var checks := 0
var world: Node3D
var space: PhysicsDirectSpaceState3D
var omit: Array[RID] = []
var inner_rays := 0
var gates := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var baseline := "baseline" in OS.get_cmdline_user_args()
	change_scene_to_file(ProjectSettings.get_setting("application/run/world_scene"))
	await scene_changed
	world = current_scene
	await physics_frame
	await physics_frame
	space = world.get_world_3d().direct_space_state
	for obj in world.find_children("*", "CollisionObject3D", true, false):
		if not obj is StaticBody3D or obj is AnimatableBody3D:
			omit.append((obj as CollisionObject3D).get_rid())
	for path in PROTECTED:
		var anchor := world.get_node_or_null(NodePath(path)) as Node3D
		_expect(anchor != null and anchor.global_position.distance_to(PROTECTED[path]) < 0.015, "protected landmark " + path)
	# Uniform physical skyline signature over the entire Palace Square. Compile
	# against the millimetre baseline from 540faa4. Rounding directly to cm makes
	# two coplanar supports at 15 mm hash as 1/2 cm depending on hit order.
	var plaza_data := PackedStringArray()
	for x in range(-35, 70, 2):
		for z in range(-257, -185, 2):
			var top := _ray(Vector3(x,85,z),Vector3(x,-2,z))
			plaza_data.append("void" if top.is_empty() else str(roundi(float(top.position.y) * 1000.0)))
	var plaza_hash := ",".join(plaza_data).sha256_text()
	_expect(plaza_hash == "7204ef4fde2cfd70cdd785675f2961745094922c514684a7b137771e9a9ca1ef", "Palace Square physical skyline matches 1,908 baseline samples")
	print("PALACE_SQUARE anchors=", PROTECTED.size()," samples=",plaza_data.size()," top_mm_sha256=",plaza_hash)
	var kinds := {}
	var places := PackedStringArray()
	var blocks := get_nodes_in_group(&"perimeter_courtyards")
	for item in blocks:
		var block := item as Node3D
		if not world.is_ancestor_of(block):
			continue
		var shape := String(block.get_meta(&"court_shape"))
		kinds[shape] = int(kinds.get(shape,0)) + 1
		var inner: PackedVector2Array = block.get_meta(&"court_inner")
		var outer: PackedVector2Array = block.get_meta(&"court_outer")
		_expect(inner.size() == 4 and outer.size() == 4, "%s polygon contours" % block.name)
		if inner.size() != 4 or outer.size() != 4:
			continue
		_check_shape(block, shape, inner)
		var centroid := (inner[0]+inner[1]+inner[2]+inner[3])*0.25
		var check_points: Array[Vector2] = [centroid]
		for v in inner:
			check_points.append(centroid.lerp(v,0.44))
		for q in check_points:
			var p := block.to_global(Vector3(q.x,0,q.y))
			var up := _ray(p+Vector3.UP*2.0,p+Vector3.UP*65.0)
			var floor_hit := _ray(p+Vector3.UP*1.7,p-Vector3.UP*0.6)
			_expect(up.is_empty() and not floor_hit.is_empty() and floor_hit.normal.y>0.85,
					"%s open sky and support at %s" % [block.name,p])
			inner_rays += 1
		for i in 4:
			var a := block.to_global(Vector3(outer[i].x,0,outer[i].y))
			var b := block.to_global(Vector3(outer[(i+1)%4].x,0,outer[(i+1)%4].y))
			for j in 17:
				var p := a.lerp(b, j/16.0)
				_expect(not PLAZA.has_point(Vector2(p.x,p.z)), "%s borders Palace Square" % block.name)
		var gate_1: Vector2 = block.get_meta(&"court_gate_outer")
		var gate_2: Vector2 = block.get_meta(&"court_gate_inner")
		var outward: Vector2 = block.get_meta(&"court_gate_outward")
		var side := Vector2(-outward.y,outward.x).normalized()
		var opens := true
		for offset: float in [-0.38,0.,0.38]:
			var ga := gate_1 + outward*0.42 + side*offset
			var gb := gate_2 - outward*0.42 + side*offset
			for elevation: float in [0.30,1.00,1.72]:
				var pa := block.to_global(Vector3(ga.x,elevation,ga.y))
				var pb := block.to_global(Vector3(gb.x,elevation,gb.y))
				if not _ray(pa,pb).is_empty():
					opens=false
			for step in 7:
				var q := ga.lerp(gb,step/6.)
				var pp := block.to_global(Vector3(q.x,0,q.y))
				if _ray(pp+Vector3.UP*.70,pp-Vector3.UP*.65).is_empty():
					opens=false
		_expect(opens, "%s gate fits pedestrian plus continuous support" % block.name)
		if opens: gates+=1
		places.append("%s:%s@%.1f,%.1f" % [block.name,shape,block.global_position.x,block.global_position.z])
	_check_street_clearance()
	if not baseline:
		for kind in ["rectangle","square","rhombus"]:
			_expect(int(kinds.get(kind,0))>0,"at least one " + kind + " real open courtyard")
	print("COURTYARD_SITE_AUDIT kinds=",kinds," open_sky_checks=",inner_rays," accessible_gates=",gates," sites=",";".join(places))
	print("COURTYARD WORLD AUDIT ", checks," checks, ",failed," failures")
	quit(int(failed>0))

# Independently query static obstacles at vehicle/pedestrian height on actual
# paved rectangular road meshes, not at the ground surface beneath a wall.
# The separate city surface test checks curving roads, bridge and water holes.
func _check_street_clearance() -> void:
	var probe := PhysicsPointQueryParameters3D.new()
	probe.collision_mask=1
	probe.exclude=omit
	var sites:=0
	var count:=0
	var obstructions:=0
	var examples:=PackedStringArray()
	# Inventory from the unmodified main, independent of the shader applied by
	# AP4. A missing or renamed original strip must fail even if others pass.
	var surveyed:Array=JSON.parse_string(FileAccess.get_file_as_string("res://scripts/tools/fixtures/ap4_legacy_road_strips.json")).strips
	var sampled:={}
	_expect(surveyed.size()==59,"all original surveyed carriageways in fixture")
	for obj in world.find_children("*","MeshInstance3D",true,false):
		var mesh:=obj as MeshInstance3D
		if not mesh.mesh is BoxMesh or "BackgroundCity" in str(mesh.get_path()): continue
		var m:=mesh.material_override as ShaderMaterial
		var path:=str(world.get_path_to(mesh))
		if (not m or m.shader!=PAVING) and not surveyed.has(path): continue
		var name_matches:=false
		for word: String in ROAD_WORDS:
			if str(mesh.name).to_lower().contains(word): name_matches=true;break
		if not name_matches: continue
		var bounds:=mesh.get_aabb()
		var width_x:=mesh.global_basis.x.length()*bounds.size.x
		var width_z:=mesh.global_basis.z.length()*bounds.size.z
		if (mesh.global_transform*bounds).end.y>0.8 or minf(width_x,width_z)<1.5: continue
		sampled[path]=true
		sites+=1
		var along_x:=width_x>width_z
		var length:=maxf(width_x,width_z)
		var steps:=maxi(1,ceili(length/0.75))
		for k in steps:
			var along:=(k+0.5)/steps-0.5
			for lateral:float in [-0.46,-0.23,0.0,0.23,0.46]:
				var p:=bounds.get_center()
				p.x+=(along if along_x else lateral)*bounds.size.x
				p.z+=(lateral if along_x else along)*bounds.size.z
				p.y=bounds.end.y
				probe.position=mesh.to_global(p)+Vector3.UP*0.9
				for hit in space.intersect_point(probe):
					var branch:=hit.collider as Node
					while branch and branch!=world:
						if branch.is_in_group(&"perimeter_courtyards") or branch.is_in_group(&"ap4_city_block"):
							obstructions+=1
							if examples.size()<8: examples.append("%s in %s at %s"%[branch.name,mesh.name,probe.position])
							break
						branch=branch.get_parent()
				count+=1
	print("ROAD_CLEARANCE road_strips=",sites," upright_probes=",count," courtyard_obstructions=",obstructions," ",examples)
	_expect(sites>=59 and count>=15370 and obstructions==0,"sampled roads clear of new residential masonry")

	for original:String in surveyed:
		_expect(sampled.has(original),"original physical road sampled: "+original)

func _check_shape(block: Node3D, shape: String, poly: PackedVector2Array) -> void:
	var e := PackedVector2Array()
	for i in 4: e.append(poly[(i+1)%4] - poly[i])
	var min_side := minf(minf(e[0].length(),e[1].length()),minf(e[2].length(),e[3].length()))
	var max_side := maxf(maxf(e[0].length(),e[1].length()),maxf(e[2].length(),e[3].length()))
	var dot_value := absf(e[0].normalized().dot(e[1].normalized()))
	var parallel := absf(e[0].normalized().cross(e[2].normalized()))<.06 and absf(e[1].normalized().cross(e[3].normalized()))<.06
	_expect(min_side>1 and parallel,"%s nondegenerate parallel sides" % block.name)
	match shape:
		"square": _expect(dot_value<.04 and min_side/max_side>.96,"%s actual square" % block.name)
		"rectangle": _expect(dot_value<.04 and min_side/max_side<.96,"%s actual oblong" % block.name)
		"rhombus": _expect(dot_value>.07 and min_side/max_side>.94,"%s actual nonrectangular rhombus" % block.name)
		_: _expect(false,"unknown court shape " + shape)

func _ray(a: Vector3,b: Vector3) -> Dictionary:
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(a,b,1,omit))

func _expect(condition: bool, label: String) -> void:
	checks+=1
	if not condition:
		failed+=1
		printerr("FAIL: ",label)
