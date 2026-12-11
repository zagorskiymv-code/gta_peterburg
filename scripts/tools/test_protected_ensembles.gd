extends SceneTree
## Compare the live world with a committed pre-AP4 reference. By default NEVER
## update a reference. Optional --write only writes an explicit external path.
const S:=preload("res://scripts/tools/protection/ensemble_fingerprint.gd")
const G:=preload("res://scripts/tools/protection/ensemble_geometry.gd")
const P:=preload("res://resources/architecture/protected_zone_surveys.gd")
const REF:="res://docs/evidence/ap4/protected-main-13d6667.json"
func _initialize() -> void: go.call_deferred()
func go() -> void:
	seed(1899)
	var scene:=preload("res://scenes/world/petersburg_district.tscn").instantiate()
	scene.set_meta(&"performance_preferences",preload("res://scripts/ui/game_preferences.gd").new())
	root.add_child(scene)
	current_scene=scene
	for i in 2: await physics_frame
	var world:=current_scene as Node3D
	var failed:=[]
	var f:=S.new()
	var a:=f.snapshot(world)
	var src:=G.survey(world)
	if JSON.stringify(src,"",true)!=JSON.stringify(P.SURVEY,"",true): failed.append("live protected outlines differ")
	# Adversarial control: changing ONE original column transform must invalidate
	# its subtree fingerprint even if mesh/collision counts remain identical.
	var col:=world.get_node("Landmarks/PalaceSquare/AlexanderColumn") as Node3D
	var t:=col.transform
	col.position+=Vector3(0.01,0,0)
	if f.group(world,col).sha256 == a.owners["Landmarks/PalaceSquare/AlexanderColumn"].sha256: failed.append("transform negative control")
	col.transform=t
	var part:=col.find_child("GreyGraniteSteps",true,false) as MeshInstance3D
	var before:=part.material_override
	var fake:=StandardMaterial3D.new()
	fake.albedo_color=Color.MAGENTA
	part.material_override=fake
	if f.group(world,col).sha256 == a.owners["Landmarks/PalaceSquare/AlexanderColumn"].sha256: failed.append("material negative control")
	part.material_override=before
	var coll:=col.find_children("*","CollisionShape3D",true,false)[0] as CollisionShape3D
	var orig_shape:=coll.shape
	var altered:=BoxShape3D.new()
	altered.size=Vector3(0.125,0.25,0.375)
	coll.shape=altered
	if f.group(world,col).sha256 == a.owners["Landmarks/PalaceSquare/AlexanderColumn"].sha256: failed.append("collision negative control")
	coll.shape=orig_shape
	# Simulate a manual/foreign addition with no AP4 registration. It must
	# appear in the independently surveyed static furnishings at the prison gate.
	var rogue:=MeshInstance3D.new()
	rogue.name="ForbiddenManualProp"
	rogue.mesh=BoxMesh.new()
	world.add_child(rogue)
	rogue.global_position=world.get_node("PalaceEastQuarter/EastPrison").global_position
	var census:={}
	f._spatial(world,rogue,{},census)
	rogue.free()
	if census.is_empty(): failed.append("unregistered manual edit not detected")
	var args:=OS.get_cmdline_user_args()
	if args.size()==2 and args[0]=="--write" and args[1].is_absolute_path() and not args[1].begins_with("res://"):
		var save:=FileAccess.open(args[1],FileAccess.WRITE)
		if save:
			save.store_string(JSON.stringify(a,"\t",true)+"\n")
			save.close()
		else: failed.append("cannot write explicit baseline")
	else:
		var old=JSON.parse_string(FileAccess.get_file_as_string(REF))
		if not old is Dictionary:
			failed.append("missing reference")
		else:
			for section in ["owners","source_sha256","furnishings","lighting"]:
				for key in old[section]:
					if not a[section].has(key): failed.append(section+":"+key)
					elif section in ["source_sha256","lighting"]:
						if str(a[section][key])!=str(old[section][key]): failed.append(section+":"+key)
					elif a[section][key].get("sha256")!=old[section][key].get("sha256") or int(a[section][key].get("count",-1))!=int(old[section][key].get("count",-1)): failed.append(section+":"+key)
				for key in a[section]:
					if not old[section].has(key): failed.append("extra "+section+":"+key)
			if a.ground.cells!=old.ground.cells or a.ground.body_hits!=old.ground.body_hits or a.ground.schema!=old.ground.schema: failed.append("ground sample/body count or schema")
			for key in old.ground.tile_sha256:
				if a.ground.tile_sha256.get(key)!=old.ground.tile_sha256[key]: failed.append("ground 16m tile:"+key)
	print("PROTECTED ENSEMBLES: owners=",a.owners.size(),", files=",a.source_sha256.size(),", metre cells=",a.ground.cells,", failures=",failed)
	quit(0 if failed.is_empty() else 1)
