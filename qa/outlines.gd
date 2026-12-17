extends SceneTree

const G = preload("res://scripts/tools/protection/ensemble_geometry.gd")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	seed(1899)
	change_scene_to_file("res://scenes/world/petersburg_district.tscn")
	await scene_changed
	for tick in 2:
		await physics_frame
	var data := G.survey(current_scene)
	var args := OS.get_cmdline_user_args()
	if data.is_empty() or args.size()!=1 or not args[0].is_absolute_path() or args[0].begins_with("res://"):
		quit(1)
		return
	var file := FileAccess.open(args[0],FileAccess.WRITE)
	if not file:
		quit(1)
		return
	file.store_string(JSON.stringify(data,"",true)+"\n")
	file.close()
	print("LIVE PROTECTED OUTLINES: ",data.size())
	quit()
