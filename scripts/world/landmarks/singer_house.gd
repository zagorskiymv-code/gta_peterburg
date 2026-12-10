@tool
extends Node3D

const G = preload("res://scripts/world/district_geometry.gd")
const Surfaces = preload("res://scripts/world/district_surfaces.gd")
const Record = preload("res://scripts/world/city_building_record.gd")
const Registry = preload("res://scripts/world/city_building_registry.gd")
const OUTLINE := [Vector2(-6.6, -8.7), Vector2(6.6, -8.7), Vector2(6.6, 8.7),
	Vector2(-4.65, 8.7), Vector2(-6.6, 6.75)]
var stone := Surfaces.make(Color("#c5ad8b"), Surfaces.Finish.PLASTER)
var dressed := G.solid_material(Color("#d2c5ab"))
var glazing := Surfaces.glazing()
var roof := Surfaces.make(Color("#4b5049"), Surfaces.Finish.SHEET_METAL)
var iron := G.solid_material(Color("#4b4037"))
var unit := BoxMesh.new()


func _ready() -> void:
	# A fictional pre-1900 shop occupies this gameplay lot. The 1902–1904 building
	# has a different roofline and ornament. Retain the playable entrance and lot.
	var record := Record.new()
	record.id = &"Landmarks/NevskySewingShowroom"
	record.title = "Магазинъ швейныхъ машинъ"
	record.district = &"NevskyProspekt"
	record.architectural_style = &"neo_renaissance"
	record.purpose = &"shop"
	record.floors = 4
	record.dimensions = Vector3(13.2, 14.43, 17.4)
	record.footprint = PackedVector2Array(OUTLINE)
	record.finishes = PackedStringArray(["plaster", "granite", "painted_roof_sheet"])
	record.wear = 0.6
	record.frontage_transform = global_transform
	record.main_entrance = to_global(Vector3(-7.9, 0.18, -1.392))
	record.has_main_entrance = true
	record.entrance_outward = -global_basis.x.normalized()
	set_meta(&"city_building", record)
	add_to_group(Registry.GROUP)
	_masonry("SingerMasonry", 0.0, 14.43, stone, true)
	_masonry("RedGreyGranite", 0.0, 3.90, G.solid_material(Color("#876965")), false, 1.008)
	_masonry("SculptedCornice", 14.24, 14.56, dressed, false, 1.04)
	var mansard := PrismMesh.new()
	mansard.size = Vector3(17.42, 2.0, 13.25)
	G.mesh_part(self, "SheetMetalRoof", Vector3(0, 15.43, 0), mansard, roof).rotation.y = PI / 2
	var chimney := Surfaces.brick(Color("#875b4b"))
	for z in [-5.0, 4.0]:
		G.box(self, "BrickChimney", Vector3(0, 15.84, z), Vector3(0.64, 2.55, 0.78), chimney)
		G.box(self, "ChimneyCap", Vector3(0, 17.1, z), Vector3(0.78, 0.15, 0.92), dressed)
	var frames: Array[Transform3D] = []
	var panes: Array[Transform3D] = []
	var ironwork: Array[Transform3D] = []
	var courses: Array[Transform3D] = []
	var granite := G.solid_material(Color("#947973"))
	var levels := [2.10, 5.76, 9.06, 12.22]
	var heights := [3.49, 2.40, 2.26, 2.32]
	for side in 4:
		var frame := Basis(Vector3.UP, side * PI / 2)
		var depth := 8.70 if side % 2 == 0 else 6.60
		var frontage := 13.2 if side % 2 == 0 else 17.4
		var bays := 5 if side % 2 == 0 else 6
		for y in [0.25, 3.97, 7.42, 10.47, 13.84, 14.31]:
			var band_width := frontage - 0.95 if side in [0, 3] else frontage
			var offset := 0.47 if side == 0 else (-0.47 if side == 3 else 0.0)
			courses.append(_part(frame, Vector3(offset, y, depth+0.11), Vector3(band_width, 0.16, 0.29)))
		for bay in bays:
			var x := lerpf(-frontage*0.40, frontage*0.40, bay / float(bays-1))
			if (side == 0 and x < -4.55) or (side == 3 and x > 5.78):
				continue
			for floor_index in levels.size():
				var y: float = levels[floor_index]
				var height: float = heights[floor_index]
				var w := 1.77 if side % 2 == 0 else 1.93
				var entry := side == 3 and floor_index == 0 and bay == 2
				frames.append(_part(frame, Vector3(x, y, depth+0.076), Vector3(w+0.29, height+0.26, 0.22)))
				panes.append(_part(frame, Vector3(x, y, depth+0.221), Vector3(w, height, 0.15)))
				ironwork.append(_part(frame, Vector3(x, y, depth+0.306), Vector3(0.065, height, 0.076)))
				ironwork.append(_part(frame, Vector3(x, y+height*0.22, depth+0.31), Vector3(w, 0.062, 0.065)))
				if floor_index == 0 or floor_index == 2:
					_architrave(courses, frame, Vector3(x, y + height*0.40, depth+0.265), w*0.58, 0.30)
				if floor_index == 1 and side in [0, 3] and bay == 2:
					_balcony(courses, ironwork, frame, Vector3(x, y-height*0.45, depth+0.19), w+0.18)
				if entry:
					ironwork.append(_part(frame, Vector3(x, y-0.16, depth+0.31), Vector3(w*0.91, 2.81, 0.11)))
					_plaque(frame, Vector3(x, 4.06, depth+0.32))
		for x in [-frontage*0.46, 0.0, frontage*0.46]:
			if (side == 0 and x < -4.55) or (side == 3 and x > 5.78):
				continue
			G.box(self, "RusticatedPilaster", frame * Vector3(x, 1.96, depth+0.125),
					Vector3(0.39, 3.83, 0.29), granite).rotation.y = side * PI * 0.5
	G.batch(self, "CarvedStoneAndCornices", unit, dressed, courses)
	G.batch(self, "CarvedWindowFrames", unit, dressed, frames)
	G.batch(self, "TallShopWindows", unit, glazing, panes)
	G.batch(self, "ForgedIronwork", unit, iron, ironwork)
	var corner := G.group(self, "ChamferedCorner", Vector3(-5.61, 0, 7.72))
	corner.rotation_degrees.y = -45
	for i in levels.size():
		var at := Vector3(0, levels[i], 0.02)
		G.box(corner, "CarvedCornerBay", at, Vector3(1.68, heights[i]+0.31, 0.25), dressed)
		G.box(corner, "CurvedCornerGlazing", at + Vector3.BACK*0.145, Vector3(1.35, heights[i], 0.115), glazing)
		G.box(corner, "CornerMullion", at + Vector3.BACK*0.22, Vector3(0.078, heights[i], 0.075), iron)
		G.box(corner, "Sill", at + Vector3(-0.0, -heights[i]*0.49, 0.215), Vector3(1.7, 0.15, 0.24), dressed)
	G.box(corner, "CornerCornice", Vector3(0, 14.35, 0.17), Vector3(2.9, 0.34, 0.40), dressed)


func _plaque(frame: Basis, at: Vector3) -> void:
	var label := Label3D.new()
	label.text = "ШВЕЙНЫЯ МАШИНЫ"
	label.font_size = 38
	label.pixel_size = 0.005
	label.outline_size = 1
	label.modulate = Color("#f3deb1")
	label.transform = Transform3D(frame, frame * at)
	add_child(label)


func _architrave(parts: Array[Transform3D], frame: Basis, base: Vector3, radius: float, rise: float) -> void:
	for i in 9:
		var angle := PI * i / 8.0
		var v := base + Vector3(cos(angle)*radius, sin(angle)*rise, 0)
		var tangent := atan2(cos(angle)*rise, -sin(angle)*radius)
		parts.append(Transform3D((frame * Basis(Vector3.BACK, tangent)).scaled_local(
				Vector3(0.36, 0.15, 0.14)), frame*v))


func _balcony(stone_parts: Array[Transform3D], iron_parts: Array[Transform3D],
		frame: Basis, at: Vector3, span: float) -> void:
	stone_parts.append(_part(frame, at + Vector3(0,-0.10,0.23), Vector3(span,0.16,0.62)))
	for i in 9:
		var x := lerpf(-span/2.0, span/2.0, i/8.0)
		iron_parts.append(_part(frame, at + Vector3(x,0.33,0.49), Vector3(0.047,0.66,0.064)))
		iron_parts.append(Transform3D((frame * Basis(Vector3.BACK, 0.42 if i % 2 == 0 else -0.42)).scaled_local(
				Vector3(0.026,0.31,0.040)), frame*(at + Vector3(x,0.30,0.5))))
	for y in [0.10,0.65]:
		iron_parts.append(_part(frame, at + Vector3(0,y,0.49), Vector3(span,0.061,0.077)))


func _masonry(label: String, bottom: float, top: float, material: Material, solid := false, expansion := 1.0) -> void:
	var outline := OUTLINE
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	mesh.set_smooth_group(-1)
	for i in outline.size():
		var a: Vector2 = outline[i] * expansion
		var b: Vector2 = outline[(i + 1) % outline.size()] * expansion
		var p := Vector3(a.x, bottom, a.y)
		var q := Vector3(b.x, bottom, b.y)
		var r := Vector3(b.x, top, b.y)
		var t := Vector3(a.x, top, a.y)
		for vertex: Vector3 in [p, q, r, p, r, t, Vector3.UP * top, t, r]:
			mesh.add_vertex(vertex)
	mesh.generate_normals()
	var shape_mesh := mesh.commit()
	G.mesh_part(self, label, Vector3.ZERO, shape_mesh, material)
	if solid:
		var body := StaticBody3D.new()
		body.name = "SingerMasonryCollision"
		body.collision_mask = 0
		var collider := CollisionShape3D.new()
		collider.shape = shape_mesh.create_convex_shape()
		body.add_child(collider)
		add_child(body)


func _part(frame: Basis, at: Vector3, size: Vector3) -> Transform3D:
	return Transform3D(frame.scaled_local(size), frame * at)
