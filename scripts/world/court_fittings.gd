@tool
extends RefCounted

## Small, period street fittings share three simple meshes, one material and one
## MultiMesh draw per primitive per 32 m tile, not a node per stave or cobble.
## A single compound body per tile holds coarse, matching prop footprints.
const Zones := preload("res://scripts/world/protected_zones.gd")
const G := preload("res://scripts/world/district_geometry.gd")
const TILE := 32.0
const WOOD := Color("795e44")
const OAK := Color("99734e")
const IRON := Color("464942")
const GRANITE := Color("93897b")
const MOTIFS := {
	&"narrow_well":[&"buckets",&"wood"], &"large_rectangular":[&"bench",&"barrels"],
	&"trapezoid":[&"crates",&"pump"], &"irregular":[&"wood",&"buckets"],
	&"through":[&"hitch",&"bench"], &"linked":[&"pump",&"wood"],
	&"service":[&"coal",&"barrels"], &"merchant":[&"barrels",&"crates"],
	&"artisan":[&"workbench",&"timber"], &"garden":[&"planter",&"bench"],
	&"winged":[&"timber",&"crates"], &"intimate":[&"bench",&"planter"],
}
# Conservative bounding dimensions of all rendered parts, including handles.
const SIZES := {&"buckets":Vector3(1,.48,.56),&"wood":Vector3(1.48,.78,.62),&"timber":Vector3(1.55,.65,.59),&"bench":Vector3(1.61,.86,.54),&"barrels":Vector3(1.35,.90,.63),&"crates":Vector3(1.3,.73,.60),&"pump":Vector3(.80,1.20,.67),&"hitch":Vector3(1.49,.95,.30),&"coal":Vector3(1.40,.75,.66),&"workbench":Vector3(1.63,.98,.69),&"planter":Vector3(1.10,1.23,.63)}
var _groups := {}
var _shapes := {}
var _pose := Transform3D.IDENTITY
var props: Array[Dictionary] = []
var batches := 0
var instances := 0

func wall_plate(p:Vector3,f:Vector3)->void:
	_pose=Transform3D(Basis(Vector3.UP,atan2(f.x,f.z)),p)
	_box(Vector3.ZERO,Vector3(.99,.33,.021),Color("43483e"))

func runnel(point:Vector2, outward:Vector2, low:float, high:float, walk_y:float, road_y:float) -> void:
	var tangent := outward.orthogonal()
	var starts := ceili((high-low)/7.0)
	for i in starts:
		var span := (high-low)/starts
		var pos := point + tangent*(span*(i+.5)-(high-low)*.5)
		_pose = _frame(pos, tangent, walk_y)
		_box(Vector3(0,.002,0),Vector3(span-.012,.012,.16),GRANITE)
		var drain:=pos+outward*.21
		_pose = _frame(drain,tangent,road_y)
		_box(Vector3(0,.003,0),Vector3(span-.016,.008,.21),Color("716a5d"))
		if i%3==1:
			for j in 6: _box(Vector3((j-2.5)*.064,.009,0),Vector3(.030,.008,.20),IRON)

func place(court: Dictionary, doors: PackedVector2Array, lanes: Array[PackedVector2Array], obstacles: Array[Rect2]) -> void:
	var polygon: PackedVector2Array=court.polygon
	if polygon.size()<3 or not Zones.allows_polygon(polygon): return
	var motif: Array=MOTIFS.get(court.archetype, [])
	# Deterministic sequence on real wall faces. Never substitute a centre drop
	# when a wall niche is too narrow or occupied: this is negative space.
	var used:=[]
	for index in motif.size():
		var kind: StringName=motif[index]; var size:Vector3=SIZES[kind]
		var placed:=false
		for j in polygon.size():
			var edge: int=(j+index+absi(String(court.id).hash()))%polygon.size()
			var a:=polygon[edge];var b:=polygon[(edge+1)%polygon.size()]
			var along:=a.direction_to(b); var normal:=along.orthogonal()
			if a.distance_to(b)<size.x+1.25: continue
			for ratio:float in [.30,.70,.50,.18,.82]:
				var wall:=a.lerp(b,ratio)
				if not Geometry2D.is_point_in_polygon(wall+normal*.15,polygon): normal=-normal
				var center:=wall+normal*(size.z*.5+.28)
				var corners:=PackedVector2Array([center-along*(size.x*.5)-normal*(size.z*.5),center+along*(size.x*.5)-normal*(size.z*.5),center+along*(size.x*.5)+normal*(size.z*.5),center-along*(size.x*.5)+normal*(size.z*.5)])
				var clip:=Rect2(corners[0],Vector2.ZERO)
				var ok:=true
				for p in corners:
					clip=clip.expand(p)
					if not Geometry2D.is_point_in_polygon(p,polygon):ok=false
				if not ok or not _free(center,size,clip,court,doors,lanes,obstacles,used):continue
				_pose=_frame(center,along,float(court.grade));_assemble(kind)
				var hit_height:=size.y
				if kind==&"bench":hit_height=.46 # do not put a standing wall over the seat
				if kind==&"planter":hit_height=.50 # foliage has no solid canopy
				var collider:=Vector3(size.x,hit_height,size.z)
				var tr:=_pose.translated_local(Vector3.UP*hit_height*.5)
				var tile:=_key(tr.origin)
				if not _shapes.has(tile): _shapes[tile]=[]
				_shapes[tile].append([tr,collider]);used.append(clip)
				props.append({"court_id":court.id,"kind":kind,"polygon":corners,"center":center,"bounds":clip})
				placed=true;break
			if placed:break

func _free(center:Vector2,size:Vector3,clip:Rect2,court:Dictionary,doors:PackedVector2Array,lanes:Array[PackedVector2Array],obstacles:Array[Rect2],used:Array)->bool:
	var radius:=Vector2(size.x,size.z).length()*.5
	for p in doors:
		if center.distance_to(p)<radius+1.45:return false
	for g:Dictionary in court.gates:
		if center.distance_to(Geometry2D.get_closest_point_to_segment(center,g.inner,g.outer)) < radius+maxf(1.25,float(g.width)*.5):return false
	for lane in lanes:
		for i in range(1,lane.size()):
			if center.distance_to(Geometry2D.get_closest_point_to_segment(center,lane[i-1],lane[i]))<radius+1.35:return false
	for other:Rect2 in used:
		if clip.grow(.35).intersects(other,true):return false
	for other in obstacles:
		if clip.grow(.06).intersects(other,true):return false
	return true

static func _frame(p:Vector2, x:Vector2, h:float)->Transform3D:
	return Transform3D(Basis(Vector3(x.x,0,x.y),Vector3.UP,Vector3(-x.y,0,x.x)),Vector3(p.x,h,p.y))

static func _key(v:Vector3)->Vector2i:return Vector2i(floori(v.x/TILE),floori(v.z/TILE))
func _part(mesh:int,p:Vector3,s:Vector3,color:Color,roll:=0.0)->void:
	var tr:=_pose*Transform3D(Basis(Vector3.BACK,roll).scaled_local(s),p)
	var key:=[_key(tr.origin),mesh]
	if not _groups.has(key):_groups[key]=[]
	_groups[key].append([tr,color]);instances+=1
func _box(p:Vector3,s:Vector3,c:Color,r:=0.0)->void:_part(0,p,s,c,r)
func _round(p:Vector3,s:Vector3,c:Color,r:=0.0)->void:_part(1,p,s,c,r)

func _assemble(kind:StringName)->void:
	match kind:
		&"wood", &"timber":
			for row in 3:
				for col in 4-row:
					var y:=.10+row*.16;var x:=(col-(3-row)*.5)*.31
					if kind==&"wood":
						var old:=_pose;_pose=_pose.rotated_local(Vector3.UP,PI/2);_round(Vector3(0,y,x),Vector3(.23,.52,.23),OAK,PI/2);_pose=old
					else:_box(Vector3(0,y,(col-(3-row)*.5)*.13),Vector3(1.48,.14,.12),WOOD.lightened(row*.05))
		&"bench", &"workbench":
			var h:=.78 if kind==&"workbench" else .42
			for x:float in [-.63,.63]:
				for z:float in [-.18,.18]:_box(Vector3(x,h*.5,z),Vector3(.075,h,.075),WOOD)
			for j in 3:_box(Vector3(0,h,(j-1)*.16),Vector3(1.55,.075,.15),OAK)
			if kind==&"bench":
				for x:float in [-.63,.63]:_box(Vector3(x,.63,-.21),Vector3(.07,.45,.07),IRON)
				_box(Vector3(0,.75,-.21),Vector3(1.55,.15,.06),OAK)
			else:
				_box(Vector3(.29,.85,.02),Vector3(.61,.08,.19),WOOD)
				_box(Vector3(.29,.93,.02),Vector3(.06,.12,.15),IRON,-.27)
		&"barrels",&"buckets":
			var k:=.51 if kind==&"buckets" else 1.0
			for i in 2:
				var x:=(i-.5)*.65*k;var h:=(.79-i*.12)*k
				_round(Vector3(x,h*.5,0),Vector3(.54*k,h,.54*k),WOOD.lightened(i*.08))
				for part:float in [.16,.78]:_round(Vector3(x,h*part,0),Vector3(.558*k,.045*k,.558*k),IRON)
				_round(Vector3(x,h+.002,0),Vector3(.43*k,.014,.43*k),Color("4c4031"))
		&"crates",&"coal":
			for i in 2:
				var x:=(i-.5)*.63;var h:=.46 if i==0 else .60
				_box(Vector3(x,h*.5,0),Vector3(.60,h,.52),WOOD)
				for j in 4:_box(Vector3(x,-.015+h*(j+.5)/4,.27),Vector3(.58,h*.20,.025),OAK)
				if kind==&"coal":
					for j in 3:_part(2,Vector3(x+(j-1)*.14,h,.02),Vector3(.26,.26,.30),Color("3b3934"))
		&"pump":
			_round(Vector3(0,.045,0),Vector3(.62,.09,.60),GRANITE)
			_round(Vector3(0,.52,0),Vector3(.20,.94,.20),Color("496152"))
			_box(Vector3(.18,.70,0),Vector3(.38,.09,.09),IRON)
			_box(Vector3(-.14,.91,0),Vector3(.46,.065,.065),IRON,-.35)
		&"hitch":
			for x:float in [-.59,.59]:_round(Vector3(x,.41,0),Vector3(.11,.82,.11),WOOD)
			_box(Vector3(0,.80,0),Vector3(1.43,.10,.10),IRON)
		&"planter":
			_box(Vector3(0,.21,0),Vector3(1.04,.42,.55),WOOD)
			for x:float in [-.25,.25]:
				_round(Vector3(x,.59,0),Vector3(.066,.55,.066),WOOD)
				_part(2,Vector3(x,.89,0),Vector3(.51,.57,.53),Color("61714f"))

func publish(parent:Node3D)->void:
	var material:=StandardMaterial3D.new();material.vertex_color_use_as_albedo=true;material.vertex_color_is_srgb=true;material.roughness=.91
	var barrel:=CylinderMesh.new();barrel.radial_segments=9;barrel.rings=0;barrel.top_radius=.5;barrel.bottom_radius=.5;barrel.height=1.0
	var lump:=SphereMesh.new();lump.radial_segments=7;lump.rings=3;lump.radius=.5;lump.height=1
	var meshes:Array[Mesh]=[BoxMesh.new(),barrel,lump]
	for key:Array in _groups:
		var tile:Vector2i=key[0];var origin:=Vector3(tile.x*TILE,0,tile.y*TILE)
		var data:Array=_groups[key];var multi:=MultiMesh.new();multi.transform_format=MultiMesh.TRANSFORM_3D;multi.use_colors=true;multi.mesh=meshes[key[1]];multi.instance_count=data.size()
		for i in data.size():
			var tr:Transform3D=data[i][0];tr.origin-=origin;multi.set_instance_transform(i,tr);multi.set_instance_color(i,data[i][1])
		var node:=MultiMeshInstance3D.new();node.name="OrnamentTile_%s_%s_%s"%[tile.x,tile.y,key[1]];node.position=origin;node.multimesh=multi;node.material_override=material;node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;parent.add_child(node);batches+=1
	var shape_cache:={}
	for tile:Vector2i in _shapes:
		var body:=StaticBody3D.new();body.name="FittingsTile_%s_%s"%[tile.x,tile.y];body.collision_mask=0;parent.add_child(body)
		for row:Array in _shapes[tile]:
			var dims:Vector3=row[1];var hull:=CollisionShape3D.new()
			if not shape_cache.has(dims):var box:=BoxShape3D.new();box.size=dims;shape_cache[dims]=box
			hull.shape=shape_cache[dims];hull.transform=row[0];body.add_child(hull)
