extends SceneTree

const G = preload("res://scripts/tools/protection/ensemble_geometry.gd")
const S = preload("res://scripts/tools/protection/ensemble_fingerprint.gd")
const Period = preload("res://scripts/ui/period_theme.gd")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	seed(1899)
	var world := preload("res://scenes/world/petersburg_district.tscn").instantiate()
	world.set_meta(&"performance_preferences",preload("res://scripts/ui/game_preferences.gd").new())
	root.add_child(world)
	current_scene=world
	var label_update:=Callable(world.get_node("DistrictHUD"),"_update_game_clock")
	world.get_node("Lighting").minute_changed.disconnect(label_update)
	label_update.call(16*60)
	for i in 2:
		await physics_frame
	var data := G.survey(world)
	var args := OS.get_cmdline_user_args()
	if data.is_empty() or args.size()!=1 or not args[0].is_absolute_path() or args[0].begins_with("res://"):
		quit(1)
		return

	# The unchanged stock snapshot (captured separately) also hashes mutable
	# glyph caches of the single shared font. Compare the TTF bytes and each
	# non-cache property independently; keep the per-cache hashes for review.
	var inspector := S.new()
	var font := Period.typeface()
	if font.resource_path != Period.TYPEFACE_PATH:
		quit(1)
		return
	var f := S.new()
	var source := {"path":font.resource_path,"ttf":FileAccess.get_sha256(font.resource_path),"class":font.get_class()}
	var glyphs := {}
	for prop in font.get_property_list():
		if not int(prop.usage) & PROPERTY_USAGE_STORAGE:
			continue
		var field: String = prop.name
		var value := inspector._digest(inspector._value(font.get(field)))
		if field.begins_with("cache/"):
			glyphs[field]=value
		else:
			source[field]=value
	if source.ttf.is_empty() and not source.has("data"):
		quit(1)
		return
	f._cache[font] = inspector._digest(source)
	var pair := {"hulls":data,"font":source,"world":f.snapshot(world)}
	print("LIVE PROTECTED OUTLINES: ",data.size(),", font fields ",source.size(),", glyph cache fields ",glyphs.size())
	for label in {"outlines":pair,"glyphs":glyphs}:
		var file := FileAccess.open(args[0]+"-"+label+".json",FileAccess.WRITE)
		if not file:
			quit(1)
			return
		file.store_string(JSON.stringify(pair if label=="outlines" else glyphs,"",true)+"\n")
		file.close()
	quit()
