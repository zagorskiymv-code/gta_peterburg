@tool
extends RefCounted

const G = preload("res://scripts/world/district_geometry.gd")
const Surfaces = preload("res://scripts/world/district_surfaces.gd")
const Finish = Surfaces.Finish
const Sculpture = preload("res://scripts/world/landmark_sculpture.gd")
const Facades = preload("res://scripts/world/district_facades.gd")
const LAMP := preload("res://scenes/world/props/gas_lamp.tscn")
const HALF_ARCH := 4.25
const HEIGHT := 11.6
const DEPTH := 6.6
var ochre := Surfaces.make(Color("#c4a878"), Finish.PLASTER)
var stone := Surfaces.make(Color("#d4c2a0"), Finish.CUT_STONE)
var bronze := Surfaces.make(Color("#4f5d50"), Finish.BRONZE)
var glass := Surfaces.glazing()
var roof := Surfaces.make(Color("#5d615b"), Finish.SHEET_METAL)
var box := BoxMesh.new()

func build(parent: Node3D, paving: Material) -> void:
	ochre.set_shader_parameter(&"plaster_weathering", 0.47)
	var staff := G.group(parent, "GeneralStaff", Vector3(24, 0, -190))
	var frames: Array[Transform3D] = []
	var panes: Array[Transform3D] = []
	var courses: Array[Transform3D] = []
	var mullions: Array[Transform3D] = []
	var slopes := _begin()
	for side in [-1.0, 1.0]:
		for i in 7:
			var a: float = side * lerpf(HALF_ARCH + 0.95, 34.0, i / 7.0)
			var b: float = side * lerpf(HALF_ARCH + 0.95, 34.0, (i + 1) / 7.0)
			var x0 := minf(a, b)
			var x1 := maxf(a, b)
			var z0 := _curve(x0)
			var z1 := _curve(x1)
			var outline: Array[Vector3] = [Vector3(x0, 0, z0), Vector3(x1, 0, z1),
				Vector3(x1, 0, z1 + DEPTH), Vector3(x0, 0, z0 + DEPTH)]
			_section(staff, outline)
			var ridge_a := Vector3(x0, HEIGHT + 1.05, z0 + DEPTH / 2)
			var ridge_b := Vector3(x1, HEIGHT + 1.05, z1 + DEPTH / 2)
			_quad(slopes, outline[0] + Vector3.UP * HEIGHT, outline[1] + Vector3.UP * HEIGHT, ridge_b, ridge_a)
			_quad(slopes, ridge_a, ridge_b, outline[2] + Vector3.UP * HEIGHT, outline[3] + Vector3.UP * HEIGHT)
			if i == 6:
				var end_a := outline[0] if side < 0 else outline[1]
				var end_b := outline[3] if side < 0 else outline[2]
				var crown := ridge_a if side < 0 else ridge_b
				for vertex in ([end_a + Vector3.UP * HEIGHT, crown, end_b + Vector3.UP * HEIGHT] if side < 0
						else [end_b + Vector3.UP * HEIGHT, crown, end_a + Vector3.UP * HEIGHT]):
					slopes.add_vertex(vertex)
			var basis := Basis(Vector3.UP, atan2(z0 - z1, x1 - x0))
			var span := Vector2(x1 - x0, z1 - z0).length()
			for y in [0.31, 3.63, 7.27, 11.40]:
				courses.append(Transform3D(basis.scaled_local(Vector3(span + 0.05, 0.19, 0.34)), Vector3((x0+x1)/2, y, (z0+z1)/2 - 0.10)))
			for x in [lerpf(x0, x1, 0.29), lerpf(x0, x1, 0.71)]:
				var z := lerpf(z0, z1, inverse_lerp(x0, x1, x))
				for y in [1.98, 5.26, 8.92]:
					frames.append(Transform3D(basis.scaled_local(Vector3(1.17, 1.98, 0.14)), Vector3(x, y, z - 0.07)))
					panes.append(Transform3D(basis.scaled_local(Vector3(0.89, 1.73, 0.13)), Vector3(x, y, z - 0.16)))
					mullions.append(Transform3D(basis.scaled_local(Vector3(0.89, 0.052, 0.06)), Vector3(x, y+0.21, z - 0.24)))
					mullions.append(Transform3D(basis.scaled_local(Vector3(0.041, 1.74, 0.06)), Vector3(x, y, z - 0.24)))
					courses.append(Transform3D(basis.scaled_local(Vector3(1.37, 0.14, 0.43)), Vector3(x, y - 1.0, z - 0.13)))
					if y > 3.0:
						courses.append(Transform3D(basis.scaled_local(Vector3(1.48, 0.11, 0.39)), Vector3(x, y + 1.04, z - 0.13)))
			courses.append(Transform3D(basis.scaled_local(Vector3(0.22, 10.40, 0.23)),
					Vector3(x0 + 0.09, 5.7, z0 - 0.07)))
	_finish(staff, "CurvedMetalRoof", slopes, roof, false)
	G.batch(staff, "WindowFrames", box, stone, frames)
	G.batch(staff, "RecessedGlass", box, glass, panes)
	G.batch(staff, "PaintedWindowMullions", box, bronze, mullions)
	G.batch(staff, "Entablatures", box, stone, courses)
	_arch(staff)
	var court := G.group(staff, "InnerCourt", Vector3(0, 0, 15.0))
	G.box(court, "CourtPaving", Vector3(0, -0.081, 0), Vector3(15.0, 0.22, 22), paving, true)
	for side in [-1.0, 1.0]:
		var light: Node3D = LAMP.instantiate()
		light.position = Vector3(side * 6.2, 0.03, 2.9)
		court.add_child(light, true)
	_build_rear(staff, paving)


func _build_rear(staff: Node3D, paving: Material) -> void:
	var complex := G.group(staff, "RearComplex")
	var facade := Facades.new()
	# From outermost bay to the arch. The west line follows the Nevsky bend.
	var west := [1.25, 1.25, 11.3, 15.6, 11.0, 11.0, 10.0, 10.0]
	# At the east end the Northern Exit passage sets the building line.
	var east := [0.5, 0.7, 0.9, 2.8, 5.0, 6.3, 10.0, 10.0]
	for side in [-1.0, 1.0]:
		var rear_line: Array = west if side < 0 else east
		for i in 7:
			if side > 0 and i in [1, 2, 3]:
				continue # The east courtyard exit runs directly behind these bays.
			var a: float = side * lerpf(34.0, HALF_ARCH + 0.95, i / 7.0)
			var b: float = side * lerpf(34.0, HALF_ARCH + 0.95, (i + 1) / 7.0)
			var left := minf(a, b)
			var right := maxf(a, b)
			var rear_left: float = rear_line[i if side < 0 else i + 1]
			var rear_right: float = rear_line[i + 1 if side < 0 else i]
			# The former back wall becomes the shared wall with each new trapezoidal bay.
			_wing(facade, complex, "RearBay", [
				Vector2(left, _curve(left) + DEPTH), Vector2(right, _curve(right) + DEPTH),
				Vector2(right, rear_right), Vector2(left, rear_left),
			])
	# Outer returns enclose light wells alongside the main axial courtyard.
	_wing(facade, complex, "WestCourtReturn", [
		Vector2(-13.428571, 11), Vector2(-9.314286, 10),
		Vector2(-9.314286, 17), Vector2(-13.428571, 17),
	])
	_wing(facade, complex, "WestCourtWall", [
		Vector2(-9.314286, 10), Vector2(-5.2, 10), Vector2(-4.25, 17), Vector2(-9.314286, 17),
	])
	_wing(facade, complex, "WestRearRange", [
		Vector2(-17.45, 17), Vector2(-4.25, 17), Vector2(-4.25, 22.5), Vector2(-17.45, 22.5),
	])
	_wing(facade, complex, "EastCourtWall", [
		Vector2(5.2, 10), Vector2(9.314286, 10), Vector2(9.314286, 17), Vector2(4.25, 17),
	])
	_wing(facade, complex, "EastOuterReturn", [
		Vector2(13.428571, 6.3), Vector2(13.8, 6.75), Vector2(13.8, 17),
		Vector2(10.6, 17), Vector2(10.6, 8.84375),
	])
	_wing(facade, complex, "EastRearRange", [
		Vector2(4.25, 17), Vector2(13.8, 17), Vector2(13.8, 22.5), Vector2(4.25, 22.5),
	])
	facade.add_polygon_building(complex, "RaisedGallery", PackedVector2Array([
		Vector2(-4.25, 17), Vector2(4.25, 17), Vector2(4.25, 22.5), Vector2(-4.25, 22.5),
	]), 5.6, 2, Color("#cdb27d"), Color("#6d6a5c"), 1.35, [], 5.25)
	G.box(complex, "WestLightCourtPaving", Vector3(-16.3, -0.076, 14.3),
			Vector3(5.8, 0.18, 5.4), paving, true)
	G.box(complex, "EastLightCourtPaving", Vector3(9.9, -0.076, 13.6),
			Vector3(1.5, 0.18, 6.6), paving, true)


func _wing(facade: RefCounted, parent: Node3D, label: String, outline: Array) -> void:
	facade.add_polygon_building(parent, label, PackedVector2Array(outline),
			10.9, 3, Color("#cdb27d"), Color("#6d6a5c"), 1.35)


func _curve(x: float) -> float:
	# The terminal bays turn towards the square instead of forming an orthogonal block.
	return -10.8 * pow(x / 34.0, 2.0)

func _section(parent: Node3D, outline: Array[Vector3]) -> void:
	var surface := _begin()
	for i in 4:
		var a := outline[i]
		var b := outline[(i + 1) % 4]
		_quad(surface, a, b, b + Vector3.UP * HEIGHT, a + Vector3.UP * HEIGHT)
	_quad(surface, outline[0]+Vector3.UP*HEIGHT, outline[1]+Vector3.UP*HEIGHT,
			outline[2]+Vector3.UP*HEIGHT, outline[3]+Vector3.UP*HEIGHT)
	_finish(parent, "CurvedWingBay", surface, ochre, true)

func _arch(parent: Node3D) -> void:
	var arch := G.group(parent, "TriumphalArch")
	var surface := _begin()
	for i in 24:
		var left := lerpf(-HALF_ARCH, HALF_ARCH, i / 24.0)
		var right := lerpf(-HALF_ARCH, HALF_ARCH, (i + 1) / 24.0)
		var a := Vector3(left, _soffit(left), -0.12)
		var b := Vector3(right, _soffit(right), -0.12)
		var c := b + Vector3.BACK * (DEPTH + 0.24)
		var d := a + Vector3.BACK * (DEPTH + 0.24)
		_quad(surface, a, d, c, b)
		_quad(surface, a, b, Vector3(b.x, HEIGHT, b.z), Vector3(a.x, HEIGHT, a.z))
		_quad(surface, d, Vector3(d.x, HEIGHT, d.z), Vector3(c.x, HEIGHT, c.z), c)
	_finish(arch, "Vault", surface, ochre, true)
	_coffered_vault(arch)
	var ring: Array[Transform3D] = []
	for i in 19:
		var theta := PI * i / 18.0
		var at := Vector3(cos(theta) * 4.38, 4.1 + sin(theta) * 2.68, -0.22)
		var tangent := Vector2(-4.38*sin(theta), 2.68*cos(theta)).angle()
		ring.append(Transform3D(Basis(Vector3.BACK, tangent).scaled_local(Vector3(0.66, 0.32, 0.25)), at))
	G.batch(arch, "ArchVoussoirs", box, stone, ring)
	for side in [-1.0, 1.0]:
		G.box(arch, "ArchPier", Vector3(side * 4.70, HEIGHT/2, DEPTH/2), Vector3(0.94, HEIGHT, DEPTH+0.14), ochre, true)
		# Fit both decorative columns on the solid pier between the outer
		# voussoir (x=4.559) and first sloping hood (x=5.634). The earlier
		# outer order ran through three storeys of windows on each side.
		# The second pair sits on the curved wing. Bring it forward of
		# the two projecting stringcourses, not just the wall surface.
		for axis: Vector2 in [Vector2(4.83, -0.30), Vector2(5.37, -0.58)]:
			var foot := Vector3(side * axis.x, 0, axis.y)
			var shaft := CylinderMesh.new()
			shaft.radial_segments = 20
			shaft.height = 7.2
			shaft.bottom_radius = 0.22
			shaft.top_radius = 0.185
			G.mesh_part(arch, "TriumphalColumn", foot + Vector3.UP * 4.5, shaft, stone)
			G.box(arch, "ColumnPlinth", foot + Vector3.UP * 0.85, Vector3(0.50, 0.26, 0.78), stone)
			G.box(arch, "ColumnCapital", foot + Vector3.UP * 8.19, Vector3(0.48, 0.29, 0.71), stone)
	G.box(arch, "TriumphalEntablature", Vector3(0, 9.13, -0.12), Vector3(11.24, 0.53, 1.0), stone)
	G.box(arch, "CentralAttic", Vector3(0, 11.4, 2.0), Vector3(14.2, 1.75, 4.25), ochre)
	G.box(arch, "AtticCornice", Vector3(0, 12.32, 2.0), Vector3(14.55, 0.23, 4.46), stone)
	var ornaments := Sculpture.new().roof_figure()
	for side in [-1, 1]:
		var figure := G.mesh_part(arch, "AtticFigure", Vector3(side * 4.35, 12.45, 0.58), ornaments, bronze)
		figure.rotation.y = PI
		figure.scale = Vector3.ONE * 0.83
	_quadriga(arch)

func _coffered_vault(arch: Node3D) -> void:
	var moldings: Array[Transform3D] = []
	var panels: Array[Transform3D] = []
	for bay in 7:
		var x := (bay - 3) * 1.14
		var slope := (_soffit(x + 0.05) - _soffit(x - 0.05)) / 0.10
		var tangent := Basis(Vector3.BACK, atan(slope))
		for row in 5:
			var z := 0.68 + row * 1.30
			var pose := Transform3D(tangent, Vector3(x, _soffit(x) - 0.14, z))
			moldings.append(pose * G.box_transform(Vector3.ZERO, Vector3(0.94, 0.13, 1.12)))
			panels.append(pose * G.box_transform(Vector3(0, -0.077, 0), Vector3(0.71, 0.049, 0.86)))
	G.batch(arch, "SoffitCofferMouldings", box, stone, moldings)
	G.batch(arch, "SoffitCofferFields", box, ochre, panels)


func _quadriga(arch: Node3D) -> void:
	var sculpture := Sculpture.new()
	var standing: Array[Transform3D] = []
	var raised: Array[Transform3D] = []
	for i in 6:
		var x := (i - 2.5) * 0.76
		var placements := standing if i in [0, 2, 4] else raised
		placements.append(Transform3D(Basis(Vector3.UP, -x * 0.045),
				Vector3(x, 12.44, 0.58 + absf(x) * 0.15)))
	G.batch(arch, "ChariotHorses", sculpture.processional_horse(false), bronze, standing)
	G.batch(arch, "ChariotHorsesRaised", sculpture.processional_horse(true), bronze, raised)
	G.box(arch, "BronzeChariot", Vector3(0, 12.82, 1.76), Vector3(2.42, 0.55, 1.21), bronze)
	var wheel := TorusMesh.new()
	wheel.inner_radius = 0.40
	wheel.outer_radius = 0.50
	wheel.rings = 20
	wheel.ring_segments = 9
	var hubs: Array[Transform3D] = []
	var spokes: Array[Transform3D] = []
	for side in [-1, 1]:
		var at := Vector3(side * 1.12, 12.91, 1.91)
		hubs.append(Transform3D(Basis(Vector3.BACK, PI * 0.5), at))
		for i in 7:
			spokes.append(Transform3D(Basis(Vector3.RIGHT, TAU * i / 7.0), at) *
					G.box_transform(Vector3(0, 0.20, 0), Vector3(0.035, 0.43, 0.037)))
	G.batch(arch, "ChariotWheelRims", wheel, bronze, hubs)
	G.batch(arch, "ChariotWheelSpokes", box, bronze, spokes)
	var figure := G.mesh_part(arch, "Victory", Vector3(0, 13.02, 1.79), sculpture.angel(), bronze)
	figure.rotation.y = PI

func _soffit(x: float) -> float:
	return 4.1 + 2.54 * sqrt(maxf(0.0, 1.0 - pow(x / HALF_ARCH, 2.0)))

func _begin() -> SurfaceTool:
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	s.set_smooth_group(-1)
	return s

func _quad(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for v: Vector3 in [a,b,c,a,c,d]:
		surface.add_vertex(v)

func _finish(parent: Node3D, label: String, surface: SurfaceTool, material: Material, solid: bool) -> void:
	surface.generate_normals()
	var mesh := surface.commit()
	G.mesh_part(parent, label, Vector3.ZERO, mesh, material)
	if solid:
		var body := StaticBody3D.new()
		body.name = label + "Collision"
		body.collision_mask = 0
		var collider := CollisionShape3D.new()
		var shape := mesh.create_trimesh_shape()
		shape.backface_collision = true
		collider.shape = shape
		body.add_child(collider)
		parent.add_child(body, true)
