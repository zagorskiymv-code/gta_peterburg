extends SceneTree
## Inspect the real, instantiated production district; no fixture stands in for a house or a court.
const Inspector = preload("res://scripts/tools/architecture_lab.gd")
const Overlay = preload("res://scripts/tools/architecture_lab_overlay.gd")
var failures := 0
var checks := 0

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	change_scene_to_file("res://scenes/tools/architecture_lab.tscn")
	await scene_changed
	for i in 5: await physics_frame
	var lab: Inspector = current_scene.get_node("ArchitectureControls")
	var registry = current_scene.get_node("CityBuildingRegistry")
	var fixture: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://docs/authentic-petersburg-4.0/inventory-before.json"))
	var legacy_doors := 0
	for key: String in fixture.buildings:
		var record = registry.find_building(StringName(key))
		expect(record!=null,"Missing original registered address: "+key)
		if record and fixture.buildings[key].has("door"):
			legacy_doors += 1
			var a: Array = fixture.buildings[key].door
			var f: Array = fixture.buildings[key].facing
			expect(record.has_main_entrance and Vector2(record.main_entrance.x,record.main_entrance.z).distance_to(Vector2(a[0],a[1]))<=0.002,"Moved legacy door: "+key)
			expect(Vector2(record.entrance_outward.x,record.entrance_outward.z).distance_to(Vector2(f[0],f[1]))<=0.002,"Rotated legacy door: "+key)
	expect(lab._ids.size()==registry.building_ids().size(),"Lab must index the actual game registry")
	var partial_shells := get_nodes_in_group(&"ap4_service_shells")
	expect(not partial_shells.is_empty(),"Inspected real, streamed cross-wing shells")
	for section in partial_shells:
		var wall := section.get_node("ServiceBrick") as MeshInstance3D
		var roof := section.get_node("ServiceMetalRoof") as MeshInstance3D
		expect(not wall.visibility_parent.is_empty() and not roof.visibility_parent.is_empty()
				and wall.get_node(wall.visibility_parent)==roof.get_node(roof.visibility_parent),
				"Both exact half-shells share a streamed proxy")
	var original := root.get_camera_3d()
	lab.set_open(true)
	lab._fill(1)
	expect(lab._picker.item_count >= 30,"Catalogue has at least 30 configurations")
	for i in lab._picker.item_count:
		lab._picker.select(i); lab._select()
		expect(lab._focus!=null and lab._focus.is_in_group(&"registered_city_buildings"),"Look up built configuration "+lab._picker.get_item_text(i))
		var poses := []
		for v in [Inspector.View.STREET,Inspector.View.YARD,Inspector.View.PLAN,Inspector.View.DISTANT]:
			lab._view.select(v); lab._position_camera(); poses.append(lab._camera.global_transform)
		expect(poses[0]!=poses[1] and poses[1]!=poses[2] and poses[0]!=poses[3],"Four real viewpoints differ")
	lab._fill(2)
	expect(lab._picker.item_count>0,"Live surveyed blocks")
	lab._fill(3)
	expect(lab._picker.item_count>0,"Live surveyed yards")
	for mode in range(1,Overlay.LABELS.size()):
		lab._layers.select(mode); lab._redraw()
		expect(lab._overlay.line_count>0 or lab._overlay.get_child_count()>0,"Rendered measured layer "+str(mode))
	lab.set_open(false)
	expect(lab._overlay.get_child_count()==0 and root.get_camera_3d()==original,"Camera and inspector layers restore")
	print("AP4 ARCHITECTURE LAB: %d old addresses (%d doors), %d surveyed blocks, %d courts, %d built profiles; %d checks; %d failures" %
		[fixture.buildings.size(),legacy_doors,lab._blocks.size(),lab._courts.size(),lab._configurations.size(),checks,failures])
	quit(int(failures>0))

func expect(ok: bool, why: String) -> void:
	checks+=1
	if not ok: failures+=1; push_error(why)
