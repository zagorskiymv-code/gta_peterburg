extends SceneTree

## Identical script, camera list, RNG, fixed simulation ticks and graphics settings on both revisions.
## No native Godot world/physics/AI nodes are removed. UI and the parked observer's mesh only are hidden.
## --probe=1 permits a short headless smoke check; NEVER use that result for draw calls/FPS.
const PREFS := preload("res://scripts/ui/game_preferences.gd")
const SEED := 1899

var world: Node3D
var cam: Camera3D
var hero: CharacterBody3D
var clock_node: Node
var cfg_out: String
var rendered: bool
var results: Array[Dictionary] = []

func _initialize() -> void:
	_run.call_deferred()

func _arg(k: String, fallback: String = "") -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(k+"="): return a.substr(k.length()+1)
	return fallback

func _vec(a: Array) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))

func _percentile(samples: PackedFloat64Array, p: float) -> float:
	var sorted := samples.duplicate()
	sorted.sort()
	return sorted[clampi(ceili(p*sorted.size())-1, 0, sorted.size()-1)]

func _run() -> void:
	cfg_out=_arg("--out")
	var vfile:=_arg("--views","res://docs/east-views.json")
	var frames:=clampi(int(_arg("--frames","36")),3,600)
	var reps:=clampi(int(_arg("--repeats","2")),1,5)
	rendered=DisplayServer.get_name()!="headless"
	var probe:=_arg("--probe")=="1"
	if (not rendered and not probe) or not cfg_out.is_absolute_path() or not FileAccess.file_exists(vfile) or DirAccess.make_dir_recursive_absolute(cfg_out)!=OK:
		push_error("Requires a real display (or diagnostic --probe=1), a views JSON, and absolute --out dir")
		quit(2);return
	var views: Variant=JSON.parse_string(FileAccess.get_file_as_string(vfile))
	if not views is Array or views.is_empty():
		quit(2);return
	seed(SEED)
	var prefs:=PREFS.new()
	prefs.use_preset(1)
	prefs.vsync=false
	prefs.dynamic_resolution=false
	prefs.scaling_method=0
	prefs.render_scale=1.0
	prefs.antialiasing=0
	var packed:=load(ProjectSettings.get_setting("application/run/main_scene")) as PackedScene
	world=packed.instantiate() as Node3D
	world.set_meta(&"performance_preferences",prefs)
	root.add_child(world)
	current_scene=world
	prefs.apply_graphics(root)
	Engine.max_fps=0
	root.disable_3d=true
	if rendered: DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	hero=world.get_node("PlayerSpawn/Player") as CharacterBody3D
	hero.set_physics_process(false)
	hero.hide()
	clock_node=world.get_node("Lighting")
	clock_node.set("day_duration",1.0e12)
	clock_node.call("restore_city_time",13*60)
	var sim=world.get_node_or_null("CitySimulation")
	if sim and sim.get("events")!=null:
		sim.events.rng.seed=SEED
	for layer in world.find_children("*","CanvasLayer",true,false): layer.hide()
	cam=Camera3D.new()
	world.add_child(cam)
	cam.make_current()
	for i in 4: await physics_frame
	for entry: Dictionary in views:
		await _view(entry,frames,reps,probe)
	var gpu:=RenderingServer.get_video_adapter_name() if rendered else "HEADLESS"
	var report:={"godot":Engine.get_version_info().string,"rendered":rendered,"display":DisplayServer.get_name(),
			"adapter":gpu,"method":RenderingServer.get_current_rendering_method(),"screen":str(root.size),
			"render_scale":root.scaling_3d_scale,"preset":1,"seed":SEED,"ticks_hz":Engine.physics_ticks_per_second,
			"repeats":reps,"frames_per_repeat":frames,"views":results}
	var file:=FileAccess.open(cfg_out.path_join("metrics.json"),FileAccess.WRITE)
	if not file:quit(3);return
	file.store_string(JSON.stringify(report,"  ")+"\n");file.close()
	print("EAST_ENV rendered=",rendered," adapter=",gpu," screen=",root.size," scale=",root.scaling_3d_scale)
	quit(0)

func _view(v: Dictionary, frames: int, reps:int, probe: bool) -> void:
	root.disable_3d=true
	var name_:String=v.name
	var wet:=bool(v.get("wet",false))
	clock_node.call("restore_city_time", int(v.get("minute", 780)))
	clock_node.set("weather",2 if wet else 0)
	clock_node.set("_weather_elapsed",0.0)
	clock_node.set("_cloud_cover",1.0 if wet else 0.0)
	clock_node.set("_rain_strength",1.0 if wet else 0.0)
	clock_node.set("_surface_wetness",1.0 if wet else 0.0)
	clock_node.set("_fog_strength",0.0)
	clock_node.call("_update_lighting")
	hero.global_position=_vec(v.hero)
	hero.velocity=Vector3.ZERO
	cam.global_position=_vec(v.eye)
	var aim:=_vec(v.look)
	var up:=Vector3.FORWARD if absf(cam.global_position.direction_to(aim).dot(Vector3.UP))>0.98 else Vector3.UP
	cam.look_at(aim,up)
	cam.fov=float(v.get("fov",55))
	cam.projection=Camera3D.PROJECTION_ORTHOGONAL if v.has("ortho") else Camera3D.PROJECTION_PERSPECTIVE
	if v.has("ortho"):cam.size=float(v.ortho)
	cam.make_current()
	for f in (8 if probe else 80): await process_frame
	root.disable_3d=false
	for f in (2 if probe else 26):
		await process_frame
		if rendered:await RenderingServer.frame_post_draw
	var rid:=root.get_viewport_rid()
	var rows:Array[Dictionary]=[]
	var citizens:=get_nodes_in_group(&"street_citizens")
	var starts:Dictionary={}
	for p in citizens:
		if world.is_ancestor_of(p):starts[p]=p.global_position
	var guards:=get_nodes_in_group(&"east_prison_guards")
	var guard_starts:Dictionary={}
	for guard in guards:
		if guard is Node3D:guard_starts[guard]=guard.global_position
	for rep in reps:
		var times:=PackedFloat64Array()
		var draws:=0.0;var shadows:=0.0;var prim:=0.0
		var last:=Time.get_ticks_usec()
		for f in frames:
			await process_frame
			if rendered:await RenderingServer.frame_post_draw
			var now:=Time.get_ticks_usec()
			if rendered:
				times.append((now-last)/1000.0)
				draws+=RenderingServer.viewport_get_render_info(rid,RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
				shadows+=RenderingServer.viewport_get_render_info(rid,RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW,RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
				prim+=RenderingServer.viewport_get_render_info(rid,RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
			last=now
		var row:Dictionary={"rep":rep+1}
		if rendered:
			row.merge({"p50_ms":_percentile(times,0.5),"p95_ms":_percentile(times,0.95),
				"mean_ms":float(Array(times).reduce(func(a,b):return a+b,0.0))/frames,
				"visible_draws":draws/frames,"shadow_draws":shadows/frames,"visible_primitives":prim/frames})
		rows.append(row)
	var vis:=0;var moved:=0;var delegates:=0
	var named_in_frustum:Array[String]=[]
	for p:Node3D in starts:
		if not is_instance_valid(p):continue
		if cam.is_position_in_frustum(p.global_position+Vector3.UP) and p.is_visible_in_tree():
			vis+=1
			if p.is_in_group(&"alley_residents"):
				delegates+=1
				named_in_frustum.append(p.name)
		if p.global_position.distance_to(starts[p])>0.10:moved+=1
	var heat_probes: Array[Dictionary] = []
	for anchor: Array in v.get("lenses",[]):
		var loc := _vec(anchor)
		var rect := root.get_visible_rect()
		var screen := (cam.unproject_position(loc) - rect.position) / rect.size
		heat_probes.append({"xyz":anchor,"distance_m":cam.global_position.distance_to(loc),"uv":[screen.x,screen.y],"in_frustum":cam.is_position_in_frustum(loc)})
	var guard_vis:int=0
	var guard_moved:int=0
	var subdivisions:Dictionary={"yard_in_frustum":0,"interior_in_frustum":0,"yard_count":0,"interior_count":0}
	for guard in guards:
		if not guard is Node3D or not is_instance_valid(guard):continue
		if guard.global_position.distance_to(guard_starts[guard])>0.10:guard_moved+=1
		var area: String="yard" if guard.is_in_group(&"east_prison_yard_guards") else "interior"
		subdivisions[area+"_count"]+=1
		if cam.is_position_in_frustum(guard.global_position+Vector3.UP) and guard.is_visible_in_tree():
			guard_vis+=1
			subdivisions[area+"_in_frustum"]+=1
	var lit_budget: int=clock_node.call("active_lamp_count")
	var line:Dictionary={"name":name_,"minute":int(v.get("minute",780)),"eye":v.eye,"look":v.look,"citizens":starts.size(),
			"citizens_moved_over_10cm":moved,"citizen_centers_in_frustum":vis,"active_real_lamps":lit_budget,
			"indexed_lamp_meshes":get_nodes_in_group(&"district_lamp").size(),"lenses":heat_probes,
			"prison_guards":guards.size(),"prison_guard_centers_visible":guard_vis,"guard_moved_over_10cm":guard_moved,"guard_subdivisions":subdivisions,"runs":rows}
	results.append(line)
	print("EAST_VIEW ",JSON.stringify(line))
	if rendered:
		var image:=root.get_texture().get_image()
		if not image or image.is_empty() or image.save_png(cfg_out.path_join(name_+".png"))!=OK:
			push_error("Cannot save "+name_);quit(3);return

