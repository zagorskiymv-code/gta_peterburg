extends SceneTree
## Sample the authored playable plan independently of its current generated floor meshes.
## godot --headless --path . --fixed-fps 60 --script res://scripts/tools/test_city_surface_audit.gd

# The island/access bridge and eastern quarter are distinct authored playable areas.
# The far city is a decorative backdrop, not a walkable district. Do not count
# a distant floor or a water plane as support for missing playable land.
const DRY := [
	Rect2(-90, -290, 180, 200), Rect2(-90, -90, 138, 180), Rect2(62, -90, 28, 180),
	Rect2(90, -81, 110, 152), Rect2(13, 96, 35, 38), Rect2(23.8, 90, 5.4, 6),
	Rect2(-91.5, -201, 1.5, 107), # inside the west bypass parapet
	Rect2(48, -32, 14, 10), Rect2(48, 38.45, 14, 3.1), Rect2(48, 64.75, 14, 6.5)
]
const NEW_HOLLAND_WATER := Rect2(5, 90, 57, 59)
const NEW_HOLLAND_ISLAND := Rect2(13, 96, 35, 38)
const STATIC_ROOTS := ["Streets", "Landmarks", "Canal", "NevskyProspekt", "Infill", "Square",
		"QuayAndCourtyardRoutes", "DistrictEdges", "EastBankQuarter"]
const SAMPLE := 0.5

var space: PhysicsDirectSpaceState3D
var ray := PhysicsRayQueryParameters3D.new()
var projected := TriangleMesh.new()
var water_rects: Array[Rect2] = []
var river_rects: Array[Rect2] = []
var totals := {"dry": 0, "physics_gaps": 0, "mesh_gaps": 0, "channel": 0, "water_gaps": 0,
	"water_overlaps": 0, "scenic_river": 0, "scenic_water_gaps": 0, "shared_edge_ray_misses": 0, "road_mouths": 0, "walk_over_roads": 0, "open_water": 0, "blocked_open_water": 0}
var examples := {}

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var scene_path: String = ProjectSettings.get_setting("application/run/world_scene")
	if change_scene_to_file(scene_path) != OK:
		quit(2)
		return
	await scene_changed
	await physics_frame
	space = (current_scene as Node3D).get_world_3d().direct_space_state
	ray.collision_mask = 1
	_build_visual_audit()
	for rect: Rect2 in DRY:
		for zi in ceili(rect.size.y / SAMPLE):
			for xi in ceili(rect.size.x / SAMPLE):
				# Use cell centres, including the last partial cell.
				var p := rect.position + Vector2(minf((xi + 0.5) * SAMPLE, (xi * SAMPLE + rect.size.x) / 2.0),
						minf((zi + 0.5) * SAMPLE, (zi * SAMPLE + rect.size.y) / 2.0))
				_check_dry(p)
	# The elevated fixed spans are deliberately separated by the raised leaves.
	var bridge: Node3D = current_scene.get_node("NevskyProspekt/NevaBridge")
	for meters in range(1, 132):
		if meters >= 50 and meters <= 82:
			continue
		for side in [-9.0, -4.5, 0.0, 4.5, 9.0]:
			var p := bridge.to_global(Vector3(side, 0, -meters))
			_check_dry(Vector2(p.x, p.z), true)
	_check_water()
	_check_street_mouths()
	print("CITY SURFACE AUDIT: ", JSON.stringify(totals))
	if not examples.is_empty():
		printerr("EXAMPLES (world x,z): ", JSON.stringify(examples))
	var failures: int = totals.physics_gaps + totals.mesh_gaps + totals.water_gaps + totals.water_overlaps + totals.scenic_water_gaps + totals.walk_over_roads + totals.blocked_open_water
	quit(1 if failures else 0)

func _build_visual_audit() -> void:
	# A BVH of near-grade, nonvertical geometry from the live scene. This is a
	# CPU geometric coverage test independent of collision, not a GPU screenshot.
	var triangles := PackedVector3Array()
	for root_name: String in STATIC_ROOTS:
		var parent := current_scene.get_node(root_name)
		for mesh: MeshInstance3D in parent.find_children("*", "MeshInstance3D", true, false):
			if mesh.mesh == null or not mesh.is_visible_in_tree():
				continue
			var mat := mesh.material_override as ShaderMaterial
			if mat and mat.shader and mat.shader.resource_path.ends_with("canal_water.gdshader"):
				continue
			var bounds := mesh.global_transform * mesh.get_aabb()
			if bounds.position.y > 3.2 or bounds.end.y < -0.3 or bounds.size.x * bounds.size.z < 0.25:
				continue
			var faces := mesh.mesh.get_faces()
			var tr := mesh.global_transform
			for i in range(0, faces.size(), 3):
				var a := tr * faces[i]
				var b := tr * faces[i+1]
				var c := tr * faces[i+2]
				var normal := (b-a).cross(c-a)
				# Godot's front face is clockwise; retain upward-facing surfaces only.
				if normal.y >= -0.000001 or -normal.y < 0.45 * normal.length() or minf(a.y, minf(b.y, c.y)) < -0.3 or maxf(a.y, maxf(b.y, c.y)) > 3.2:
					continue
				triangles.append(a)
				triangles.append(b)
				triangles.append(c)
	projected.create_from_faces(triangles)
	# Actual water (not the city substrate or image-space colour) must cover its known channels.
	for mesh: MeshInstance3D in current_scene.find_children("*", "MeshInstance3D", true, false):
		var mat := mesh.material_override as ShaderMaterial
		if not mesh.mesh is PlaneMesh or not mat or not mat.shader or not mat.shader.resource_path.ends_with("canal_water.gdshader"):
			continue
		var b := mesh.global_transform * mesh.get_aabb()
		if absf(b.get_center().y + 2.85) < 0.08:
			river_rects.append(Rect2(b.position.x, b.position.z, b.size.x, b.size.z))
		if absf(b.get_center().y + 2.35) < 0.08:
			water_rects.append(Rect2(b.position.x, b.position.z, b.size.x, b.size.z))

func _check_dry(p: Vector2, bridge_span := false) -> void:
	totals.dry += 1
	var from := Vector3(p.x, 3.3, p.y)
	var to := Vector3(p.x, -0.30, p.y)
	ray.from = from
	ray.to = to
	if space.intersect_ray(ray).is_empty():
		# A ray precisely on a shared edge of two rotated deck triangles can
		# miss both at float precision. Require BOTH adjacent points (1 mm)
		# to hit the authored bridge deck at matching heights, never plain land.
		if bridge_span and _is_shared_deck_edge(from, to):
			totals.shared_edge_ray_misses += 1
		else:
			_problem("physics_gaps", p)
	if projected.intersect_ray(from, (to-from).normalized()).is_empty():
		_problem("mesh_gaps",p)

func _is_shared_deck_edge(from: Vector3, to: Vector3) -> bool:
	var heights := PackedFloat32Array()
	for sign_x in [-1.0, 1.0]:
		var offset := Vector3.RIGHT * float(sign_x) * 0.001
		ray.from = from + offset
		ray.to = to + offset
		var hit := space.intersect_ray(ray)
		if hit.is_empty() or hit.collider.name not in [&"BridgeRoadCollision", &"BridgeFootwaysCollision"]:
			return false
		heights.append(hit.position.y)
	return absf(heights[0] - heights[1]) < 0.003

func _check_water() -> void:
	# Common southern background extent of both banks. Its open water is
	# scenery only: never demand a solid crossing or a collision floor here.
	for z in range(795, 860):
		for x in range(-210, -110):
			var p := Vector2(x + 0.5, z + 0.5)
			totals.scenic_river += 1
			var covered := false
			for r in river_rects:
				if r.has_point(p):
					covered = true
					break
			if not covered:
				_problem("scenic_water_gaps", p)
	for zi in int(NEW_HOLLAND_WATER.size.y)*2:
		for xi in int(NEW_HOLLAND_WATER.size.x)*2:
			var p := NEW_HOLLAND_WATER.position + Vector2((xi+0.5)*SAMPLE, (zi+0.5)*SAMPLE)
			if NEW_HOLLAND_ISLAND.has_point(p):
				continue
			totals.channel += 1
			var count := 0
			for wet in water_rects:
				if wet.has_point(p):
					count += 1
			if count != 1:
				_problem("water_gaps" if count == 0 else "water_overlaps",p)
	# Three canal reaches, west and south island channels, the Neva and its open span.
	var bridge: Node3D = current_scene.get_node("NevskyProspekt/NevaBridge")
	var raised := bridge.to_global(Vector3(0, 0, -66))
	for p: Vector2 in [Vector2(55, -65), Vector2(55, 10), Vector2(55, 52),
			Vector2(9,124), Vector2(30,140), Vector2(-125,-100), Vector2(raised.x,raised.z)]:
		totals.open_water += 1
		ray.from = Vector3(p.x, 2, p.y)
		ray.to = Vector3(p.x, -1.9, p.y)
		if not space.intersect_ray(ray).is_empty():
			_problem("blocked_open_water",p)

func _check_street_mouths() -> void:
	var positions: Array[Vector2] = []
	for x in [98.0,149.0,195.0]:
		for z in [-33.5,-20.5]:
			positions.append(Vector2(x,z))
	for x in [-6.0,6.0]:
		positions.append(Vector2(x,-27.0))
		positions.append(Vector2(x,68.0))
	for p in positions:
		totals.road_mouths += 1
		ray.from = Vector3(p.x,0.22,p.y)
		ray.to = Vector3(p.x,-0.01,p.y)
		var hit := space.intersect_ray(ray)
		if hit.is_empty():
			_problem("walk_over_roads",p)
			continue
		var road_names := ["EastQuayLaneCollision", "GardenLaneCollision", "WorkshopLaneCollision",
				"CrossStreetCollision", "SouthernCrossStreetCollision", "SouthCrossStreetWestCollision"]
		if str(hit.collider.name).rstrip("0123456789") not in road_names:
			_problem("walk_over_roads",p)

func _problem(key: String, p: Vector2) -> void:
	totals[key] += 1
	if not examples.has(key):
		examples[key] = []
	if examples[key].size() < 12:
		examples[key].append([p.x,p.y])
