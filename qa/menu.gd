extends SceneTree
const Preferences = preload("res://scripts/ui/game_preferences.gd")
const Wallet = preload("res://scripts/systems/wallet.gd")
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, test: String) -> void:
	if not ok:
		printerr("FAIL ",test)
		failures += 1

func _run() -> void:
	if not OS.has_environment("M1_RELEASE_SANDBOX") or not OS.get_user_data_dir().begins_with(OS.get_environment("M1_RELEASE_SANDBOX")+"/"):
		push_error("A disposable HOME must be configured")
		quit(2)
		return
	seed(1899)
	var args := OS.get_cmdline_user_args()
	if args.size()!=2 or args[0] not in ["free","story","continue"] or not args[1].is_valid_int() or int(args[1]) not in range(5):
		quit(2)
		return
	var arg := args[0]
	var tier := int(args[1])
	var prefs := Preferences.new()
	prefs.use_preset(tier)
	var next := {"free":["Свободная игра","petersburg_district"],"story":["Начать сюжет","new_game"],"continue":["Продолжить сюжет","continue_game"]} 
	var task: Array = next[arg]
	if arg=="story" and FileAccess.file_exists(Wallet.SAVE_PATH):
		printerr("Refusing to overwrite an existing save.")
		quit(1)
		return
	var started := Time.get_ticks_usec()
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	for tick in 3600:
		await process_frame
		if not current_scene._intro or not current_scene._intro.is_running():
			break
	_check(_click("Настройки") and _click("Графика"),"open graphics settings")
	var picked := false
	for field: OptionButton in current_scene.find_children("*","OptionButton",true,false):
		if field.is_visible_in_tree() and field.get_item_count()==6 and field.get_item_text(1)=="Low":
			field.select(tier+1)
			field.item_selected.emit(tier+1)
			picked=true
			break
	_check(picked,"graphics preset selected in menu")
	await process_frame
	var saved := Preferences.new()
	saved.load_values()
	_check(saved.city_detail==prefs.city_detail and saved.shadow_quality==prefs.shadow_quality and
		saved.texture_quality==prefs.texture_quality and saved.weather_quality==prefs.weather_quality and
		saved.render_scale==prefs.render_scale and saved.scaling_method==prefs.scaling_method and
		saved.dynamic_resolution==prefs.dynamic_resolution and saved.reflections==prefs.reflections and
		saved.antialiasing==prefs.antialiasing and saved.npc_simulation_distance==prefs.npc_simulation_distance,
		"preset saved without graphics changes")
	var button_ok := false
	var t0 := Time.get_ticks_usec()
	for button: Button in current_scene.find_children("*","Button",true,false):
		if button.text != task[0] or not button.is_visible_in_tree() or button.disabled:
			continue
		button_ok = true
		button.pressed.emit()
		break
	if not button_ok:
		printerr("Unavailable ", task[0])
		quit(1)
		return
	var expected := "res://scenes/world/%s.tscn" % task[1]
	var ready := false
	var deadline:=Time.get_ticks_msec()+220000
	while Time.get_ticks_msec()<deadline:
		OS.delay_msec(3)
		await process_frame
		if current_scene and current_scene.scene_file_path == expected:
			ready = true
			break
	if not ready:
		printerr("Scene never loaded: ", expected)
		quit(1)
		return
	var t1 := Time.get_ticks_usec()
	for i in 15:
		await process_frame
	var world := current_scene
	var opening := world.get_node_or_null("NewHollandOpening")
	_check((opening!=null)==(arg=="story"),"correct intro")
	if opening:
		var key := InputEventKey.new()
		key.pressed=true
		key.physical_keycode=KEY_SPACE
		root.push_input(key)
		key=InputEventKey.new()
		key.physical_keycode=KEY_SPACE
		root.push_input(key)
	for i in 12:
		await process_frame
	_check(not paused,"unpaused")
	var scale := root.scaling_3d_scale
	_check(root.use_taa==(prefs.antialiasing==3),"configured AA")
	_check(absf(scale-prefs.render_scale)<.001 or (prefs.dynamic_resolution and scale>=prefs.resolution_min-.001 and scale<=prefs.render_scale+.001),"configured scale")
	_check(world.get_node("PauseMenu")._settings.city_detail==prefs.city_detail,"correct city detail")
	var player := world.get_node("PlayerSpawn/Player") as CharacterBody3D
	var mission := world.get_node("MissionManager")
	var id: String = mission._mission.id if mission._mission else ""
	_check(id == ("" if arg=="free" else "again_twenty_five"),"campaign")
	if arg!="free":
		var file := ConfigFile.new()
		_check(file.load(Wallet.SAVE_PATH)==OK,"save present")
		_check(file.get_value("campaign","current_mission","")==id,"saved mission")
		_check(file.get_value(id,"stage",-1)==mission.step_index,"saved step")
	var residents := get_nodes_in_group("street_citizens")
	var starts := {}
	for n: Node3D in residents:
		starts[n.name]=n.global_position
	var begin := player.global_position
	var grounded := 0
	if arg=="free":
		Input.action_press("move_forward")
	for tick in 100:
		await physics_frame
		if player.is_on_floor(): grounded+=1
	Input.action_release("move_forward")
	var moved := 0
	for n: Node3D in residents:
		if n.global_position.distance_to(starts[n.name])>.15: moved+=1
	var d := begin.distance_to(player.global_position)
	_check(residents.size()>=300,"resident census")
	_check(moved>0,"moving citizens")
	if arg=="free":
		_check(d>1.5 and d<2.6,"normal W movement")
		_check(grounded>=90,"grounded")
	print("PRESET_MENU ",JSON.stringify({"mode":arg,"tier":tier,"scale":scale,"taa":root.use_taa,"city":world.scene_file_path,"mission":id,"step":mission.step_index,"status":mission.status,"citizens":residents.size(),"moving":moved,"start":str(begin),"end":str(player.global_position),"grounded":grounded,"walk_m":d,"intro_ms":(t0-started)/1000.0,"menu_to_scene_ms":(t1-t0)/1000.0,"failures":failures}))
	quit(1 if failures>0 else 0)

func _click(label: String) -> bool:
	for button: Button in current_scene.find_children("*","Button",true,false):
		if button.text == label and button.is_visible_in_tree() and not button.disabled:
			button.pressed.emit()
			return true
	return false
