extends SceneTree

## An isolated, magnified, real-renderer diagnostic. City screenshots and timing
## come from benchmark_city_life.gd. Here only the real game's mesh + shader are
## presented, against a blank background so even erroneous below-ground pixels
## would be visible instead of hidden by the pavement depth buffer.
const FIELD = preload("res://scripts/world/rain_contact_field.gd")
var view: SubViewport
var cam: Camera3D
var field: MultiMeshInstance3D
var material: ShaderMaterial
var output: String
var failures:=0

func _initialize()->void:_run.call_deferred()

func _check(test:bool, message:String)->void:
	if not test:
		failures+=1
		push_error(message)

func _shot(label:String)->Image:
	for t in 2:
		await process_frame
		await RenderingServer.frame_post_draw
	var image:=view.get_texture().get_image()
	if not output.is_empty():_check(image.save_png(output.path_join(label+".png"))==OK,"Cannot save "+label)
	return image

func _difference(blank:Image, shot:Image)->Dictionary:
	var n:=0;var l:=shot.get_width();var r:=-1;var top:=shot.get_height();var bottom:=-1
	for y in shot.get_height():
		for x in shot.get_width():
			var a:=shot.get_pixel(x,y);var b:=blank.get_pixel(x,y)
			if maxf(absf(a.r-b.r),maxf(absf(a.g-b.g),absf(a.b-b.b)))>0.02:
				n+=1;l=mini(l,x);r=maxi(r,x);top=mini(top,y);bottom=maxi(bottom,y)
	return {"pixels":n,"left":l,"right":r,"top":top,"bottom":bottom}

func _phase(blank:Image,clock_:float,label:String)->Dictionary:
	material.set_shader_parameter(&"rain_clock",clock_)
	return _difference(blank,await _shot(label))

func _run()->void:
	if DisplayServer.get_name()=="headless":
		push_error("A real rendering backend is required; --headless is not visual evidence")
		quit(2);return
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):output=a.trim_prefix("--out=")
	if not output.is_empty() and (not output.is_absolute_path() or DirAccess.make_dir_recursive_absolute(output)!=OK):quit(2);return
	view=SubViewport.new();view.size=Vector2i(320,256);view.own_world_3d=true
	view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var world:=Node3D.new();view.add_child(world)
	var backdrop:=WorldEnvironment.new();var env:=Environment.new()
	env.background_mode=Environment.BG_COLOR;env.background_color=Color(0.03,0.04,0.05,1)
	backdrop.environment=env;world.add_child(backdrop)
	cam=Camera3D.new();world.add_child(cam);cam.projection=Camera3D.PROJECTION_ORTHOGONAL;cam.size=0.56;cam.near=0.01;cam.far=8
	cam.position=Vector3(0,0.28,1);cam.look_at(Vector3(0,0.10,0));cam.make_current()
	field=FIELD.new();world.add_child(field)
	# One controlled production instance: starts from sky phase zero, first hits
	# (0,0,0), then switches to either stone crown or water ripple and vanishes.
	field.multimesh.visible_instance_count=1;field.multimesh.set_instance_transform(0,Transform3D.IDENTITY)
	field.multimesh.set_instance_custom_data(0,Color(0.5,0.5,0.0,0.5))
	field.custom_aabb=AABB(Vector3(-0.4,-0.2,-0.4),Vector3(0.8,1.8,0.8))
	material=field.material_override as ShaderMaterial
	material.set_shader_parameter(&"field_min",Vector2(-1,-1));material.set_shader_parameter(&"field_max",Vector2(1,1))
	material.set_shader_parameter(&"ceiling_y",1.0);material.set_shader_parameter(&"strength",1.0)
	field.hide()
	var blank:=await _shot("00_reference")
	field.show()
	# Speed seed for instance 0; sample mid-phase rather than at its boundary.
	var h:=fposmod((15.0*0.61803399+0.173)*1.324718,1.0)
	var fall:=1.0/lerpf(13.5,19.0,h)
	var falling:=await _phase(blank,fall-0.010,"01_falling")
	var splash:=await _phase(blank,fall+0.068,"02_pavement_crown")
	var idle:=await _phase(blank,fall+0.172,"03_dry_after_impact")
	field.multimesh.set_instance_custom_data(0,Color(0.5,0.5,0,1.0))
	var ring:=await _phase(blank,fall+0.13,"04_water_ring")
	var after_water:=await _phase(blank,fall+0.28,"05_still_after_ring")
	# Conservative projection of the possible ground footprint. Any pixel
	# below this envelope is below the actual y=0 plane, not merely in front.
	var ground_px:=ceili(maxf(cam.unproject_position(Vector3(0,0,-0.20)).y,cam.unproject_position(Vector3(0,0,0.20)).y))+1
	_check(falling.pixels>12 and splash.pixels>12 and ring.pixels>12,"Real falling streak, pavement splash and water ring must each emit pixels")
	_check(falling.bottom < splash.bottom-5,"Falling ribbon must be above the later contact")
	_check(splash.bottom<=ground_px and ring.bottom<=ground_px,"Impact extends below surface envelope")
	_check(idle.pixels==0 and after_water.pixels==0,"A completed impact must fully disappear")
	_check((ring.right-ring.left)>(falling.right-falling.left) and (splash.right-splash.left)>(falling.right-falling.left),"Splash and ring spread sideways instead of remaining a falling line")
	var result:={"falling":falling,"solid":splash,"water":ring,"after_solid":idle,"after_water":after_water,"plane_lower_bound_px":ground_px,"failures":failures}
	print("RAIN_CONTACT_PIXELS ",JSON.stringify(result))
	if not output.is_empty():
		var record:=FileAccess.open(output.path_join("pixels.json"),FileAccess.WRITE)
		if record:record.store_string(JSON.stringify(result,"  ")+"\n")
		else:failures+=1
	quit(int(failures>0))
