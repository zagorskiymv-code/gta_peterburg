extends SceneTree
## Standalone instrumentation: copy THIS EXACT script to the pristine and
## candidate checkouts. Use a real renderer, even a labelled software GPU.
## Usage: godot --rendering-method gl_compatibility --fixed-fps 60 --path . \
##   --script /absolute/path/to/this.gd -- /tmp/protected-gpu.json
const OWNERS := [
	"Landmarks/SaintIsaacsCathedral","Landmarks/SaintIsaacGarden","Landmarks/SquareDetails",
	"Landmarks/PalaceSquare","Landmarks/WinterPalace","Landmarks/GeneralStaff",
	"Landmarks/NewHermitage","Landmarks/Admiralty","Landmarks/AlexanderGarden",
	"Infill/UrbanBlocks/IsaacSouthCourtyard","Infill/UrbanBlocks/IsaacWestGarden",
	"Infill/UrbanBlocks/PalaceSidePromenade","NevskyProspekt/IsaacBypass",
	"ResidentialCourts/IsaacGardenLaneCourt","PalaceEastQuarter/EastPrison",
	"PalaceEastQuarter/Linden","PalaceEastQuarter/Linden2","PalaceEastQuarter/Linden3","PalaceEastQuarter/Linden4"]
func _initialize() -> void: go.call_deferred()
func go() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or DisplayServer.get_name()=="headless":
		printerr("Needs a renderer and one output filename; no headless substitution.")
		quit(2); return
	seed(1899)
	change_scene_to_file("res://scenes/world/petersburg_district.tscn")
	await scene_changed
	await RenderingServer.frame_post_draw
	var rows:={}
	var total:=0
	var failure:=false
	for path in OWNERS:
		var parent:=current_scene.get_node_or_null(path)
		if not parent: failure=true; continue
		var signatures:=[]
		for n: MultiMeshInstance3D in parent.find_children("*","MultiMeshInstance3D",true,false):
			var m:=n.multimesh
			if not m: continue
			var data:=m.buffer
			if data.size()==0 and m.instance_count>0: failure=true
			var ctx:=HashingContext.new()
			ctx.start(HashingContext.HASH_SHA256)
			if not data.is_empty(): ctx.update(data.to_byte_array())
			signatures.append([str(parent.get_path_to(n)),var_to_str(n.global_transform),m.instance_count,ctx.finish().hex_encode()])
			total+=m.instance_count
		signatures.sort_custom(func(a,b): return a[0]<b[0])
		rows[path]={"batches":signatures.size(),"sha256":JSON.stringify(signatures).sha256_text()}
	var f:=FileAccess.open(args[0],FileAccess.WRITE)
	if not f: failure=true
	else:
		f.store_string(JSON.stringify({"instances":total,"groups":rows},"\t",true)+"\n")
		f.close()
	print("PROTECTED GPU BUFFERS: ",total," transforms/colour/custom records; failure=",failure)
	quit(1 if failure or total==0 else 0)
