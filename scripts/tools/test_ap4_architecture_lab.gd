extends SceneTree
## Inspect the real, instantiated production district; no fixture stands in for a house or a court.
const Inspector = preload("res://scripts/tools/architecture_lab.gd")
const Overlay = preload("res://scripts/tools/architecture_lab_overlay.gd")
# Keep the historical JSON immutable. Pin both ends of the three specific
# quay migrations; copying the generator's offsets would hide regressions.
# Vector4 is (old X, old Z, new X, new Z). No exemptions for facing or ID.
const QUAY_RETURNS := {
	"Infill/AdditionalFrontages/QuayCustoms@3535,705": Vector4(30.1,7.05,30.1,6.35),
	"Infill/AdditionalFrontages/QuayMerchant@3555,5780": Vector4(30.5,57.8,30.5,56.05),
	"Infill/UrbanBlocks/QuayLodging@8500,-20100": Vector4(85,-204.6,83.05,-204.6),
}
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
	var surveyed := 0
	for key: String in fixture.buildings:
		var record = registry.find_building(StringName(key))
		expect(record!=null,"Missing original registered address: "+key)
		if record and fixture.buildings[key].has("door"):
			legacy_doors += 1
			var a: Array = fixture.buildings[key].door
			var f: Array = fixture.buildings[key].facing
			var expected := Vector2(a[0],a[1])
			if QUAY_RETURNS.has(key):
				var change: Vector4 = QUAY_RETURNS[key]
				expect(expected == Vector2(change.x,change.y),"Original quay survey changed: "+key)
				expected = Vector2(change.z,change.w)
				_check_threshold(record,lab._houses[record.id])
				surveyed += 1
			expect(record.has_main_entrance and Vector2(record.main_entrance.x,record.main_entrance.z).distance_to(expected)<=0.002,"Moved legacy door: "+key)
			expect(Vector2(record.entrance_outward.x,record.entrance_outward.z).distance_to(Vector2(f[0],f[1]))<=0.002,"Rotated legacy door: "+key)
	expect(legacy_doors == 192 and surveyed == 3, "All old entrances and all three quay corrections accounted for")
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

# These are registered outside doors, not scene transitions. Test the actual
# player's capsule over two metres of approach including the address point.
func _check_threshold(record: Resource, house: Node3D) -> void:
	var player: CharacterBody3D = current_scene.get_node("PlayerSpawn/Player")
	var capsule: CollisionShape3D = player.get_node("CollisionShape3D")
	var space := player.get_world_3d().direct_space_state
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = capsule.shape
	query.collision_mask = 1
	query.exclude = [player.get_rid()]
	var portal: MeshInstance3D = house.get_node("DoubleDoor")
	var marker: Vector3 = record.main_entrance
	var face: Vector3 = record.entrance_outward
	var expected := portal.global_position + face * 0.39
	expect(Vector2(expected.x,expected.z).distance_to(Vector2(marker.x,marker.z))<=0.002,
			"Entrance marker follows the real door: "+str(record.id))
	for step in 11:
		var station := marker + face * (step * 0.2)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
				station + Vector3.UP, station - Vector3.UP, 1, query.exclude))
		expect(not hit.is_empty() and absf(hit.position.y - station.y) < 0.10,
				"Quay entrance has a floor: "+str(record.id))
		if hit.is_empty(): continue
		query.transform = Transform3D(Basis.IDENTITY,hit.position + capsule.position + Vector3.UP * 0.065)
		expect(space.intersect_shape(query).is_empty(),"Quay approach blocked: "+str(record.id))


func expect(ok: bool, why: String) -> void:
	checks+=1
	if not ok: failures+=1; push_error(why)
