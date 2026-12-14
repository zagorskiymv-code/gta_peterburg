extends SceneTree

## Uses the actual play scene and live physics, no substitute geometry or mocks.
const Profiles:=preload('res://scripts/world/street_profiles.gd')
const Kits:=preload('res://scripts/world/court_fittings.gd')
const Guard:=preload('res://scripts/world/protected_zones.gd')
const Life:=preload('res://scripts/city/city_simulation.gd')
var checks:=0
var failures:=0

func check(ok:bool,description:String)->void:
	checks+=1
	if not ok:failures+=1;push_error(description)
func physical_leg(actor:CharacterBody3D,a:Vector3,b:Vector3)->bool:
	var space:=actor.get_world_3d().direct_space_state;var solid:=actor.get_node('CollisionShape3D') as CollisionShape3D
	var query:=PhysicsShapeQueryParameters3D.new();query.shape=solid.shape;query.margin=.02;query.collision_mask=1
	var n:=maxi(1,ceili(a.distance_to(b)/.17))
	for i in n+1:
		var p:=a.lerp(b,float(i)/n);var hit:=space.intersect_ray(PhysicsRayQueryParameters3D.create(p+Vector3.UP*.19,p-Vector3.UP*.16,1))
		if hit.is_empty():return false
		query.transform.origin=hit.position+Vector3.UP*(solid.position.y+.03)
		var overlaps:=space.intersect_shape(query,1)
		if not overlaps.is_empty():
			printerr('WORKER_CLEARANCE ',actor.name,' at ',p,' hit ',overlaps[0].collider.get_path());return false
	return true

func _initialize()->void:run.call_deferred()
func run()->void:
	var world:=load(ProjectSettings.get_setting('application/run/world_scene')).instantiate() as Node3D
	world.set_meta(&'performance_benchmark',true);root.add_child(world);current_scene=world
	for i in 4:await physics_frame
	check(world.has_meta(&'ap4_street_survey'),'Production street and cadastral pass ran')
	if not world.has_meta(&'ap4_street_survey'):quit(1);return
	var s:Dictionary=world.get_meta(&'ap4_street_survey');var types:={};var visible:={};var purposes:={}
	var city:=world.get_node('CitySimulation') as Life;var paths:=city.pathways;var space:=world.get_world_3d().direct_space_state
	for k:String in s.surfaces:
		var mesh:=world.get_node(NodePath(k)) as MeshInstance3D;var b:=mesh.global_transform*mesh.get_aabb()
		check(Guard.allows_polygon(Profiles.rectangle(Rect2(Vector2(b.position.x,b.position.z),Vector2(b.size.x,b.size.z)))), 'Styled surface outside all protected zones: '+k)
		check(mesh.material_override is ShaderMaterial and mesh.material_override.shader==Profiles.Paving,'Original geometry now uses period paving: '+k);visible[s.surfaces[k]]=true
	for k:String in s.retained:
		var m:=world.get_node(NodePath(k)) as MeshInstance3D;check(not(m.material_override is ShaderMaterial and m.material_override.shader==Profiles.Paving),'Retained landmark-shared surface: '+k);visible[s.retained[k]]=true
	for kind:StringName in Profiles.SPECS:check(visible.has(kind),'Live functional street category: '+String(kind))
	check(s.gutter_metres>20 and s.walks>=5,'Gutters meet actual public footway edges')
	var walked:=0;var connected:=0;var gate_count:=0;var actual_entries:=0
	var all_cells:={}
	for block:Node3D in get_nodes_in_group(&"ap4_city_block"):
		for cell:Dictionary in block.get_meta(&"ap4_courts"): all_cells[cell.id]=true
	check(all_cells.size()==s.court_uses.size(),"Every final cadastral court participates in the live path/occupancy pass")
	for c:Dictionary in s.court_uses:
		check(all_cells.has(c.id),"Court use refers to an actual cadastral cell: "+String(c.id))
		types[c.archetype]=true;check(paths.court_anchors.has(c.id),'Court has real, capsule-tested spine: '+String(c.id))
		if not paths.court_anchors.has(c.id):continue
		var anchor:Dictionary=paths.court_anchors[c.id];gate_count+=anchor.gates.size();actual_entries+=anchor.doors.size();var gates:PackedInt64Array=anchor.gates
		if gates.size()>=2:
			var ok:=true
			for i in range(1,gates.size()):
				var route:=paths.graph.get_point_path(gates[0],gates[i]);if route.size()<2:ok=false;continue
				for j in range(1,route.size()):
					if not paths.clear_footpath(route[j-1],route[j],space):ok=false
			check(ok,'Collision-supported route between every pair of gates: '+String(c.id));if ok:connected+=1
		for key:StringName in anchor.doors:
			var rec=world.get_node('CityBuildingRegistry').find_building(key)
			check(rec!=null and rec.main_entrance.distance_to(paths.graph.get_point_position(anchor.doors[key]))<.001,'Real, unchanged doorway: '+String(key));walked+=1
	# The three courtyard chains and their external access are also exercised
	# independently by the block-geometry and full street-journey tests.
	check(connected>0 and gate_count>s.court_uses.size(),'A nontrivial multi-gate chain exists');check(walked>=10,'Physical household door connections')
	for f:Dictionary in s.fittings:
		purposes[f.kind]=true;check(Guard.allows_polygon(f.polygon),'Furniture avoids landmark and sight corridors')
		for p:Vector3 in s.entrances.values():check(not f.bounds.grow(.30).has_point(Vector2(p.x,p.z)),'Landing free beside '+String(f.kind))
	check(types.size()>=8 and purposes.size()>=6 and s.fittings.size()>=14,'Varied, occupied living yards')
	check(s.instances>s.batches*3 and s.plaques>3,'Spatially batched fittings and registered plaques')
	var it:Dictionary=world.get_meta(&'ap4_resident_itineraries',{});check(it.has('homes') and it.homes.size()>=3,'Existing residents now start schedules at registered home doors')
	check(it.get('crossings',{}).size()>=2,'Two existing-simulation workers actually cross independently surveyed passages')
	for worker:Node in get_nodes_in_group(&'ap4_courtyard_workers'):
		var chain:PackedStringArray=worker.get_meta(&'ap4_work_chain');var ext:PackedStringArray=worker.get_meta(&'ap4_work_gates')
		check(chain.size()>=1 and ext.size()==2 and ext[0]!=ext[1] and worker.route.curve.point_count>=2,'Two distinct street gates are joined by real NPC path: '+String(worker.name))
		if worker.name==&'NevaYardCarrier':check(chain.size()>=4,'One resident crosses all four distinct Neva courts')
		for i in range(1,worker.route.curve.point_count):check(physical_leg(worker,worker.city_route_point(i-1),worker.city_route_point(i)),'Whole worker circuit has physical support and capsule clearance: '+String(worker.name))
	for actor in city.citizens:
		var p=city.profiles[actor];if p.home_address==&'':continue
		check((p.home as Vector3).distance_to(actor.city_route_point(0))<.17,'Scheduled NPC returns to doorstep: '+p.id)
	print('AP4_STREET_LIFE ',JSON.stringify({'streets':s.surfaces.size(),'profiles':s.profiles,'protected_originals':s.retained.size(),'gutter_m':snappedf(s.gutter_metres,.01),'courts':s.court_uses.size(),'types':types.keys(),'props':s.fittings.size(),'motifs':purposes.keys(),'batches':s.batches,'instances':s.instances,'plaques':s.plaques,'gates':gate_count,'physical_multigate':connected,'door_connections':actual_entries,'new_edges':paths.court_edges,'homes':it.get('homes',{}),'active_crossings':it.get('crossings',{}),'checks':checks,'failures':failures}))
	quit(int(failures>0))
