extends MultiMeshInstance3D
## A single static batch of receiver volumes, not billboards or a second light
## pool. Only the opaque surface in the depth buffer can receive the footprint.
const PROJECTION = preload("res://materials/gas_light_pools.gdshader")
const RADIUS := 7.0
const SECTORS := 64
const FADE_START := 0.40
const MAX_REACH := 26.0

var _material := ShaderMaterial.new()
var _reach := {}


func _init() -> void:
	name = "GroundGasPools"
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_material.shader = PROJECTION
	material_override = _material
	hide()


func configure(centers: PackedVector3Array, budgets: Array) -> void:
	_reach.clear()
	if centers.is_empty():
		multimesh = null
		_material.set_shader_parameter(&"wall_depth", null)
		return

	var proxy := BoxMesh.new()
	proxy.size = Vector3(RADIUS * 2.0, 1.30, RADIUS * 2.0)
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_custom_data = true
	batch.mesh = proxy
	batch.instance_count = centers.size()
	var walls := Image.create_empty(SECTORS, centers.size(), false, Image.FORMAT_R8)
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.new()
	query.collision_mask = 1
	query.hit_from_inside = true
	var rays := PackedVector3Array()
	for k in SECTORS:
		var direction := Vector2.from_angle(TAU * k / SECTORS) * RADIUS
		rays.append(Vector3(direction.x, -2.32, direction.y))

	for i in centers.size():
		var origin := centers[i]
		var site := to_global(origin)
		batch.set_instance_transform(i, Transform3D(Basis.IDENTITY, origin - Vector3.UP * 2.78))
		var reach := _budget_distances(origin, centers, budgets)
		batch.set_instance_custom_data(i, reach)
		_reach[site] = reach
		_sample_walls(space, query, rays, walls, i, site)
	_material.set_shader_parameter(&"wall_depth", ImageTexture.create_from_image(walls))
	_material.set_shader_parameter(&"radius", RADIUS)
	multimesh = batch


func set_profile(tier: int) -> void:
	_material.set_shader_parameter(&"tier", tier)


func fade_light(light: OmniLight3D, site: Vector3, tier: int) -> void:
	var reach: Color = _reach[site]
	var end: float = reach[tier]
	light.distance_fade_enabled = true
	light.distance_fade_begin = end * FADE_START
	light.distance_fade_length = end * (1.0 - FADE_START)


## If k lamps are closer to the eye than this one, they're each at most
## twice its eye distance away. Fade the dynamic accent out *before* that
## possible k-th-neighbour swap, even in a tight square on the lowest tier.
func _budget_distances(center: Vector3, centers: PackedVector3Array, budgets: Array) -> Color:
	var distances := PackedFloat32Array()
	for other in centers:
		var d2 := center.distance_squared_to(other)
		if d2 > 0.0 and d2 < MAX_REACH * MAX_REACH * 9.0:
			distances.append(d2)
	distances.sort()
	var reach := Color(MAX_REACH, MAX_REACH, MAX_REACH, MAX_REACH)
	for i in budgets.size():
		var neighbor: int = budgets[i] - 1
		if distances.size() > neighbor:
			reach[i] = minf(MAX_REACH, sqrt(distances[neighbor]) * 0.43)
	return reach


## Only done at fixture indexing. A lamp's own post is well below the ray
## where it leaves the lantern. Never bake a resident, carriage or player.
func _sample_walls(space: PhysicsDirectSpaceState3D, query: PhysicsRayQueryParameters3D,
		rays: PackedVector3Array, walls: Image, row: int, site: Vector3) -> void:
	var omit: Array[RID] = []
	query.from = site
	query.exclude = omit
	for k in SECTORS:
		query.to = site + rays[k]
		var hit := space.intersect_ray(query)
		while not hit.is_empty() and not hit.collider is StaticBody3D:
			omit.append(hit.rid)
			query.exclude = omit
			hit = space.intersect_ray(query)
		var reach := 1.0
		if not hit.is_empty():
			reach = site.distance_to(hit.position) / rays[k].length()
		walls.set_pixel(k, row, Color(reach, 0, 0))
