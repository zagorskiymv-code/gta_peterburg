@tool
extends RefCounted

## AP4 post-layout pass. Works from as-built polygon, gate and front-door
## surveys, not from a guessed grid or new address system. No per-frame work.
const Profiles := preload("res://scripts/world/street_profiles.gd")
const Fittings := preload("res://scripts/world/court_fittings.gd")
const Zones := preload("res://scripts/world/protected_zones.gd")
const Record := preload("res://scripts/world/city_building_record.gd")
const Registry := preload("res://scripts/world/city_building_registry.gd")
const G := preload("res://scripts/world/district_geometry.gd")
static var _plaque_font: Font
const Period := preload("res://scripts/ui/period_theme.gd")
const COURT_NAMES := {&"narrow_well":"ДВОРНИЦКАЯ",&"large_rectangular":"БОЛЬШОЙ ДВОРЪ",&"trapezoid":"СКЛАДЪ",&"irregular":"СЛУЖЕБНЫЙ ДВОРЪ",&"through":"ПРОХОДНОЙ ДВОРЪ",&"linked":"ВО ВТОРОЙ ДВОРЪ",&"service":"ДРОВЯНОЙ ДВОРЪ",&"merchant":"ТОВАРНЫЙ ДВОРЪ",&"artisan":"МАСТЕРСКАЯ",&"garden":"ВЪ САДЪ",&"winged":"ВО ФЛИГЕЛЬ",&"intimate":"ДВОРНИЦКАЯ"}

func build(world: Node3D)->void:
	if world.has_meta(&"ap4_street_survey"):return
	var parent:=world.get_node_or_null("StreetDetails") as Node3D
	if not parent:return
	var fittings:=Fittings.new()
	var survey:=Profiles.new().build(world,fittings)
	var root:=G.group(parent,"CourtyardOrnaments")
	var records:Array[Record]=[];var all_doors:=PackedVector2Array()
	for building:Node in world.get_tree().get_nodes_in_group(Registry.GROUP):
		if world.is_ancestor_of(building) and building.has_meta(&"city_building"):
			var rec:=building.get_meta(&"city_building") as Record
			if rec and rec.has_main_entrance:
				records.append(rec);all_doors.append(Vector2(rec.main_entrance.x,rec.main_entrance.z))
	var live_lanes:Array[PackedVector2Array]=[]
	for npc:Node in world.get_tree().get_nodes_in_group(&"street_citizens"):
		if not world.is_ancestor_of(npc) or not npc.get("route"):continue
		var path:Path3D=npc.get("route");var line:=PackedVector2Array()
		if not path.curve:continue
		for i in path.curve.point_count:
			var p:=path.to_global(path.curve.get_point_position(i));line.append(Vector2(p.x,p.z))
		if line.size()>1:
			if not npc.get("open_itinerary"):line.append(line[0])
			live_lanes.append(line)
	var courts:Array[Dictionary]=[];var known:={};var entrances:={}
	for block:Node3D in world.get_tree().get_nodes_in_group(&"ap4_city_block"):
		if not world.is_ancestor_of(block):continue
		for source:Dictionary in block.get_meta(&"ap4_courts",[]):
			if known.has(source.id) or not Zones.allows_polygon(source.polygon):continue
			known[source.id]=true
			var court:=source.duplicate(true);var door_ids:=PackedStringArray()
			for i in records.size():
				if Geometry2D.is_point_in_polygon(all_doors[i],court.polygon):
					var rec:=records[i];door_ids.append(String(rec.id));entrances[rec.id]=rec.main_entrance
			court["door_ids"]=door_ids;courts.append(court)
			for line:PackedVector2Array in court.get("walk_edges",[court.links]):live_lanes.append(line)
	survey["splayed_sills"]=preload("res://scripts/world/courtyard_thresholds.gd").neva(world,courts,root)
	preload("res://scripts/city/courtyard_itineraries.gd").populate(world,courts)
	var obstacle_map:=_obstacles(world,courts)
	var signs:=0;var signed_blocks:={}
	for court:Dictionary in courts:
		fittings.place(court,all_doors,live_lanes,obstacle_map[court.id])
		if not signed_blocks.has(court.block_id) and _court_sign(root,court,records,survey,fittings):
			signs+=1;signed_blocks[court.block_id]=true
	fittings.publish(root)
	survey["court_uses"]=courts;survey["entrances"]=entrances;survey["fittings"]=fittings.props;survey["instances"]=fittings.instances;survey["batches"]=fittings.batches;survey["plaques"]=signs
	world.set_meta(&"ap4_street_survey",survey)

func _court_sign(parent:Node3D,court:Dictionary,records:Array[Record],survey:Dictionary,batches:Fittings)->bool:
	# Attach beside a real registered entry, no imaginary house numbering. The
	# reversible display number uses immutable cadastral key, not build order.
	if not COURT_NAMES.has(court.archetype):return false
	for rec in records:
		if not String(rec.id) in court.door_ids:continue
		var f:=rec.entrance_outward.normalized();var tangent:=Vector3(f.z,0,-f.x)
		var p:=rec.main_entrance-f*.36+tangent*.88+Vector3.UP*1.91
		if not Zones.allows_polygon(Profiles.rectangle(Rect2(Vector2(p.x,p.z)-Vector2.ONE*.62,Vector2.ONE*1.24))):continue
		var road_name: String = ""
		var nearest := 18.0
		for key:String in survey.street_names:
			var site:Dictionary=survey.street_names[key];var rect:Rect2=site.rect
			var at:=Vector2(p.x,p.z);var near:=at.clamp(rect.position,rect.end);var d:=at.distance_to(near)
			if d<nearest:road_name=site.name;nearest=d
		var caption:String = COURT_NAMES[court.archetype] if road_name.is_empty() else road_name
		batches.wall_plate(p-f*.018,f)
		var sign:=Label3D.new();sign.name="OrnamentAddress";sign.text="%s\n№ %d"%[caption,2+absi(String(rec.id).hash())%189];sign.font=_independent_font();sign.font_size=29;sign.pixel_size=.0022;sign.outline_size=4;sign.modulate=Color("ded0a6");sign.outline_modulate=Color("403c34");sign.double_sided=false;sign.shaded=true;sign.position=p;sign.rotation.y=atan2(f.x,f.z);parent.add_child(sign,true);sign.set_meta(&"address_id",rec.id)
		return true
	return false

func _obstacles(world:Node3D,courts:Array[Dictionary])->Dictionary:
	var result := {}
	if courts.is_empty():
		return result
	# Keep exact, inclusive intersections (including zero-width edges). Cull
	# by XZ first so distant static shapes don't probe each courtyard record.
	var areas: Array[Rect2] = []
	for court in courts:
		var obstacles: Array[Rect2] = []
		result[court.id] = obstacles
		var poly: PackedVector2Array = court.polygon
		var area := Rect2(poly[0], Vector2.ZERO)
		for point in poly:
			area = area.expand(point)
		areas.append(area)
	# Static mesh bounds shared by collinear walls must not stand in for their
	# actual geometry: a triangle wing bounding box would fill a skew court.
	# Bodies with authored primitive colliders catch furnishings, planting, carts.
	# Polygon walls themselves are already tested by the inner footprint.
	for node in world.find_children("*","CollisionShape3D",true,false):
		var child:=node as CollisionShape3D
		if child.disabled or not child.shape or not child.get_parent() is StaticBody3D:continue
		var local:AABB
		if child.shape is BoxShape3D:
			var size:Vector3=child.shape.size;local=AABB(-size*.5,size)
		elif child.shape is CylinderShape3D:
			var s:=Vector3(child.shape.radius*2.0,child.shape.height,child.shape.radius*2.0);local=AABB(-s*.5,s)
		else:continue
		var bounds:=child.global_transform*local;var rect:=Rect2(Vector2(bounds.position.x,bounds.position.z),Vector2(bounds.size.x,bounds.size.z))
		for i in areas.size():
			if not rect.intersects(areas[i], true):
				continue
			var court := courts[i]
			var y: float = court.grade
			if bounds.end.y > y + .10 and bounds.position.y < y + 1.6:
				result[court.id].append(rect)
	return result


## The old store signs share Period.typeface(). Shape the new address text in a
## separate FontFile: glyph/size caches are mutable even when the TTF matches.
static func _independent_font() -> Font:
	if not _plaque_font:
		if ResourceLoader.exists(Period.TYPEFACE_PATH):
			_plaque_font=ResourceLoader.load(Period.TYPEFACE_PATH,"FontFile",ResourceLoader.CACHE_MODE_IGNORE) as Font
		if not _plaque_font:
			_plaque_font=Period.typeface().duplicate() as Font
	return _plaque_font
