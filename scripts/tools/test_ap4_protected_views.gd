extends SceneTree
## Extra regression for protected sightlines/third-person gameplay controls, the
## full canal/bridges and additional landmarks. Snapshot from upstream 35b9ff1d,
## independently verified equal on original 13d6667. No in-place update mode.
const F:=preload("res://scripts/tools/protection/ensemble_fingerprint.gd")
const REF:="res://docs/evidence/ap4/protected-views-upstream.json"
const GROUPS:=["Landmarks/SingerHouse","Landmarks/CruiserAurora","Landmarks/ScarletSailsShip","Landmarks/NewHolland",
	"NevskyProspekt/NevaBridge","NevskyProspekt/WideWater","NevskyProspekt/WaterDeathZone","Canal","MissionPoints"]
const SIGHTLINES:=["IsaacSquare","IsaacBypassWest","IsaacColonnade","NevskyIsaac","GeneralStaffArch","PalaceTurn"]
func _initialize() -> void: run.call_deferred()
func run() -> void:
	seed(1899)
	var s:=preload("res://scenes/world/petersburg_district.tscn").instantiate()
	s.set_meta(&"performance_preferences",preload("res://scripts/ui/game_preferences.gd").new())
	root.add_child(s)
	current_scene=s
	var f:=F.new()
	var landmarks:={}
	for path in GROUPS:
		var n:=s.get_node_or_null(path)
		landmarks[path]=f.group(s,n) if n else {"missing":true}
	for j in 4: await physics_frame
	var g:=s.get_node("Landmarks/SaintIsaacsCathedral/ColonnadeAccess")
	var p:=s.get_node("PlayerSpawn/Player")
	var cameras:={}
	for key in ["LowerDoor","UpperDoor"]:
		p.global_position=g.get_node(key).global_position
		p.velocity=Vector3.ZERO
		for j in 9: await physics_frame
		var cam:Camera3D=p.get_game_camera() if p.has_method("get_game_camera") else p.get_node("CameraPivot/SpringArm3D/Camera3D")
		cameras[key]={"active":root.get_camera_3d()==cam,"eye":var_to_str(cam.global_transform),"fov":cam.fov,
			"near":cam.near,"far":cam.far,"avatar":p.character_visual.visible,"position":var_to_str(p.global_position),
			"grounded":p.is_on_floor(),"prompt":g.prompt.text}
	for key in SIGHTLINES: cameras["ReviewViews/"+key]=var_to_str(s.get_node("ReviewViews/"+key).global_transform)
	var expected=JSON.parse_string(FileAccess.get_file_as_string(REF))
	var failed:=[]
	if not expected is Dictionary or not expected.has("landmarks") or not expected.has("cameras"):
		failed.append("missing baseline")
	else:
		# Remove the JSON int/float distinction, not numeric precision.
		var live:Dictionary=JSON.parse_string(JSON.stringify({"landmarks":landmarks,"cameras":cameras},"",true))
		for section in live:
			if live[section].size()!=expected[section].size(): failed.append("set size:"+section)
			for key in live[section]:
				if live[section][key]!=expected[section].get(key): failed.append(section+":"+key)
	print("PROTECTED VIEWS: other groups=",landmarks.size(),"; colonnade player controls=2; view markers=",SIGHTLINES.size(),"; failures=",failed)
	quit(0 if failed.is_empty() else 1)
