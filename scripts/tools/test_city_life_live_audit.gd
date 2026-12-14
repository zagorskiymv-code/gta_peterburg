extends SceneTree

## Physical checks in the normal city. A second, independent ray and visual water
## plane test checks cached rain contact coordinates, not only "active" counters.
## New pedestrians are exercised with normal local activity, not by forcing all AI on.
const WATER_SHADER := preload("res://materials/canal_water.gdshader")
const SCHEDULE := preload("res://scripts/city/citizen_schedule.gd")
const BASE_POP := 85
const WATER_KIND := 2
var world: Node3D
var cam: Camera3D
var hero: CharacterBody3D
var climate: Node
var rain: Node
var space: PhysicsDirectSpaceState3D
var omit: Array[RID]=[]
var waters: Array[AABB]=[]
var fails:=0
var checks:=0
var _roof_faces:Dictionary={}
var roof_samples:=0
var arch_bounds:Array[AABB]=[]
var arch_meshes:Array[MeshInstance3D]=[]
var arch_contacts:=0

func _initialize()->void:_run.call_deferred()

func _check(ok: bool, msg: String)->void:
	checks+=1
	if not ok:
		fails+=1
		push_error(msg)

func _run()->void:
	seed(1899)
	change_scene_to_file(ProjectSettings.get_setting("application/run/world_scene"))
	await scene_changed
	world=current_scene
	cam=Camera3D.new();world.add_child(cam);cam.make_current()
	hero=world.get_node("PlayerSpawn/Player")
	hero.set_physics_process(false)
	climate=world.get_node("Lighting")
	climate.set("day_duration",1.0e12)
	climate.call("restore_city_time",13*60)
	var sim=world.get_node_or_null("CitySimulation")
	if sim and sim.get("events")!=null:sim.events.rng.seed=1899
	rain=climate.get_node("Rain")
	space=world.get_world_3d().direct_space_state
	for o:CollisionObject3D in world.find_children("*","CollisionObject3D",true,false):
		if not o is StaticBody3D or o is AnimatableBody3D:omit.append(o.get_rid())
	for n:MeshInstance3D in world.find_children("*","MeshInstance3D",true,false):
		var m:=n.material_override as ShaderMaterial
		if m and n.mesh and m.shader==WATER_SHADER:waters.append(n.global_transform*n.get_aabb())
	# The passage under a vaulted arch is intentionally hollow. Independent
	# geometry checks use the visible roof even if a blind ray first hits paving.
	for vault:Node in world.find_children("VaultCollision","StaticBody3D",true,false):
		var cover:=vault.get_parent().get_node_or_null("PitchedRoof") as MeshInstance3D
		if not cover:cover=vault.get_parent().get_node_or_null("RoofCap") as MeshInstance3D
		if cover and cover.mesh:
			arch_meshes.append(cover);arch_bounds.append(cover.global_transform*cover.get_aabb())
	var base:= "baseline" in OS.get_cmdline_user_args()
	var citizens:=get_nodes_in_group(&"street_citizens")
	var jobs:Dictionary={}
	for p in citizens:
		if p.get("route"):jobs[str(p.route.get_path())]=true
	print("LIVE_CITY_POPULATION all=",citizens.size()," unique_configured_circuits=",jobs.size()," visible_water_meshes=",waters.size())
	if base:
		_check(citizens.size()==BASE_POP,"Baseline should have 85 citizens, including seated drivers")
		_check(rain is GPUParticles3D,"Legacy rain emitter sanity")
		if rain is GPUParticles3D:
			var old:=rain as GPUParticles3D
			var mat:=old.process_material as ParticleProcessMaterial
			_check(mat!=null and mat.collision_mode==ParticleProcessMaterial.COLLISION_DISABLED,"Legacy has no contact response")
			print("LEGACY_RAIN contact_enabled=",mat.collision_mode!=ParticleProcessMaterial.COLLISION_DISABLED," speed=",mat.initial_velocity_min,"..",mat.initial_velocity_max," lifetime=",old.lifetime)
	else:
		_check(citizens.size()>BASE_POP,"More actual citizen bodies, not debug placeholders")
		if not "walkers-only" in OS.get_cmdline_user_args():
			if rain.has_method("contact_snapshot") and rain.has_method("stats"):await _test_contacts()
			else:_check(false,"Production Rain lacks inspectable cached contacts")
		if not "rain-only" in OS.get_cmdline_user_args():await _test_walkers()
	print("CITY LIFE LIVE AUDIT ",checks," checks, ",fails," failures")
	quit(int(fails>0))

func _test_contacts()->void:
	_check(not waters.is_empty(),"Live visible water planes present")
	climate.call("set_weather_quality",1)
	climate.set("weather",2);climate.set("_rain_strength",1.0);climate.set("_cloud_cover",1.0);climate.set("_surface_wetness",1.0)
	var nodes_before:=rain.get_child_count()
	var max_tick:=0
	var total_solids:=0;var total_water:=0;var upper:=0;var sloped:=0
	var nwith:=0
	var max_err:=0.0
	for point:Vector3 in [Vector3(-0.5,1.3,11),Vector3(55,2.4,-27),Vector3(8,0.2,147),Vector3(125,2.0,56.5)]:
		cam.global_position=point
		for i in 120:
			await physics_frame
			var s:Dictionary=rain.call("stats")
			max_tick=maxi(max_tick,int(s.last_probes))
			_check(int(s.last_probes)<=int(s.probe_limit),"Per-step contact budget at "+str(point))
		var before:Dictionary=rain.call("stats")
		for i in 10:await physics_frame
		var after:Dictionary=rain.call("stats")
		_check(before.total_probes==after.total_probes and after.pending_tiles==0,"Stationary camera makes no new rays: "+str(point))
		var reports:Array=rain.call("contact_snapshot")
		_check(reports.size()>=30,"Not a vacuous rain test: cached real contacts at "+str(point))
		var bad:=0;var nwater:=0;var nsolid:=0
		for contact:Dictionary in reports:
			var p:Vector3=contact.position
			var ywater:=-INF
			for b in waters:
				if p.x>=b.position.x and p.x<=b.end.x and p.z>=b.position.z and p.z<=b.end.z:ywater=maxf(ywater,b.get_center().y)
			var q:=PhysicsRayQueryParameters3D.create(Vector3(p.x,80.0,p.z),Vector3(p.x,-36.0,p.z),1,omit)
			var solid:=space.intersect_ray(q)
			# Some rideable bikes are created a physics tick after city startup.
			while not solid.is_empty() and (not solid.collider is StaticBody3D or solid.collider is AnimatableBody3D):
				omit.append(solid.rid);q.exclude=omit
				solid=space.intersect_ray(q)
			var ysolid:=float(solid.position.y) if not solid.is_empty() else -INF
			if not solid.is_empty():
				var owner_:Node=solid.collider.get_parent()
				var roof:=owner_.get_node_or_null("PitchedRoof") as MeshInstance3D
				if not roof:roof=owner_.get_node_or_null("HippedRoof") as MeshInstance3D
				var roof_height:=_rendered_roof(roof,p)
				if is_finite(roof_height):
					ysolid=maxf(ysolid,roof_height)
					roof_samples+=1
			for k in arch_meshes.size():
				var box:=arch_bounds[k]
				if p.x < box.position.x or p.z < box.position.z or p.x > box.end.x or p.z > box.end.z:continue
				var height:=_rendered_roof(arch_meshes[k],p)
				if is_finite(height):
					ysolid=maxf(ysolid,height);arch_contacts+=1
			var should_water:=ywater>ysolid+0.001
			var expected:=maxf(ysolid,ywater)
			var error:=absf(p.y-expected)
			max_err=maxf(max_err,error)
			if not is_finite(expected) or error>0.02 or (int(contact.kind)==WATER_KIND)!=should_water:
				if bad<8:print("RAIN_DIFF at=",p," independent solid/water=",ysolid,"/",ywater," kind=",contact.kind," raw=",solid.get("position")," collider=",str(solid.collider.get_path()) if not solid.is_empty() else "none")
				bad+=1
			if int(contact.kind)==WATER_KIND:nwater+=1
			else:
				nsolid+=1
				if p.y>3.0:upper+=1
				if contact.normal.y>0.15 and contact.normal.y<0.98:sloped+=1
		_check(bad==0,"%s: %d rain endpoints disagree with independent collinear world+visible water surface" % [point,bad])
		print("RAIN_ENDPOINTS at=",point," solids=",nsolid," water=",nwater," mismatch=",bad)
		nwith+=reports.size();total_solids+=nsolid;total_water+=nwater
	_check(total_solids>100 and total_water>20 and upper>0 and sloped>0,"Verified street, roof/high surfaces, sloped and water endpoints")
	_check(rain.get_child_count()==nodes_before,"No node spawned per drop")
	# Enter/leave the same interior-camera tag used by the actual portal controller.
	cam.add_to_group(&"interior_camera")
	for i in 4:await physics_frame
	var inside:Dictionary=rain.call("stats")
	_check(not inside.active and not (rain as Node3D).is_visible_in_tree(),"Indoor camera suppresses field")
	cam.remove_from_group(&"interior_camera")
	for i in 4:await physics_frame
	_check(bool(rain.call("stats").active),"Outdoor rain resumes without respawn")
	climate.set("weather",0);climate.set("_rain_strength",0.0);climate.set("_surface_wetness",0.0)
	for i in 4:await physics_frame
	var dry:Dictionary=rain.call("stats")
	for i in 12:await physics_frame
	_check(not dry.active and dry.total_probes==rain.call("stats").total_probes,"No contact query when dry")
	print("RAIN_AUDIT endpoints=",nwith," solid=",total_solids," water=",total_water," elevated=",upper," sloped=",sloped," max_error_m=",max_err," max_probes_per_tick=",max_tick," triangle_roof_hits=",roof_samples," arch_cover_checks=",arch_contacts)

# Evaluate the visible roof triangles in world X/Z using barycentric interpolation,
# independently of Godot physics' flat eave collider and the production TriangleMesh lookup.
func _rendered_roof(roof:MeshInstance3D, position:Vector3)->float:
	if not roof or not roof.mesh:return -INF
	if not _roof_faces.has(roof):_roof_faces[roof]=roof.global_transform*roof.mesh.get_faces()
	var points:PackedVector3Array=_roof_faces[roof]
	var out:=-INF
	for i in range(0,points.size(),3):
		var a:=points[i];var b:=points[i+1];var c:=points[i+2]
		var aa:=Vector2(a.x,a.z);var ab:=Vector2(b.x,b.z)-aa;var ac:=Vector2(c.x,c.z)-aa
		var ap:=Vector2(position.x,position.z)-aa
		var den:=ab.cross(ac)
		if absf(den)<0.00001:continue
		var u:=ap.cross(ac)/den;var v:=ab.cross(ap)/den
		if u>=-0.00001 and v>=-0.00001 and u+v<=1.00001:
			out=maxf(out,a.y+u*(b.y-a.y)+v*(c.y-a.y))
	return out

func _test_walkers()->void:
	var city:=world.get_node("CitySimulation")
	climate.set("weather",0);climate.set("_rain_strength",0.0)
	for i in 20:await physics_frame
	var entrants:=get_nodes_in_group(&"alley_residents")
	_check(entrants.size()>=4,"Added people have real, distinct alley professions")
	var unique_paths:Dictionary={}
	var moved:=0;var length_sum:=0.0;var lowest:=INF
	for actor:Node3D in entrants:
		var route:=actor.get("route") as Path3D
		_check(route!=null and route.curve.get_point_count()>=2,"Actual route on "+str(actor.name))
		if route==null:continue
		unique_paths[route.get_path()]=true
		var length_:=0.0
		for j in (route.curve.point_count-1):
			var a:=route.curve.get_point_position(j)
			var b:=route.curve.get_point_position((j+1)%route.curve.point_count)
			length_+=a.distance_to(b)
		length_*=2.0 # open itineraries retrace the same outward spine
		length_sum+=length_
		cam.global_position=actor.global_position+Vector3(0,1.5,5)
		hero.global_position=actor.global_position+Vector3(4.5,0,5.6)
		# An honest stationary shift is not a stalled route. Visit during each
		# resident's authored walking/working hours using the game's clock signal.
		var profile=city.profiles[actor]
		var minute:=9*60
		for hour in [9,13,16,19,6,20]:
			var at:=int(hour)*60+22
			var goal:int=profile.occupation.goal_at(at,profile.stagger,false)
			if goal in [SCHEDULE.Goal.WALK,SCHEDULE.Goal.PATROL] or (goal==SCHEDULE.Goal.WORK and actor.working_round):
				minute=at;break
		climate.call("restore_city_time",minute-1);climate.call("advance_city_time",1)
		cam.look_at(actor.global_position+Vector3.UP)
		var prev:=actor.global_position
		var travel:=0.0;var ticks:=0
		for t in 660:
			await physics_frame
			var position:=actor.global_position
			travel+=Vector2(position.x-prev.x,position.z-prev.z).length()
			lowest=minf(lowest,position.y)
			prev=position
			ticks+=1
			if travel>=2.0:break
		if travel>1.0:moved+=1
		_check(travel>1.0 and actor.global_position.y> -0.5,"%s moves on its route under ordinary near-observer behavior (%.3f m)" % [actor.name,travel])
		print("ALLEY_WALK name=",actor.name," curve_length_m=",length_," observed_travel_m=",travel," ticks=",ticks," local_minute=",minute)
	_check(unique_paths.size()==entrants.size(),"Each walker independently owns its route")
	print("ALLEY_AUDIT people=",entrants.size()," circuits=",unique_paths.size()," loop_total_m=",snappedf(length_sum,0.01)," moved=",moved," minimum_feet_y=",lowest)
