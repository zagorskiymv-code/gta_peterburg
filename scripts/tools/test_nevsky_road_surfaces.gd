extends SceneTree
## godot --headless --fixed-fps 60 --script res://scripts/tools/test_nevsky_road_surfaces.gd
## Inspect the shipped scene. A valid collider alone did not catch end-grain
## patches or roads missing from the atlas after their paving shader changed.

const Plan := preload("res://scripts/ui/district_map_plan.gd")
const Period := preload("res://materials/period_street.gdshader")
const COBBLE := preload("res://materials/cobblestone.gdshader")
const STRIPS := "res://scripts/tools/fixtures/ap4_legacy_road_strips.json"
const LANE_SETTS := [
	"Streets/Lane", "Streets/LaneToMain", "Infill/SideStreets/WestLaneLink",
	"Infill/SideStreets/CanalGardenLane", "Infill/SideStreets/SouthernCrossStreet",
	"EastBankQuarter/GardenLane", "EastBankQuarter/GardenLane2", "EastBankQuarter/GardenLane3",
	"EastBankQuarter/SouthQuarterStreet",
]
const TRUNKS := [
	"DistrictEdges/South/MainStreetSeam", "Streets/MainSouth", "Streets/MainStreetBlock/Street/Road",
	"Streets/MainToCrossing", "Streets/CrossStreet", "NevskyProspekt/Avenue/NevskyRoad",
	"Infill/SideStreets/WestStreet", "Canal/StoneBridge/ArchedPaving", "Streets/OuterBankStreet",
	"DistrictEdges/East/CrossStreetSeam", "EastBankQuarter/CrossStreetContinuation",
]
var checks := 0
var failures := 0
var ground: PhysicsDirectSpaceState3D
var map_streets := TriangleMesh.new()
var paved := TriangleMesh.new()
var road_ray := PhysicsRayQueryParameters3D.new()

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	if change_scene_to_file(ProjectSettings.get_setting("application/run/world_scene")) != OK:
		quit(2)
		return
	await scene_changed
	await physics_frame
	if not current_scene.has_node("CitySimulation") or not current_scene.has_node("DistrictHUD/Layout/Minimap"):
		printerr("Production district did not initialise")
		quit(2)
		return
	ground = (current_scene as Node3D).get_world_3d().direct_space_state
	var plan: Plan = current_scene.get_node("DistrictHUD/Layout/Minimap")._plan
	_check_map(plan)
	_check_trunks()
	_check_workshop()
	_check_frontages()
	print("NEVSKY ROAD SURFACES: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))

func _check_map(plan: Plan) -> void:
	# The pause menu copies the HUD's meshes, not the live list of road names.
	var menu := current_scene.get_node("PauseMenu")
	menu._page("Карта")
	var atlas: Plan = menu._map._plan
	_expect(plan._layers.size() == Plan.COLORS.size() and plan._layers == atlas._layers,
			"Pause map and minimap share the complete ink layers")
	var streets := plan._layers[Plan.Ink.STREET]
	var colors: PackedColorArray = streets.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	_expect(not colors.is_empty() and colors[0].to_html() == Plan.COLORS[Plan.Ink.STREET].to_html(),
			"Carriageways retain the atlas street colour")
	map_streets.create_from_faces(streets.get_faces())
	var paths: Array = JSON.parse_string(FileAccess.get_file_as_string(STRIPS)).strips
	_expect(paths.size() == 59, "Use the full pre-AP4 street survey")
	var missing := PackedStringArray()
	for path: String in paths:
		var road := current_scene.get_node_or_null(path) as MeshInstance3D
		if not road or not road.is_visible_in_tree():
			_expect(false, "Missing strip " + path)
			continue
		var mat := road.material_override as ShaderMaterial
		if path in LANE_SETTS:
			_expect(mat and mat.shader == Period and mat.get_shader_parameter(&"pattern") == 4,
					"No lane setts: " + path)
		else:
			_expect(mat and (mat.shader == COBBLE or (mat.shader == Period and mat.get_shader_parameter(&"pattern") in [0, 1, 2])),
					"Not a road material: " + path)
		var center := road.to_global(road.get_aabb().get_center())
		if plan._ink(road) != Plan.Ink.STREET or not _on_map(center):
			missing.append(path)
	_expect(missing.is_empty(), "Missing atlas streets: " + ", ".join(missing))
	print("STREET ATLAS: %d/%d strips" % [paths.size() - missing.size(), paths.size()])
	for path: String in ["EastBankQuarter/EastMarket/MarketPassage", "Infill/UrbanBlocks/StoneMarket/MarketPassage",
			"Landmarks/PalaceSquare/ParadeGround", "Landmarks/SaintIsaacGarden/GardenCourt"]:
		_expect(plan._ink(current_scene.get_node(path)) == Plan.Ink.SQUARE, "Square ownership: " + path)
	_expect(plan._ink(current_scene.get_node("Landmarks/SaintIsaacGarden/Lawn")) == Plan.Ink.GARDEN, "Garden stays green")
	for path: String in ["EastBankQuarter/CraftCourtyard/WorkshopCourtFloor", "Infill/SideStreets/CanalServiceCourt"]:
		_expect(plan._ink(current_scene.get_node(path)) != Plan.Ink.STREET, "Not a through road: " + path)

func _on_map(point: Vector3) -> bool:
	var p := Plan.project(point)
	return not map_streets.intersect_ray(Vector3(p.x, p.y, 1), Vector3.FORWARD).is_empty()

func _check_trunks() -> void:
	# Test the static street, not the roofs of parked cars or passing traffic.
	var moving: Array[RID] = []
	for actor: PhysicsBody3D in current_scene.find_children("*", "PhysicsBody3D", true, false):
		if not actor is StaticBody3D or actor is AnimatableBody3D:
			moving.append(actor.get_rid())
	road_ray.collision_mask = 1
	road_ray.exclude = moving
	var triangles := PackedVector3Array()
	for path: String in TRUNKS:
		var mesh := current_scene.get_node(path) as MeshInstance3D
		var mat := mesh.material_override as ShaderMaterial
		_expect(mesh.is_visible_in_tree() and mat and mat.shader == COBBLE, "Continuous Nevsky stone: " + path)
		triangles.append_array(mesh.global_transform * mesh.mesh.get_faces())
	paved.create_from_faces(triangles)
	# Three lines along each street, including the overlap at WestStreet,
	# both sloped bridge approaches, and the transition to the avenue crown.
	for offset: float in [-2.4, .12, 2.4]:
		for i in range(-180, 178):
			_probe(Vector3(offset, 2, i * .5 + .21))
		for i in range(-156, 398):
			_probe(Vector3(i * .5 + .21, 2, -27 + offset))

func _probe(at: Vector3) -> void:
	var visual := paved.intersect_ray(at, Vector3.DOWN)
	road_ray.from = at
	road_ray.to = at - Vector3.UP * 2.2
	var hit := ground.intersect_ray(road_ray)
	_expect(not visual.is_empty() and not hit.is_empty() and absf(visual.position.y - hit.position.y) < .003,
			"Top collision does not follow the road mesh at %s: %s" % [at, hit.get("collider", "none")])
	_expect(_on_map(at), "Atlas gap at " + str(at))

func _check_workshop() -> void:
	# The raised loading apron and its lamp used to intrude into two lanes.
	var block := current_scene.get_node("Infill/SouthernPerimeterBlocks")
	var apron := block.get_node("WorkshopCourtyard") as MeshInstance3D
	var bounds := apron.global_transform * apron.get_aabb()
	var lamp := block.get_node_or_null("GasLamp") as Node3D
	_expect(bounds.position.z >= 30.999 and lamp and lamp.global_position.z >= 31.4
			and absf(lamp.global_position.y - bounds.end.y) < .003, "Lamp and workshop apron outside WestLaneLink")
	var clearance := PhysicsShapeQueryParameters3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(.8, 1.9, .8)
	clearance.shape = box
	clearance.collision_mask = road_ray.collision_mask
	clearance.exclude = road_ray.exclude
	for x: float in [-40.0, -31.5]:
		var lane := "WestLaneLinkCollision" if x < -32 else "LaneToMainCollision"
		road_ray.from = Vector3(x, 3.0, 30.4)
		road_ray.to = Vector3(x, -.2, 30.4)
		var hit := ground.intersect_ray(road_ray)
		_expect(not hit.is_empty() and hit.collider.name == lane and absf(hit.position.y) < .003,
				"The road stays at grade beside the workshop: " + lane)
		clearance.transform = Transform3D(Basis.IDENTITY, Vector3(x, 1, 30.4))
		_expect(ground.intersect_shape(clearance, 1).is_empty(), "Blocked lane: " + lane)

func _check_frontages() -> void:
	# XYZ = fixed X, first Z, last Z. Probe beyond the old pavement,
	# excluding the street mouths and the SouthernCornerCourt threshold.
	_walk("Streets/SouthFrontageFootway", .065, [
		Vector3(-7.35, 33, 64), Vector3(7.35, 26, 45), Vector3(7.35, 47, 53), Vector3(7.35, 56, 63)])
	_walk("Streets/WestFrontageFootway", .044, [Vector3(-53.5, 31, 65)])
	_walk("EastBankQuarter/LindenFootway", .025, [
		Vector3(102.6, -75, -36), Vector3(143, -75, -36), Vector3(153.8, -75, -36)])
	_walk("EastBankQuarter/OrangeryFootway", .025, [
		Vector3(102.6, -18, 45), Vector3(143, -18, 45), Vector3(153.8, -18, 45)])

func _walk(path: String, grade: float, spans: Array[Vector3]) -> void:
	var mesh := current_scene.get_node_or_null(path) as MeshInstance3D
	if not mesh:
		_expect(false, "Missing frontage walk: " + path)
		return
	var flags := mesh.material_override as ShaderMaterial
	_expect(mesh.is_visible_in_tree() and flags and flags.shader == Period and flags.get_shader_parameter(&"pattern") == 3,
			"Not a flagstone footway: " + path)
	var walk := TriangleMesh.new()
	walk.create_from_faces(mesh.global_transform * mesh.mesh.get_faces())
	for span in spans:
		for i in range(int(span.y) * 2, int(span.z) * 2):
			var p := Vector3(span.x, .23, i * .5 + .125)
			var hit := ground.intersect_ray(PhysicsRayQueryParameters3D.create(p, p - Vector3.UP * .39, 1))
			var visual := walk.intersect_ray(p, Vector3.DOWN)
			_expect(not hit.is_empty() and not visual.is_empty() and absf(hit.position.y - grade) < .003
					and absf(visual.position.y - grade) < .003 and _on_map(p),
					"Frontage pavement, physics or atlas mismatch at " + str(p))

func _expect(ok: bool, reason: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures <= 18:
			printerr(reason)
