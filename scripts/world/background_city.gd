@tool
extends RefCounted

const Vegetation = preload("res://scripts/world/district_vegetation.gd")
const G = preload("res://scripts/world/district_geometry.gd")
const BACKDROP_SOUTH_Z := 860.0
const RIVER_NORTH_Z := -1145.0
const CanalPlan = preload("res://scripts/world/canal_plan.gd")
const Surfaces = preload("res://scripts/world/district_surfaces.gd")
const WATER := preload("res://materials/canal_water.gdshader")
const DEATH = preload("res://scripts/world/water_death_zone.gd")

enum Detail { NEAR, MIDDLE, FAR }

var unit := BoxMesh.new()
var gabled := PrismMesh.new()
var pavement := Surfaces.make(Color("#8b8c81"), Surfaces.Finish.GRAVEL)
var road := G.solid_material(Color("#646a68"))
var walk := G.solid_material(Color("#a39b89"))
var courtyard_grass := Surfaces.make(Color("#728053"), Surfaces.Finish.LAWN)
var granite := G.solid_material(Color("#8a8d85"))
var trim := Surfaces.make(Color("#baaf97"), Surfaces.Finish.CUT_STONE)
var windows := G.solid_material(Color("#454f51"))
var flue_brick := Surfaces.brick(Color("#825a4d"))
var roofs: Array[Material] = []
var walls: Array[Material] = []
var row_batches: Dictionary = {}


func build(district: Node3D) -> void:
	var city := G.group(district, "BackgroundCity")
	var near := G.group(city, "Near")
	var middle := G.group(city, "Middle")
	var far := G.group(city, "Far")
	for tint in ["#b8a58a", "#8f9d83", "#af8377", "#bfa371", "#8b9d9f", "#aa947d"]:
		walls.append(Surfaces.make(Color(tint), Surfaces.Finish.PLASTER))
	for tint in ["#435653", "#4e535c", "#674d46"]:
		roofs.append(Surfaces.make(Color(tint), Surfaces.Finish.SHEET_METAL))
	_base(city)
	_east(near, middle, far)
	_north(near, middle, far)
	_south(near, middle, far)
	_river(city, near, middle, far)
	_skyline(far)
	for entry: Dictionary in row_batches.values():
		_batch(entry.parent, entry.title, entry.mesh, entry.material, entry.transforms,
				entry.detail, Transform3D(Basis.IDENTITY, entry.anchor))
	row_batches.clear()


func _base(city: Node3D) -> void:
	# The south mask leaves the canal, the island and their navigable channels uncovered.
	var dry_ground: Array[Vector4] = [Vector4(90, -290, 845, 149), Vector4(-92, -1080, 845, -290),
			Vector4(-92, 90, 5, 149), Vector4(62, 90, 90, 149),
			Vector4(-92, 149, 48, 268), Vector4(62, 149, 845, 268), Vector4(-92, 268, 845, BACKDROP_SOUTH_Z)]
	city.set_meta(&"dry_ground", dry_ground)
	for rect in dry_ground:
		_surface(city, "CityGround", rect, pavement, -0.085)
	var sea := PlaneMesh.new()
	sea.size = Vector2(1210, BACKDROP_SOUTH_Z - RIVER_NORTH_Z)
	var material := ShaderMaterial.new()
	material.shader = WATER
	material.set_shader_parameter(&"river_exposure", 0.95)
	var at := Vector3(-694.9, -2.85, (BACKDROP_SOUTH_Z + RIVER_NORTH_Z) * 0.5)
	var water := G.mesh_part(city, "DistantNeva", at, sea, material)
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Replace the old outer-water fall zone with one aligned to this one water plane.
	DEATH.add_at_surface(city, at, sea.size)
	var southern_cut := PlaneMesh.new()
	var lower_canal := CanalPlan.lower_canal()
	southern_cut.size = lower_canal.size
	var canal_material := material.duplicate() as ShaderMaterial
	canal_material.set_shader_parameter(&"river_exposure", 0.0)
	var center := lower_canal.get_center()
	var canal := G.mesh_part(city, "DistantCanal", Vector3(center.x, -2.35, center.y),
			southern_cut, canal_material)
	canal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	DEATH.add_at_surface(city, canal.position, southern_cut.size)


func _east(near: Node3D, middle: Node3D, far: Node3D) -> void:
	var bands := [Vector2(80.0, 130.0), Vector2(-115.5, -91.5), Vector2(-176.0, -127.3),
			Vector2(-244.0, -194.5), Vector2(-287.5, -257.7)]
	for band: Vector2 in bands:
		var start := Vector2(98, band.y)
		var end := Vector2(98, band.x)
		_perimeter(near, middle, start, end, 30, Detail.NEAR, int(band.y) + 440)
		_perimeter(middle, middle, start + Vector2(43, 0), end + Vector2(43, 0),
				33, Detail.MIDDLE, int(band.y) + 764)
	for cross: Vector2 in [Vector2(-33,-21),Vector2(65,72),Vector2(-126,-117),Vector2(-191,-181),Vector2(-255.4,-247.4)]:
		_surface(near, "CrossStreetContinuation", Vector4(90,cross.x,196,cross.y), road, -0.060)
	for lane_x in [Vector2(90, 97), Vector2(129, 140), Vector2(175, 184)]:
		_surface(near, "EastLongitudinalStreet", Vector4(lane_x.x, -289, lane_x.y, 149), road, -0.061)
	for x in [215.0, 274.0, 360.0, 475.0]:
		for z in [-280.0,-200.0,-120.0,-40.0,40.0]:
			# Leave the church parcel and its forecourt at X 251 / Z -206.
			_perimeter(far, far, Vector2(x,z+52), Vector2(x,z), 36,
					Detail.FAR, int(x)+int(z)+632)


func _north(near: Node3D, middle: Node3D, far: Node3D) -> void:
	var bands := [Vector2(-86.0,-43.0),Vector2(-35.0,4.0),Vector2(12.0,56.0),Vector2(64.0,107.0),
			Vector2(115.0,157.0),Vector2(165.0,211.0)]
	for band: Vector2 in bands:
		var start := Vector2(band.y,-299)
		var end := Vector2(band.x,-299)
		_perimeter(near, middle, start, end, 31, Detail.NEAR, int(band.y)+94)
		_perimeter(middle, middle, start + Vector2(0,-42), end + Vector2(0,-42),
				30, Detail.MIDDLE, int(band.y)+954)
	for line: Vector2 in [Vector2(-43,-35),Vector2(4,12),Vector2(56,64),
			Vector2(107,115),Vector2(157,165)]:
		_surface(near, "NorthernLaneContinuation", Vector4(line.x,-371,line.y,-290), road,-0.06)
	for lane_z in [Vector2(-339, -332), Vector2(-380, -373)]:
		_surface(near, "NorthernCrossStreet", Vector4(-90, lane_z.x, 209, lane_z.y), road, -0.061)
	for z in [-381.0,-433.0,-495.0,-590.0]:
		for x in [-78.0,-10.0,58.0,126.0,194.0]:
			if z == -433.0 and x == -78.0:
				continue # Skyline steeple at X -46 / Z -430.
			_perimeter(far, far, Vector2(x+53,z),Vector2(x,z),36,Detail.FAR,int(x)-int(z))


func _south(near: Node3D, middle: Node3D, far: Node3D) -> void:
	for band: Vector2 in [Vector2(-88,-57),Vector2(-48,-8),Vector2(75,88)]:
		_perimeter(near, middle, Vector2(band.x,101),Vector2(band.y,101),
				35,Detail.NEAR,int(band.y)+91)
	for z in [151.0,192.0,233.0]:
		for band: Vector2 in [Vector2(-88,-57),Vector2(-48,-10),Vector2(8,46),Vector2(64,99)]:
			_perimeter(middle,middle,Vector2(band.x,z),Vector2(band.y,z),
					30,Detail.MIDDLE,int(z)+int(band.y))
	for z in [284.0,350.0,428.0,526.0]:
		for band: Vector2 in [Vector2(-88,-40),Vector2(-31,-8),Vector2(8,56),Vector2(65,111),Vector2(120,170)]:
			_perimeter(far,far,Vector2(band.x,z),Vector2(band.y,z),
					37,Detail.FAR,int(z)+int(band.y))
	for center_z in [188.0, 229.0]:
		for bank in [Vector2(-92, 47), Vector2(63, 106)]:
			_surface(middle, "SouthernCrossStreet", Vector4(bank.x, center_z - 3, bank.y, center_z + 3), road, -0.061)
	_surface(near,"SouthernAxialStreet",Vector4(-4,90,4,272),road,-0.06)
	_surface(near,"SouthWestLane",Vector4(-56,90,-49,198),road,-0.06)
	_surface(near,"OuterQuayContinuation",Vector4(68,90,74,149),road,-0.06)
	for bank: Vector3 in [Vector3(4.88,119.5,59), Vector3(62.12,119.5,59)]:
		G.box(near,"HollandDistantQuay",Vector3(bank.x,-1.46,bank.y),Vector3(0.26,2.82,bank.z),granite)
	G.box(near,"HollandFarQuay",Vector3(26.5,-1.46,149),Vector3(43,2.82,0.26),granite)
	var canal := CanalPlan.lower_canal()
	for x in [canal.position.x - 0.15, canal.end.x + 0.15]:
		G.box(middle,"CanalGraniteEdge",Vector3(x,-1.39,canal.get_center().y),Vector3(0.32,2.47,canal.size.y),granite)


func _perimeter(front: Node3D, rear: Node3D, start: Vector2, end: Vector2,
		block_depth: float, detail: Detail, seed_value: int) -> void:
	var tangent := (end - start).normalized()
	var inward := Vector2(-tangent.y, tangent.x)
	var length := start.distance_to(end)
	var house_depth := 11.35 if detail != Detail.FAR else 13.0
	var return_depth := minf(9.0, (length - 4.0) * 0.5)
	var rear_offset := inward * block_depth
	var rear_detail := Detail.MIDDLE if detail == Detail.NEAR else detail
	var front_row := _row(front, start, end, detail, seed_value, house_depth)
	front_row.set_meta(&"block_depth", block_depth)
	_row(rear, end + rear_offset, start + rear_offset, rear_detail, seed_value + 1, house_depth)
	if return_depth < 5.0:
		return
	# The rows meet at party walls. An opening at the rear leads into the court.
	_row(rear, start + inward * (block_depth - house_depth), start + inward * house_depth,
			rear_detail, seed_value + 2, return_depth)
	_row(rear, end + inward * house_depth, end + inward * (block_depth - house_depth - 3.5),
			rear_detail, seed_value + 3, return_depth)

	if detail == Detail.NEAR and length >= 29.0:
		var center := (start + end) * 0.5 + inward * block_depth * 0.5
		var courtyard := G.group(front, "PlantedCourtyard", Vector3(center.x, -0.07, center.y))
		courtyard.basis = _frame(tangent)
		var garden_depth := block_depth - house_depth * 2.0 - 1.2
		for side: float in [-1.0, 1.0]:
			var x := side * (length - return_depth * 2.0) * 0.23
			G.box(courtyard, "Lawn", Vector3(x, 0.03, 0),
					Vector3(3.7, 0.06, garden_depth), courtyard_grass)
			Vegetation.tree(courtyard, Vector3(x, 0.06, 0), 4.8, Vector3(0.32, 2.30, 0.32))

func _river(city: Node3D, near: Node3D, middle: Node3D, far: Node3D) -> void:
	# The tip of the opposite bank meets the unopened west landing of the Palace Bridge.
	var shore := PackedVector2Array([Vector2(-340,-1060),Vector2(-268,-470),Vector2(-261,-397),
		Vector2(-254,-336),Vector2(-246,-299),Vector2(-232,-273),Vector2(-213,-258),
		Vector2(-232,-241),Vector2(-244,-203),Vector2(-263,-160),Vector2(-278,-109),
		Vector2(-271,-45),Vector2(-257,35),Vector2(-243,118),Vector2(-238,284),Vector2(-315,850),
		Vector2(-316.36,BACKDROP_SOUTH_Z)])
	city.set_meta(&"west_shore", shore)
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wall_tops: Array[Transform3D] = []
	var wall_faces: Array[Transform3D] = []
	for i in shore.size()-1:
		var a := shore[i]
		var b := shore[i+1]
		for p: Vector2 in [Vector2(-1250,a.y),a,b,Vector2(-1250,a.y),b,Vector2(-1250,b.y)]:
			mesh.add_vertex(Vector3(p.x,-0.12,p.y))
		var direction := (b-a).normalized()
		var frame := _frame(direction)
		var center := (a+b)*0.5
		var span := a.distance_to(b)
		wall_tops.append(Transform3D(frame.scaled_local(Vector3(span+1.2,0.36,1.08)), Vector3(center.x,0.11,center.y)))
		wall_faces.append(Transform3D(frame.scaled_local(Vector3(span+0.5,2.77,0.82)), Vector3(center.x,-1.40,center.y)))
		if i < 2 or i > 13:
			continue
		var inland := Vector2(-direction.y,direction.x)
		if i == 5:
			_row(near, a + direction * 3 + inland * 9.5 + Vector2(-12, 0),
					b - direction * 9 + inland * 9.5 + Vector2(-12, 0), Detail.NEAR, 183+i*81, 8.0)
			continue
		if i == 6:
			continue # The bridge approach opens into a forecourt at the tip.
		# Subdivide the long bank reaches into blocks with cross lanes to the water.
		var count := maxi(1, ceili(span / 63.0))
		for j in count:
			var inset := 5.0
			if (j == 0 and i in [7, 8, 9, 10, 11, 12, 13]) or (j == count - 1 and i in [2, 3, 4]):
				inset = 10.0
			var frontage_start := a + direction * (span * j / count + inset) + inland * 9.5
			var frontage_end := a + direction * (span * (j + 1) / count - inset) + inland * 9.5
			if frontage_start.distance_to(frontage_end) >= 12.0:
				_perimeter(near, middle, frontage_start, frontage_end, 35.0, Detail.NEAR, 183+i*81+j*4)
		if i <= 11 and i != 7:
			_row(far,a+direction*7.0+inland*67,b-direction*7.0+inland*67,Detail.FAR,1889+i)
	mesh.generate_normals()
	var bank := G.mesh_part(city,"WestBankGround",Vector3.ZERO,mesh.commit(),pavement)
	bank.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_batch(city,"GraniteRiverWall",unit,granite,wall_faces,Detail.MIDDLE)
	_batch(city,"ContinuousQuayCoping",unit,walk,wall_tops,Detail.MIDDLE)


func _row(parent: Node3D, start: Vector2, end: Vector2, detail: Detail, seed_value: int,
		fixed_depth := 0.0) -> Node3D:
	var distance := start.distance_to(end)
	if distance < 3.75:
		return null
	var tangent := (end-start).normalized()
	var frame := _frame(tangent)
	var section := G.group(parent,"StreetFront",Vector3(start.x,0,start.y))
	section.basis = frame
	section.set_meta(&"frontage_length", distance)
	var max_depth := 18.0 if detail == Detail.FAR else 12.5
	section.set_meta(&"frontage_depth", fixed_depth if fixed_depth > 0.0 else max_depth)
	var footprints: Array[Dictionary] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var wall_groups: Array[Array] = []
	var roof_groups: Array[Array] = []
	for material in walls:
		wall_groups.append([])
	for material in roofs:
		roof_groups.append([])
	var borders: Array[Transform3D] = []
	var panes: Array[Transform3D] = []
	var flues: Array[Transform3D] = []
	var count := maxi(1, roundi(distance / (10.5 if detail != Detail.FAR else 15.0)))
	var offset := 0.0
	for lot in count:
		var equal := distance/count
		var width := equal + rng.randf_range(-1.7,1.7) if lot < count-1 else distance-offset
		width = clampf(width, minf(5.5,distance-offset), distance-offset-((count-lot-1)*5.0))
		var floors := rng.randi_range(3,5)
		var h := floors*2.62+0.20
		var depth := rng.randf_range(9.25,12.5) if detail != Detail.FAR else rng.randf_range(12.0,18.0)
		if fixed_depth > 0.0:
			depth = fixed_depth
		# Reach the ground even on the lower west bank.
		var base_y := -0.12
		var x := offset+width*0.5
		footprints.append({"center": Vector2(x, depth * 0.5),
				"size": Vector2(width - 0.025, depth), "floors": floors})
		var color_index := rng.randi_range(0,walls.size()-1)
		var roof_index := rng.randi_range(0,roofs.size()-1)
		var roof_rise := rng.randf_range(0.95,2.25)
		wall_groups[color_index].append(G.box_transform(Vector3(x,(h+base_y)*0.5,depth*0.5),Vector3(width-0.025,h-base_y,depth)))
		roof_groups[roof_index].append(Transform3D(Basis(Vector3.UP,PI*0.5).scaled_local(Vector3(depth+0.07,roof_rise,width+0.04)),
				Vector3(x,h+roof_rise*0.5,depth*0.5)))
		if detail != Detail.FAR:
			borders.append(G.box_transform(Vector3(x,h-0.08,-0.05),Vector3(width,0.19,0.21)))
			flues.append(G.box_transform(Vector3(x-width*0.23,h+roof_rise*0.82,depth*0.52),Vector3(0.53,1.37,0.48)))
			if lot % 3 == 0:
				flues.append(G.box_transform(Vector3(x+width*0.25,h+roof_rise*0.83,depth*0.49),Vector3(0.65,1.65,0.52)))
		if detail == Detail.NEAR:
			_windows(panes,borders,x,width,floors)
		elif detail == Detail.MIDDLE:
			for level in range(1, floors):
				var y := 1.59 + level * 2.62
				borders.append(G.box_transform(Vector3(x, y - 0.71, -0.037), Vector3(width - 0.30, 0.10, 0.12)))
				var bays := maxi(2, floori(width / 2.7))
				for bay in bays:
					var window_x := x + (float(bay + 0.5) / bays - 0.5) * (width - 0.55)
					panes.append(G.box_transform(Vector3(window_x, y, -0.067), Vector3(0.78, 1.33, 0.036)))
			if lot % 4 == 1:
				borders.append(G.box_transform(Vector3(x, h + 0.48, 1.75), Vector3(1.43, 0.87, 0.85)))
				panes.append(G.box_transform(Vector3(x, h + 0.54, 1.285), Vector3(0.76, 0.55, 0.033)))
		offset += width
	section.set_meta(&"building_footprints", footprints)
	for group in wall_groups.size():
		_queue_row_batch(section,"Stucco",unit,walls[group],_transforms(wall_groups[group]),detail)
	for group in roof_groups.size():
		_queue_row_batch(section,"PitchedRoof",gabled,roofs[group],_transforms(roof_groups[group]),detail)
	_queue_row_batch(section,"StoneBands",unit,trim,borders,detail)
	_queue_row_batch(section,"Glazing",unit,windows,panes,detail)
	_queue_row_batch(section,"Chimneys",unit,flue_brick,flues,detail)
	return section


func _queue_row_batch(section: Node3D, title: String, mesh: Mesh, material: Material,
		placements: Array[Transform3D], detail: Detail) -> void:
	if placements.is_empty():
		return
	# Merge only nearby rows at the same detail level so the renderer can cull by neighborhood.
	var tile := (section.position / 96.0).floor()
	var anchor := Vector3(tile.x, 0, tile.z) * 96.0
	var key := [section.get_parent().get_instance_id(), tile, title, material.get_instance_id(), detail]
	if not row_batches.has(key):
		var transforms: Array[Transform3D] = []
		row_batches[key] = {"parent": section.get_parent(), "title": title, "mesh": mesh,
				"material": material, "transforms": transforms, "detail": detail, "anchor": anchor}
	var relative := section.transform
	relative.origin -= anchor
	for placement in placements:
		row_batches[key].transforms.append(relative * placement)


func _windows(panes: Array[Transform3D], edges: Array[Transform3D], x: float, width: float, floors: int) -> void:
	var bays := maxi(2, floori(width/1.9))
	for floor_index in floors:
		var y := 1.59+floor_index*2.62
		for i in bays:
			var bay_x := x+(i-(bays-1)*0.5)*(width/bays)
			edges.append(G.box_transform(Vector3(bay_x,y,-0.037),Vector3(0.99,1.31,0.08)))
			panes.append(G.box_transform(Vector3(bay_x,y,-0.085),Vector3(0.76,1.13,0.034)))
			edges.append(G.box_transform(Vector3(bay_x,y-0.63,-0.09),Vector3(1.02,0.1,0.14)))
	edges.append(G.box_transform(Vector3(x,0.26,-0.041),Vector3(width,0.47,0.11)))


func _skyline(far: Node3D) -> void:
	for site: Vector3 in [Vector3(251,0,-206),Vector3(331,0,111),Vector3(-46,0,-430),
			Vector3(-359,0,-340),Vector3(-319,0,-130),Vector3(81,0,343)]:
		var scale_factor := 0.83 + absf(fmod(site.z,37))/67.0
		var tower := G.group(far,"HistoricSkyline",site)
		tower.scale = Vector3.ONE*scale_factor
		var accent := Color("#9e8153") if site.x < 0 else Color("#607970")
		var dome_color := G.solid_material(accent)
		G.box(tower,"Belfry",Vector3.UP*8.5,Vector3(8.5,17,8.5),walls[3])
		G.box(tower,"Cornice",Vector3.UP*16.7,Vector3(9.1,0.71,9.1),trim)
		G.box(tower, "BelfryStringcourse", Vector3.UP * 11.6, Vector3(8.7, 0.28, 8.7), trim)
		var openings: Array[Transform3D] = []
		var ornaments: Array[Transform3D] = []
		for facing in 4:
			var face := Transform3D(Basis(Vector3.UP, facing * PI * 0.5), Vector3.ZERO)
			for x in [-1.52, 1.52]:
				openings.append(face * G.box_transform(Vector3(x, 14.18, 4.27), Vector3(1.64, 3.26, 0.10)))
				ornaments.append(face * G.box_transform(Vector3(x, 15.92, 4.30), Vector3(1.85, 0.20, 0.24)))
			for x in [-3.61, 0.0, 3.61]:
				ornaments.append(face * G.box_transform(Vector3(x, 14.14, 4.28), Vector3(0.37, 4.47, 0.33)))
		G.batch(tower, "DarkBelfryOpenings", unit, windows, openings)
		G.batch(tower, "BelfryPilasters", unit, trim, ornaments)
		var top := CylinderMesh.new()
		top.radial_segments = 12
		if site.x < -300 or site.z < -400:
			top.height = 14
			top.top_radius = 0.09
			top.bottom_radius = 2.15
			G.mesh_part(tower,"Steeple",Vector3.UP*24,top,dome_color)
		else:
			top.height = 2.7
			top.top_radius = 3.52
			top.bottom_radius = 3.78
			G.mesh_part(tower,"Drum",Vector3.UP*18.4,top,trim)
			var dome := SphereMesh.new()
			dome.radius = 3.6
			dome.height = 3.3
			dome.radial_segments = 14
			dome.rings = 7
			dome.is_hemisphere = true
			G.mesh_part(tower,"Dome",Vector3.UP*19.75,dome,dome_color)
			G.box(tower,"Finial",Vector3.UP*23.42,Vector3(0.22,1.21,0.22),dome_color)
			G.box(tower, "Crossbar", Vector3.UP * 23.63, Vector3(0.88, 0.19, 0.19), dome_color)


func _frame(tangent: Vector2) -> Basis:
	var direction := Vector3(tangent.x,0,tangent.y)
	return Basis(direction,Vector3.UP,direction.cross(Vector3.UP))


func _surface(parent: Node3D, label: String, bounds: Vector4, material: Material, height: float) -> void:
	var item := G.box(parent,label,Vector3((bounds.x+bounds.z)*0.5,height-0.08,(bounds.y+bounds.w)*0.5),
			Vector3(bounds.z-bounds.x,0.16,bounds.w-bounds.y),material)
	item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _transforms(items: Array) -> Array[Transform3D]:
	var result: Array[Transform3D] = []
	result.assign(items)
	return result


func _batch(parent: Node3D, title: String, shape: Mesh, material: Material,
		transforms: Array[Transform3D], detail: Detail, at := Transform3D.IDENTITY) -> void:
	if transforms.is_empty():
		return
	G.batch(parent,title,shape,material,transforms)
	var instances := parent.get_child(parent.get_child_count()-1) as MultiMeshInstance3D
	instances.transform = at
	if detail != Detail.NEAR or title == "Glazing" or instances.global_position.x < -150:
		instances.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
