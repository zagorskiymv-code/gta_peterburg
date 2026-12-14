extends MultiMeshInstance3D
## A single static batch of receiver volumes, not billboards or a second light
## pool. Only the opaque surface in the depth buffer can receive the footprint.
const PROJECTION = preload("res://materials/gas_light_pools.gdshader")
const RADIUS := 7.0
const SECTORS := 64
const SAMPLE_STEP := 1.0

var _material := ShaderMaterial.new()
var _handoff := Vector2.ZERO
var _embedded := {}


func _init() -> void:
	name = "GroundGasPools"
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_material.shader = PROJECTION
	material_override = _material
	hide()


func configure(sites: PackedVector3Array) -> void:
	_embedded.clear()
	if sites.is_empty():
		multimesh = null
		_material.set_shader_parameter(&"wall_depth", null)
		return

	var proxy := BoxMesh.new()
	proxy.size = Vector3(RADIUS * 2.0, 1.30, RADIUS * 2.0)
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = proxy
	batch.instance_count = sites.size()
	var walls := Image.create_empty(SECTORS, sites.size(), false, Image.FORMAT_R8)
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.new()
	query.collision_mask = 1
	query.hit_from_inside = true
	var rays := PackedVector3Array()
	for k in SECTORS:
		var direction := Vector2.from_angle(TAU * k / SECTORS) * RADIUS
		rays.append(Vector3(direction.x, -2.32, direction.y))

	for i in sites.size():
		var site := sites[i]
		var origin := to_local(site - Vector3.UP * 2.78)
		batch.set_instance_transform(i, Transform3D(Basis.IDENTITY, origin))
		_sample_walls(space, query, rays, walls, i, site)
	_material.set_shader_parameter(&"wall_depth", ImageTexture.create_from_image(walls))
	_material.set_shader_parameter(&"radius", RADIUS)
	multimesh = batch


## End the accent before the first unselected lamp (or the search radius).
## Keep a margin for BOTH neighbours moving relative to a travelling eye.
## The same interval drives the renderer's smoothstep and the ground shader.
func set_handoff(first_omitted: float) -> bool:
	var end := maxf(0.01, first_omitted - 2.0 * SAMPLE_STEP)
	var start := maxf(0.0, end - clampf(0.35 * end, 2.0, 9.0))
	var interval := Vector2(start, end)
	if _handoff == interval:
		return false
	_handoff = interval
	_material.set_shader_parameter(&"handoff", interval)
	return true


func fade_light(light: OmniLight3D, site: Vector3) -> void:
	# A few legacy fixtures intersect solid masonry. Leave their old local
	# lighting untouched; a through-wall projection would be incorrect.
	if _embedded.has(site):
		if light.distance_fade_enabled:
			light.distance_fade_enabled = false
		return
	if light.distance_fade_enabled and light.distance_fade_begin == _handoff.x:
		return
	light.distance_fade_enabled = true
	light.distance_fade_begin = _handoff.x
	light.distance_fade_length = _handoff.y - _handoff.x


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
		while not hit.is_empty() and (not hit.collider is StaticBody3D or hit.collider is AnimatableBody3D):
			omit.append(hit.rid)
			query.exclude = omit
			hit = space.intersect_ray(query)
		var reach := 1.0
		if not hit.is_empty():
			if hit.normal == Vector3.ZERO and hit.position.is_equal_approx(site):
				# hit_from_inside: all sectors originate inside this solid.
				# The remaining texels of this new row are already zero.
				_embedded[site] = true
				return
			reach = site.distance_to(hit.position) / rays[k].length()
		walls.set_pixel(k, row, Color(reach, 0, 0))
