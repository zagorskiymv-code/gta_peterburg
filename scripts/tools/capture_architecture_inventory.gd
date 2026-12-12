extends SceneTree
## Same script works on both revisions. Export meters in GLOBAL X,Z; not a new city generator.
## godot --headless --path . --script /absolute/path/to/this.gd -- /tmp/city-inventory.json

func _initialize() -> void:
	_run.call_deferred()

static func xy(v: Vector2) -> Array:
	return [snappedf(v.x, 0.001), snappedf(v.y, 0.001)]

static func polygon(node: Node3D, points: PackedVector2Array) -> Array:
	var result := []
	for p in points:
		var w := node.to_global(Vector3(p.x, 0, p.y))
		result.append(xy(Vector2(w.x, w.z)))
	return result

static func global_polygon(points: PackedVector2Array) -> Array:
	var result := []
	for p in points:
		result.append(xy(p))
	return result

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		printerr("Pass an output JSON path after --"); quit(2); return
	change_scene_to_file("res://scenes/world/petersburg_district.tscn")
	await scene_changed
	for i in 4:
		await physics_frame
	var world := current_scene as Node3D
	var inventory := {"buildings":{}, "blocks":{}, "courts":{}, "arches":{}, "zones":[],
		"counts":{}, "source_groups":{}, "legacy_perimeter":{}}
	var zone_path := "res://scripts/world/protected_zones.gd"
	var rules = load(zone_path) if ResourceLoader.exists(zone_path) else null
	var entrances := 0
	var used_styles := {}
	for house: Node3D in get_nodes_in_group(&"registered_city_buildings"):
		if not world.is_ancestor_of(house):
			continue
		var r = house.get_meta(&"city_building")
		var stats := {"footprint":polygon(house,r.footprint), "purpose":r.purpose, "style":r.architectural_style,
			"configuration":house.get_meta(&"ap4_configuration",""), "floors":r.floors, "district":r.district}
		if rules:
			var points := PackedVector2Array()
			for coord: Array in stats.footprint: points.append(Vector2(coord[0],coord[1]))
			var envelope := Geometry2D.offset_polygon(points,1.10,Geometry2D.JOIN_MITER)
			stats.guard = rules.rejection_reason(envelope[0]) if envelope.size()==1 else "invalid envelope"
			var group: Node = house
			while group and group!=world:
				if group.has_meta(&"court_outer"):
					stats.legacy_block = str(world.get_path_to(group));break
				group = group.get_parent()
			stats.actual_parent = str(world.get_path_to(house.get_parent()))
		if r.has_main_entrance:
			entrances += 1
			stats.door = xy(Vector2(r.main_entrance.x, r.main_entrance.z))
			stats.facing = xy(Vector2(r.entrance_outward.x, r.entrance_outward.z))
		used_styles[r.architectural_style] = true
		if inventory.buildings.has(r.id):
			printerr("Duplicate ID: ",r.id); quit(1); return
		inventory.buildings[r.id] = stats
	for block: Node3D in get_nodes_in_group(&"perimeter_courtyards"):
		if world.is_ancestor_of(block):
			inventory.legacy_perimeter[str(world.get_path_to(block))] = polygon(block,block.get_meta(&"court_outer"))
	for block: Node3D in get_nodes_in_group(&"ap4_city_block"):
		if not world.is_ancestor_of(block): continue
		var key := str(world.get_path_to(block))
		var list := []
		for yard: Dictionary in block.get_meta(&"ap4_courts",[]):
			var gates := []
			for gate: Dictionary in yard.gates:
				gates.append({"id":str(gate.id), "outer":xy(gate.outer), "inner":xy(gate.inner), "width":gate.width})
			inventory.courts[yard.id] = {"block":key,"archetype":yard.archetype,
				"polygon":global_polygon(yard.polygon),"gates":gates,"links":global_polygon(yard.links)}
			list.append(yard.id)
		var members := []
		for house: Dictionary in block.get_meta(&"ap4_households",[]): members.append(String(house.id))
		inventory.blocks[key] = {"courts":list, "original_courts":block.get_meta(&"ap4_before_courts",1),
			"parcel":global_polygon(block.get_meta(&"ap4_parcel",PackedVector2Array())),
			"registered_households":members}
	# All and ONLY real vaults built by the production module carry this cover and collision.
	for cover: Node3D in get_nodes_in_group(&"rain_arch_cover"):
		var gate := cover.get_parent() as Node3D
		if gate != null and world.is_ancestor_of(gate) and gate.has_node("VaultCollision"):
			inventory.arches[str(world.get_path_to(gate))] = xy(Vector2(gate.global_position.x,gate.global_position.z))
	if rules:
		for z: Dictionary in rules.zones():
			inventory.zones.append({"id":z.id,"kind":z.kind,"source":z.source,"polygon":global_polygon(z.polygon)})
	var chunks = world.get_node("CityRenderChunks")
	inventory.counts = {"addresses":inventory.buildings.size(),"entrances":entrances,
		"legacy_perimeter_blocks":inventory.legacy_perimeter.size(),"masonry_arches":inventory.arches.size(),
		"deployed_ap4_blocks":inventory.blocks.size(),"deployed_ap4_courts":inventory.courts.size(),
		"hlod_chunks":chunks.chunk_count(),"used_registry_styles":used_styles.keys().size()}
	var out := FileAccess.open(args[0], FileAccess.WRITE)
	if not out:
		printerr("Cannot open: ",args[0]); quit(2); return
	out.store_string(JSON.stringify(inventory,"\t",true))
	out.close()
	print("ARCHITECTURE INVENTORY: ",inventory.counts)
	quit(0)
