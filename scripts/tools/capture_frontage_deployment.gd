extends SceneTree
## Reads actual district instances after building, never the catalogue as a proxy
## for deployment. Optional '-- --report=/absolute/output.json' writes evidence.
const Facades := preload("res://scripts/world/district_facades.gd")
const Registry := preload("res://scripts/world/city_building_registry.gd")
const Design := preload("res://scripts/world/facade_composition.gd")
const Modules := preload("res://scripts/world/frontage_modules.gd")

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/world_scene"))
	await scene_changed
	var profiles := {}; var families := {}; var arches := {}; var samples := {}; var locations := {}
	var protected_crossings: Array[String] = []; var converted := 0
	var all_houses := get_nodes_in_group(Registry.GROUP)
	for building: Node3D in all_houses:
		if not building.has_meta(&"ap4_configuration"): continue
		converted += 1
		var record = building.get_meta(&"city_building")
		var cfg := String(building.get_meta(&"ap4_configuration"))
		profiles[cfg] = int(profiles.get(cfg,0))+1
		var family := String(record.architectural_style); families[family] = int(families.get(family,0))+1
		if not samples.has(cfg): samples[cfg] = String(record.id)
		if not Modules.allowed(building,record.footprint): protected_crossings.append(String(record.id))
		var outer := PackedVector2Array(building.get_meta(&"plan_polygon",record.footprint))
		var edge: int = building.get_meta(&"ap4_street_edges")[0]
		var mid := (outer[edge]+outer[(edge+1)%outer.size()])*0.5
		var world := building.to_global(Vector3(mid.x,0,mid.y))
		locations[String(record.id)] = [cfg,snappedf(world.x,0.01),snappedf(world.z,0.01)]
	for gate: Node3D in current_scene.find_children("*","Node3D",true,false):
		if not gate.has_meta(&"ap4_arch"): continue
		var k := String(gate.get_meta(&"ap4_arch")); arches[k] = int(arches.get(k,0))+1
	var not_deployed: Array[String] = []
	for cfg in Design.all():
		if not profiles.has(String(cfg.id)): not_deployed.append(cfg.id)
	var data := {"registered_buildings":all_houses.size(),"composed_addresses":converted,"used_profiles":profiles.size(),
			"profiles":profiles,"unused_profiles":not_deployed,"families":families,"aperture_types":arches,
			"samples":samples,"street_midpoints_xz":locations,"protected_overlap":protected_crossings}
	print("FRONTAGE DEPLOYMENT: %d registry buildings, %d composed addresses, %d distinct profiles / %d families, arches %s, protected overlaps %d" %
			[all_houses.size(),converted,profiles.size(),families.size(),str(arches),protected_crossings.size()])
	print("UNUSED PROFILES: ",not_deployed)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--report="):
			var file := FileAccess.open(arg.trim_prefix("--report="),FileAccess.WRITE)
			if not file: push_error("Could not write frontage report: "+arg); quit(1); return
			file.store_string(JSON.stringify(data,"\t",true)+"\n")
	quit(int(not protected_crossings.is_empty()))
