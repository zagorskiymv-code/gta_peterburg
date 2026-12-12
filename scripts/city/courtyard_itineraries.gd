extends RefCounted

## The old resident identity, seed, occupation and exact street/work circuit
## survive. Prepend the reachable doorway and, where a second opening actually
## exists, extend the working round through it. Never spawn or teleport actors.
const Paths:=preload("res://scripts/city/pedestrian_graph.gd")
const Citizen:=preload("res://scripts/npc/citizen_npc.gd")
const Profile:=preload("res://scripts/city/citizen_profile.gd")

static func connect_residents(citizens:Array[Citizen],profiles:Dictionary,paths:Paths,survey:Dictionary,space:PhysicsDirectSpaceState3D)->Dictionary:
	var homes:={};var crossings:={}
	for actor in citizens:
		if actor.has_meta(&"ap4_work_court"):
			var cid:String=actor.get_meta(&"ap4_work_court")
			if paths.court_anchors.has(cid):
				var row:Dictionary=paths.court_anchors[cid]
				if row.gates.size()>=2:
					profiles[actor].work_court=cid;crossings[profiles[actor].id]=cid
		if not actor.is_in_group(&"alley_residents") or not actor.open_itinerary or not actor.route:continue
		var p0:=actor.city_route_point(0);var xz:=Vector2(p0.x,p0.z);var profile:Profile=profiles[actor]
		for c:Dictionary in survey.court_uses:
			if not paths.court_anchors.has(c.id) or not Geometry2D.is_point_in_polygon(xz,c.polygon):continue
			var record:Dictionary=paths.court_anchors[c.id]
			var best: StringName=&"";var distance:=12.5;var target:=Vector3.ZERO
			for key:StringName in record.doors:
				var door:Vector3=survey.entrances[key];var gap:=p0.distance_to(door)
				if gap>distance or not paths.clear_footpath(p0,door,space):continue
				distance=gap;best=key;target=door
			if best!=&"":
				# Only the beginning of a uniquely owned curve changes. Home goals
				# are now actual landings; older paths/IDs and story NPCs are untouched.
				if distance>.16:actor.route.curve.add_point(actor.route.to_local(target),Vector3.ZERO,Vector3.ZERO,0)
				profile.home=target;profile.home_address=best;profile.home_court=c.id;homes[profile.id]=best
			break
		if not actor.working_round:continue
		var start:=actor.city_route_point(actor.city_route_size()-1)
		for c:Dictionary in survey.court_uses:
			if c.gates.size()<2 or not paths.court_anchors.has(c.id) or crossings.values().has(c.id):continue
			var gates:PackedInt64Array=paths.court_anchors[c.id].gates
			if gates.size()<2 or gates[0]==gates[-1]:continue
			var first:=paths.graph.get_point_position(gates[0]);var last:=paths.graph.get_point_position(gates[-1]);var near:=gates[0];var far:=gates[-1]
			if start.distance_to(last)<start.distance_to(first):near=gates[-1];far=gates[0]
			var entry:=paths.graph.get_point_position(near)
			if start.distance_squared_to(entry)>100 or not paths.clear_footpath(start,entry,space):continue
			var journey:=paths.graph.get_point_path(near,far)
			if journey.size()<3 or journey.size()>20:continue
			var length:=0.0
			for i in range(1,journey.size()):length+=journey[i-1].distance_to(journey[i])
			if length>44 or length<3:continue
			for pt:Vector3 in journey:
				if pt.distance_to(start)<.33:continue
				actor.route.curve.add_point(actor.route.to_local(pt));start=pt
			profile.workplace=start;profile.work_court=c.id;crossings[profile.id]=c.id
			break
	return {"homes":homes,"crossings":crossings}

# These two west-bank passages were >60 m from the nearest old citizen circuit.
# Give them two persistent workers, never a camera-triggered spawn. Routes come
# from the installed gates, not a second hand-drawn copy. Do not populate an
# ineligible/rejected parcel or a courtyard with only a back-of-house exit.
static func populate(world:Node3D,courts:Array[Dictionary])->void:
	if Engine.is_editor_hint():return
	var zone:=world.get_node_or_null('DistrictCitizenPopulation/CourtyardLanes') as Node3D
	if not zone:return
	var duties:={"NevaHexagonalCourt":"NevaYardCarrier","WorkshopOctagonalCourt":"ArtisansErrand"}
	for c:Dictionary in courts:
		if not duties.has(c.block_id) or zone.has_node(NodePath(duties[c.block_id])):continue
		var journey:=_through_route(courts,c.block_id)
		if journey.is_empty():continue
		var points:PackedVector2Array=journey.points
		var path:=Path3D.new();path.name=String(duties[c.block_id])+"Walk";path.curve=Curve3D.new();zone.add_child(path)
		for xy in points:path.curve.add_point(path.to_local(Vector3(xy.x,c.grade,xy.y)))
		var actor:=preload('res://scenes/npc/citizen_npc.tscn').instantiate() as Citizen
		actor.name=duties[c.block_id];actor.route=path;actor.position=zone.to_local(path.to_global(path.curve.get_point_position(0)))+Vector3.UP*.13
		actor.variation_seed=absi(String(actor.name).hash());actor.open_itinerary=true;actor.working_round=true;actor.crowd_lod=true;actor.activity_radius=72;actor.walk_speed=1.48;actor.wait_time=.9
		actor.outfit=Citizen.Wardrobe.Outfit.WORKER;actor.occupation_override=preload('res://resources/city/worker.tres')
		actor.set_meta(&'ap4_work_court',journey.courts[0]);actor.set_meta(&'ap4_work_chain',journey.courts);actor.set_meta(&'ap4_work_gates',journey.gates);actor.add_to_group(&'ap4_courtyard_workers');actor.add_to_group(&'alley_residents');zone.add_child(actor)
		# A single small hand-carried article follows the existing arm rig.
		if actor.visual.elbows.size()>1:
			var hand:=actor.visual.elbows[1].get_node_or_null('Hand') as Node3D
			if hand:
				var article:=MeshInstance3D.new();article.name='YardParcel';var box:=BoxMesh.new();box.size=Vector3(.26,.17,.19);article.mesh=box;article.material_override=preload('res://scripts/world/district_surfaces.gd').make(Color('906d49'),3);article.position=Vector3(0,-.115,0);article.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;article.visibility_range_end=38;hand.add_child(article)

# Choose two *different public streets*. Shared internal portals have a
# stable ID on both walls; their midpoint is a graph join, not a closed end.
# Prefer the largest number of distinct yards, with physical path length as a
# tiebreaker. The working crossing is generated once at district load.
static func _through_route(rows:Array[Dictionary],block:String)->Dictionary:
	var graph:=AStar2D.new();var doors:={};var court_centres:={};var public_gates:={}
	for c:Dictionary in rows:
		if c.block_id!=block:continue
		var center:=graph.get_available_point_id();graph.add_point(center,c.walk_point);court_centres[center]=c.id
		for g:Dictionary in c.gates:
			var p:Vector2=g.inner;var q:Vector2=g.outer;var pin:=graph.get_available_point_id();graph.add_point(pin,p);graph.connect_points(center,pin)
			if not doors.has(g.id):
				var door:=graph.get_available_point_id();doors[g.id]=door
				graph.add_point(door,q+p.direction_to(q)*.70 if g.external else p.lerp(q,.5))
				if g.external:public_gates[door]=g.id
			graph.connect_points(pin,doors[g.id]);
	var best:={};var score:=-1.
	for a:int in public_gates:
		for b:int in public_gates:
			if b<=a:continue
			var ids:=graph.get_id_path(a,b);if ids.size()<3:continue
			var poly:=PackedVector2Array();var rooms:=PackedStringArray();var length:=0.
			for id in ids:
				var point:=graph.get_point_position(id)
				if not poly.is_empty():length+=poly[-1].distance_to(point)
				poly.append(point);if court_centres.has(id):rooms.append(court_centres[id])
			var rating:=float(rooms.size())*100.+length
			if length>65 or rating<=score:continue
			score=rating;best={"points":_straighten(poly),"courts":rooms,"gates":PackedStringArray([public_gates[a],public_gates[b]])}
	return best

static func _straighten(points:PackedVector2Array)->PackedVector2Array:
	var cleaned:=PackedVector2Array()
	for p in points:
		if not cleaned.is_empty() and cleaned[-1].distance_to(p)<.12:continue
		if cleaned.size()>1:
			var a:=cleaned[-2];var b:=cleaned[-1]
			if a.direction_to(b).dot(b.direction_to(p))>.9999:cleaned.resize(cleaned.size()-1)
		cleaned.append(p)
	return cleaned
