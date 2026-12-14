extends SceneTree
## Compare the live world with a committed pre-AP4 reference. By default NEVER
## update a reference. Optional --write only writes an explicit external path.
const S:=preload("res://scripts/tools/protection/ensemble_fingerprint.gd")
const G:=preload("res://scripts/tools/protection/ensemble_geometry.gd")
const P:=preload("res://resources/architecture/protected_zone_surveys.gd")
const REF:="res://docs/evidence/ap4/protected-main-13d6667.json"
# Original frozen physics/material/light/source fixture must never be rewritten
# by updating the edition of the camera API. The upstream-only 35b9ff1d and AP4
# worlds independently produce exactly the same snapshot (see evidence).
const CONTRACT_JSON_SHA256:="3bdcdf8dc7467c186a73f6a3254b5c840f26368b07c07c27d1f1be03c7de2007"
const COLONNADE:="scripts/world/landmarks/isaac_colonnade.gd"
const CONTRACT_CAMERA:="58d0dba81ec54217df5d241cf435161788e21d50d783b8a4f545daffdb094b88"
const UPSTREAM_CAMERA:="81780c7c2097f96323557aa3d1e9de8e64789a86ca61d44cbb784b0d3293aa33"

# Saint Isaac’s doorway and window trim, Winter Palace gate course, and
# the decoration shared by the General Staff and its arch subtree, plus the
# New Hermitage portico, facade, and sculpted Atlantes.
# Match BOTH editions, not an allow-list: the fixture stays immutable, and
# neither the old intrusions nor a different change may ship on this path.
const OPENING_OWNERS := {
	"Landmarks/NewHermitage": [
		{"count": 53, "sha256": "57653a33831b54f68364823f5e44c641cd06ea59358cd1a6c016e87b8c4d9ebf"},
		{"count": 169, "sha256": "ac34fe76d0f9b7b1f2eb8c57179ca2f882d61a847807bcb5d4428c56e1b8935f"},
	],
	"Landmarks/SaintIsaacsCathedral": [
		{"count": 4521, "sha256": "55c499bd871edb2374ea8eb497f80a932086a086e478b1739b34c98b5585936b"},
		{"count": 4526, "sha256": "4bc504aca0e26afa64ab4ae12a09f4c9af1c6855d8e56a9832b32c6f96705a7f"},
	],
	"Landmarks/WinterPalace": [
		{"count": 30, "sha256": "d2bf65dce083ffc414baa486e8cdf52f3398d781daac43336d8e03ef1d3ca3b2"},
		{"count": 30, "sha256": "178861b371b1259b0c939698011319cddf88b225409500c776bfaa5e32fe95e1"},
	],
	"Landmarks/GeneralStaff/TriumphalArch": [
		{"count": 36, "sha256": "8e6ac07c0579e5e6b075f3d585329296e785a56166a6925b6f7b1ce1933ee4f6"},
		{"count": 36, "sha256": "0ddf99ddc52350b13cc78414f06561e64c6af8edb8fb965ed113cd856a3f610b"},
	],
	"Landmarks/GeneralStaff": [
		{"count": 305, "sha256": "f7620d8bd5e4b9fb0271d8e430a7a94bbab3424dd7700af86f4f3fce7bbd8472"},
		{"count": 305, "sha256": "4154278ee2add9374032cfa30abe5a88588749a7bffc4b491699e34e5364a7cb"},
	],
}
const OPENING_SOURCES := {
	"scripts/world/landmark_sculpture.gd": [
		"d7ed68920c1c3845aa94d886ddb0660a8727e8a26254d200923fc70d2613db84",
		"6016b0b6b72b4eebc0f37e9fee088a7cbbad5cd415c7f8ea3bf7adab30cf535e",
	],
	"scenes/world/landmarks/isaac/cathedral.tscn": [
		"66f22de3136088cf532113422853c1161935587ed9b90b59eddc7518c2dac31f",
		"20714fbf484eb19577d6538ae20afdcaa487daeb8dfa976cec0976726ed55b0f",
	],
	"scripts/world/landmarks/isaac_interior.gd": [
		"0543fb1acf2eaa9055d8fa4184aeb63f1f6b26cdb6eb33f0e3cc093bcfd1141e",
		"57e29264e00b7f49b63c3f04ee704c4004ffcaef4f66c993360693ed19607534",
	],
	"scripts/world/petersburg_landmarks.gd": [
		"704dd61ebea2dfdd5a1f3006744690b5149d3616efd97477f5de9b2e8df157f4",
		"f67ea6aa3326c5f3dd1d41375a74879f8439c6177ca3d927d21e07cadd860c95",
	],
	"scripts/world/landmarks/general_staff.gd": [
		"d560bc74e8406ed761e59f100b8d641597b0b1e31dff585a5f110e029e742dfe",
		"9e6218e1c500043c6923c54eb2e536cdb043cab236220a22e194625ad9e9639b",
	],
}

# The original fixture predates these resources. Check them separately so
# changes to the shared mesh or distant levels of detail also fail the audit.
const HERMITAGE_FILES := {
	"res://scripts/world/landmarks/new_hermitage.gd": "533f58cd73894500e73f469e4f1e6b0407d9ed704f625b8c8c3b31ba7e57d4bf",
	"res://materials/hermitage_granite.gdshader": "561342a255f2a8ad621fb0c3f06835e0056bcf0581b0cd2653f45ea6fa10fc62",
	"res://resources/architecture/atlas.res": "0a420814dfe28587e9f684e948e665805b395d5ceaf702c073ce0ac9511ab684",
}

static func _expect_openings(reference: Dictionary, failed: Array) -> void:
	for path in HERMITAGE_FILES:
		if FileAccess.get_sha256(path) != HERMITAGE_FILES[path]:
			failed.append("Hermitage resource:" + path)
	for key in OPENING_OWNERS:
		var frozen: Dictionary = reference.owners.get(key, {})
		var first: Dictionary = OPENING_OWNERS[key][0]
		if frozen.get("sha256") != first.sha256 or int(frozen.get("count", -1)) != first.count:
			failed.append("original opening group:" + key)
		else:
			reference.owners[key] = OPENING_OWNERS[key][1]
	for path in OPENING_SOURCES:
		if reference.source_sha256.get(path) != OPENING_SOURCES[path][0]:
			failed.append("original opening source:" + path)
		else:
			reference.source_sha256[path] = OPENING_SOURCES[path][1]

static func _source_ok(path: String, frozen: String, current: String, original_mode: bool) -> bool:
	if path==COLONNADE:
		# ec59b041, inherited by 35b9ff1d, switched to player.get_game_camera().
		# Default release check REQUIRES that exact upstream source; it does not
		# accept reverting the user's work, any third hash or another path.
		return frozen==CONTRACT_CAMERA and current==(CONTRACT_CAMERA if original_mode else UPSTREAM_CAMERA)
	return frozen==current

func _initialize() -> void: go.call_deferred()
func go() -> void:
	seed(1899)
	var scene:=preload("res://scenes/world/petersburg_district.tscn").instantiate()
	scene.set_meta(&"performance_preferences",preload("res://scripts/ui/game_preferences.gd").new())
	root.add_child(scene)
	current_scene=scene
	# --fixed-fps fixes simulation steps, NOT the time shown by the HUD: the
	# day clock uses wall time and can restore a previous session. At 16:05
	# the HUD lazily rasterises a 16-point “5” into the font also used by
	# protected shop signs. Hold only the clock LABEL at the scene's initial
	# 16:00 before its first draw; no world clock, actor, light, protected
	# resource, glyph cache or expected hash is edited or prewarmed.
	var label_update:=Callable(scene.get_node("DistrictHUD"),"_update_game_clock")
	scene.get_node("Lighting").minute_changed.disconnect(label_update)
	label_update.call(16*60)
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
		var original_mode:=args.size()==1 and args[0]=="--original-13d6667"
		if not args.is_empty() and not original_mode: failed.append("unknown verification mode")
		if FileAccess.get_sha256(REF)!=CONTRACT_JSON_SHA256: failed.append("original fixture changed")
		if _source_ok(COLONNADE,CONTRACT_CAMERA,"a third hash",original_mode) or _source_ok("some/other.gd",CONTRACT_CAMERA,UPSTREAM_CAMERA,original_mode):
			failed.append("source transition escaped its exact pin or path")
		if _source_ok(COLONNADE,CONTRACT_CAMERA,UPSTREAM_CAMERA if original_mode else CONTRACT_CAMERA,original_mode):
			failed.append("wrong upstream edition accepted")
		var old=JSON.parse_string(FileAccess.get_file_as_string(REF))
		if not old is Dictionary:
			failed.append("missing reference")
		else:
			if not original_mode:
				_expect_openings(old, failed)
			for section in ["owners","source_sha256","furnishings","lighting"]:
				for key in old[section]:
					if not a[section].has(key): failed.append(section+":"+key)
					elif section=="source_sha256":
						if not _source_ok(str(key),str(old[section][key]),str(a[section][key]),original_mode): failed.append(section+":"+key)
					elif section=="lighting":
						if str(a[section][key])!=str(old[section][key]): failed.append(section+":"+key)
					elif a[section][key].get("sha256")!=old[section][key].get("sha256") or int(a[section][key].get("count",-1))!=int(old[section][key].get("count",-1)): failed.append(section+":"+key)
				for key in a[section]:
					if not old[section].has(key): failed.append("extra "+section+":"+key)
			if a.ground.cells!=old.ground.cells or a.ground.body_hits!=old.ground.body_hits or a.ground.schema!=old.ground.schema: failed.append("ground sample/body count or schema")
			if a.ground.tile_sha256.size()!=old.ground.tile_sha256.size(): failed.append("ground tile count")
			for key in old.ground.tile_sha256:
				if a.ground.tile_sha256.get(key)!=old.ground.tile_sha256[key]: failed.append("ground 16m tile:"+key)
	print("PROTECTED ENSEMBLES: owners=",a.owners.size(),", files=",a.source_sha256.size(),", metre cells=",a.ground.cells,", failures=",failed)
	quit(0 if failed.is_empty() else 1)
