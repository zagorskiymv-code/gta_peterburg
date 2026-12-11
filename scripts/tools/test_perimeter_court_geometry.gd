extends SceneTree

const Court := preload("res://scripts/world/perimeter_court.gd")
const Registry := preload("res://scripts/world/city_building_registry.gd")

var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var world := Node3D.new()
	world.name = "CourtFixture"
	root.add_child(world)
	var builder := Court.new()
	var material := StandardMaterial3D.new()
	var blocks: Array[Node3D] = []
	for n in 4:
		for s in 3:
			var shape: StringName = [&"rectangle", &"square", &"rhombus"][s]
			var size: Vector2 = [Vector2(27, 21), Vector2(18, 19), Vector2(24, 18)][s]
			blocks.append(builder.build(world, "Court%d_%d" % [n,s], Vector2(s * 45, n * 45),
					size, shape, n, 3, Color("#b09a84"), material, 19.0, 3.0, 0.12))
	# Also exercise a short frontage where a full arch does not fit.
	blocks.append(builder.build(world, "ShortLot", Vector2(135, 0), Vector2(10,10),
			&"square", 0, 2, Color("#b8aa96"), material))
	await physics_frame
	await physics_frame
	var registry := Registry.new()
	world.add_child(registry)
	registry.configure(world)
	_expect(registry.building_ids().size() == 5 * blocks.size(), "Five uniquely registered wings per parcel")
	for block in blocks:
		_check_block(block)
	print("PERIMETER COURT GEOMETRY: %d plots, %d checks, %d failures" % [blocks.size(),checks,failures])
	world.queue_free()
	await process_frame
	quit(int(failures > 0))


func _check_block(block: Node3D) -> void:
	var state := block.get_world_3d().direct_space_state
	var inner: PackedVector2Array = block.get_meta(&"court_inner")
	var outer: PackedVector2Array = block.get_meta(&"court_outer")
	var outside: Vector2 = block.get_meta(&"court_gate_outer")
	var inside: Vector2 = block.get_meta(&"court_gate_inner")
	var normal: Vector2 = block.get_meta(&"court_gate_outward")
	var well_check := block.get_meta(&"court_shape") as StringName
	var edges := []
	for i in 4:
		edges.append(outer[i].distance_to(outer[(i+1)%4]))
	if well_check == &"rhombus":
		_expect(is_equal_approx(edges[0], edges[1])
				and not is_equal_approx(outer[0].distance_to(outer[2]), outer[1].distance_to(outer[3])),
				"True rhombus, not just rotated square")
	elif well_check == &"square":
		_expect(is_equal_approx(edges[0], edges[1]), "Square")
	else:
		_expect(not is_equal_approx(edges[0], edges[1]), "Elongated rectangle")
	var gate_width: float = block.get_meta(&"court_gate_width")
	_expect(gate_width >= 1.8, "Sufficient gate width " + String(block.name))
	# At the centre and towards each corner, cast through the whole building
	# height; the first hit must be the courtyard paving, never a slab of roof.
	for p: Vector2 in [Vector2.ZERO, inner[0]*0.55, inner[1]*0.55, inner[2]*0.55, inner[3]*0.55]:
		var hit := _ray(state, block, p, 23.0, p, -1.0)
		_expect(not hit.is_empty() and hit.collider.name == &"CourtPavingCollision", "Open sky and floor: " + String(block.name))
	# Check three body-height lines through the actual collider from street
	# to well. Also check a wing well away from the gate really is solid.
	var across := Vector2(-normal.y, normal.x)
	for shift: float in [-0.48, 0.0, 0.48]:
		var start := outside + normal*0.8 + across*shift
		var end := inside - normal*0.35 + across*shift
		for h: float in [0.2, 1.0, 1.8]:
			_expect(_ray(state, block, start, h, end, h).is_empty(), "Clear gate " + String(block.name))
	var opposite := ((outside + inside) * -0.5)
	var wing_hit := _ray(state, block, opposite, 23.0, opposite, -1.0)
	_expect(not wing_hit.is_empty() and wing_hit.collider.name == &"PolygonMasonryCollision", "Solid opposite range")
	# The arch passage and the yard share the exact same mesh and level.
	var gate_mid := (inside + outside)*0.5
	var floor_hit := _ray(state, block, gate_mid, 1.0, gate_mid, -1.0)
	_expect(not floor_hit.is_empty() and floor_hit.collider.name == &"CourtPavingCollision"
			and is_equal_approx(block.to_local(floor_hit.position).y, Court.PAVING_Y), "Level gate paving")


func _ray(state: PhysicsDirectSpaceState3D, block: Node3D,
		a: Vector2, ya: float, b: Vector2, yb: float) -> Dictionary:
	return state.intersect_ray(PhysicsRayQueryParameters3D.create(block.to_global(Vector3(a.x,ya,a.y)),
			block.to_global(Vector3(b.x,yb,b.y)),1))


func _expect(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(label)
