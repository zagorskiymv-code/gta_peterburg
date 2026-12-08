extends RefCounted

const G = preload("res://scripts/world/district_geometry.gd")
const Cat = preload("res://scripts/npc/district_animal.gd")

const Surfaces = preload("res://scripts/world/district_surfaces.gd")
const Finish = Surfaces.Finish
const Lighting = preload("res://scripts/world/interior_lighting.gd")

var _brick := Surfaces.brick(Color("#896459"))
var _vault_brick := Surfaces.brick(Color("#725548"))
var _grout := Surfaces.make(Color("#4b3b33"), Finish.CUT_STONE)
var _stone := Surfaces.make(Color("#8d8174"), Finish.CUT_STONE)
var _wood := Surfaces.make(Color("#534032"), Finish.WOOD)
var _iron := G.solid_material(Color("#3a3530"))
var _glow := G.solid_material(Color("#ffcc8d"))


func build(room: Node3D) -> void:
	_glow.emission_enabled = true
	_glow.emission = Color("#ffb35a")
	_glow.emission_energy_multiplier = 1.28
	_iron.metallic = 0.47
	_iron.roughness = 0.65
	for material in [_brick, _vault_brick]:
		material.set_shader_parameter(&"sheltered", true)
		material.set_shader_parameter(&"damp_origin", room.global_position.y)
	_vault_brick.set_shader_parameter(&"curved_uv", true)
	_vault_brick.set_shader_parameter(&"joint_relief", 0.0011)
	G.box(room, "CellarFloor", Vector3(0, -0.2, 0), Vector3(39.0, 0.4, 27.0), _stone, true)
	var floor_finish := Surfaces.make(Color("#928170"), Finish.PAVEMENT)
	G.box(room, "CellarFlagstones", Vector3(0, 0.006, 0), Vector3(39.0, 0.012, 27.0), floor_finish)
	G.box(room, "CellarCeiling", Vector3(0, 5.3, 0), Vector3(39.5, 0.3, 27.5), _grout, true)
	for side in [-1, 1]:
		_wall(room, Vector3(side * 19.5, 2.6, 0), Vector3(27.0, 5.2, 0.42), PI * 0.5)
		_wall(room, Vector3(0, 2.6, side * 13.5), Vector3(39.3, 5.2, 0.42), 0.0)
	for z in [-6.4, 2.9]:
		for x in [-14.4, -7.2, 0.0, 7.2, 14.4]:
			G.box(room, "BrickPier", Vector3(x, 1.7, z), Vector3(1.0, 3.4, 1.25), _brick, true)
			G.box(room, "PierSpringer", Vector3(x, 3.18, z), Vector3(1.34, 0.24, 1.51), _stone)
		for x in [-10.8, -3.6, 3.6, 10.8]:
			_arch(room, Vector3(x, 2.62, z))
	for x in [-10.8, -3.6, 3.6, 10.8]:
		_vault(room, Vector3(x, 2.64, 0), 3.60)
	for x in [-16.95, 16.95]:
		_vault(room, Vector3(x, 2.64, 0), 2.55)
	for x in [-15.5, -7.4, 0.0, 7.4, 15.5]:
		for z in [-9.8, 6.7]:
			_lamp(room, Vector3(x, 3.12 if absf(x) > 10.0 else 3.47, z))
	Lighting.omni(room, Vector3(0, 3.35, 10.85), Color("#eaa96c"), 2.65, 7.6, true)
	for x in [-16, -11, 12, 16]:
		_barrel(room, Vector3(x, 0, -11.2))
		_barrel(room, Vector3(x + 1.25, 0, -10.0))
	for x in [-16.0, -7.0, 7.0, 16.0]:
		G.box(room, "StrawBed", Vector3(x, 0.052, 10.35), Vector3(1.4, 0.10, 0.93), G.solid_material(Color("#a68a62")))
		var bowl := CylinderMesh.new()
		bowl.height = 0.085
		bowl.top_radius = 0.18
		bowl.bottom_radius = 0.12
		bowl.radial_segments = 14
		G.mesh_part(room, "CatWaterBowl", Vector3(x + 0.45, 0.045, 9.5), bowl, _iron)
		var water := CylinderMesh.new()
		water.height = 0.012
		water.top_radius = 0.146
		water.bottom_radius = 0.146
		water.radial_segments = 14
		var basin := G.solid_material(Color("#5a6967"))
		basin.roughness = 0.25
		G.mesh_part(room, "BowlWater", Vector3(x + 0.45, 0.092, 9.5), water, basin)

	_door(room, Vector3(0, 1.41, 13.05), PI)
	G.box(room, "StairLanding", Vector3(0, 1.2, 12.21), Vector3(3.2, 0.42, 2.5), _stone, true)
	for i in 8:
		var step_top := 1.38 - (i + 1) * 0.17
		G.box(room, "StairTread", Vector3(0, step_top - 0.14, 10.81 - i * 0.45),
				Vector3(3.15, 0.28, 0.46), _stone)
	var ramp := G.group(room, "StoneStairRamp", Vector3(0, 0.65, 9.05))
	ramp.rotation.x = -atan2(1.36, 3.6)
	G.collider(ramp, "RampCollision", Vector3(0, -0.09, 0), Vector3(3.15, 0.18, 3.86))
	for x in [-1.56, 1.56]:
		G.box(ramp, "IronStairHandrail", Vector3(x, 0.82, 0), Vector3(0.095, 0.09, 3.86), _iron)
		G.collider(ramp, "GuardCollision", Vector3(x, 0.44, 0), Vector3(0.12, 0.89, 3.86))
		# Keep the original guard envelope while replacing its solid visual with open cast iron.
		G.collider(room, "LandingGuardCollision", Vector3(x, 1.85, 12.1), Vector3(0.12, 0.92, 2.5))
		G.box(room, "LandingHandrail", Vector3(x, 2.30, 12.1), Vector3(0.11, 0.085, 2.5), _iron)
		var ironwork: Array[Transform3D] = []
		for i in 11:
			ironwork.append(G.box_transform(Vector3(x, 1.85, 11.02 + i * 0.218), Vector3(0.042, 0.89, 0.052)))
		for i in 13:
			ironwork.append(G.box_transform(Vector3(x, 0.41, -1.78 + i * 0.295), Vector3(0.041, 0.82, 0.053)))
		G.batch(ramp, "StairBalusters", BoxMesh.new(), _iron, ironwork.slice(11))
		G.batch(room, "LandingBalusters", BoxMesh.new(), _iron, ironwork.slice(0, 11))
	_cats(room)


func gallery_door(room: Node3D) -> void:
	_door(room, Vector3(6.26, 0, -3.1), -PI * 0.5)


func _door(parent: Node3D, at: Vector3, yaw: float) -> void:
	var door := G.group(parent, "CellarDoor", at)
	door.rotation.y = yaw
	G.box(door, "StoneFrame", Vector3(0, 1.22, 0), Vector3(1.9, 2.44, 0.25), _stone)
	G.box(door, "TimberLeaf", Vector3(0, 1.14, 0.16), Vector3(1.5, 2.28, 0.13), _wood)
	for y in [0.45, 1.75]:
		G.box(door, "IronStrap", Vector3(0, y, 0.242), Vector3(1.47, 0.11, 0.055), _iron)
	G.box(door, "Latch", Vector3(0.46, 1.12, 0.28), Vector3(0.22, 0.09, 0.11), _iron)


func _wall(parent: Node3D, at: Vector3, size: Vector3, yaw: float) -> void:
	var wall := G.group(parent, "CellarWall", at)
	wall.rotation.y = yaw
	G.box(wall, "BrickBacking", Vector3.ZERO, size, _brick, true)
	G.box(wall, "DampStoneSkirting", Vector3(0, -2.44, 0), Vector3(size.x, 0.28, 0.49), _stone)


func _arch(room: Node3D, at: Vector3) -> void:
	var shell := SurfaceTool.new()
	shell.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 32:
		var a := PI * i / 32.0
		var b := PI * (i + 1) / 32.0
		_vault_strip(shell, 3.43, 2.08, a, b, 0.98)
		for edge in [-0.49, 0.49]:
			var p := Vector3(cos(a) * 3.43, sin(a) * 2.08, edge)
			var q := Vector3(cos(b) * 3.43, sin(b) * 2.08, edge)
			var r := Vector3(cos(b) * 3.56, sin(b) * 2.35, edge)
			var t := Vector3(cos(a) * 3.56, sin(a) * 2.35, edge)
			var face := [p, q, r, p, r, t] if edge > 0 else [p, r, q, p, t, r]
			for vertex in face:
				shell.set_uv(Vector2((atan2(vertex.y / 2.08, vertex.x / 3.43)) * 3.43, vertex.y))
				shell.add_vertex(vertex)
	shell.generate_normals()
	G.mesh_part(room, "RoundBrickVaultRib", at, shell.commit(), _vault_brick)


func _vault(room: Node3D, at: Vector3, span: float) -> void:
	var shell := SurfaceTool.new()
	shell.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 32:
		_vault_strip(shell, span, 2.42, PI * i / 32.0, PI * (i + 1) / 32.0, 26.65, at.x)
	shell.generate_normals()
	G.mesh_part(room, "BarrelVaultCeiling", at, shell.commit(), _vault_brick)


func _vault_strip(mesh: SurfaceTool, span: float, rise: float, a: float, b: float, depth: float,
		vault_center_x: float = INF) -> void:
	var p := Vector3(cos(a) * span, sin(a) * rise, -depth * 0.5)
	var q := Vector3(cos(b) * span, sin(b) * rise, -depth * 0.5)
	var p_back := p + Vector3.BACK * depth
	var q_back := q + Vector3.BACK * depth
	# Leave headroom where the twin vaults meet over the raised stair landing.
	p_back.z -= 3.1 * (1.0 - smoothstep(1.6, 2.2, absf(vault_center_x + p.x)))
	q_back.z -= 3.1 * (1.0 - smoothstep(1.6, 2.2, absf(vault_center_x + q.x)))
	var vertices: Array[Vector3] = [p, q, q_back, p, q_back, p_back]
	var angles := [a, b, b, a, b, a]
	for i in vertices.size():
		mesh.set_uv(Vector2(angles[i] * (span + rise) * 0.5, vertices[i].z))
		mesh.add_vertex(vertices[i])


func _lamp(room: Node3D, at: Vector3) -> void:
	var lantern := G.group(room, "CellarLantern", at)
	G.box(lantern, "Chain", Vector3.UP * 0.91, Vector3(0.032, 1.62, 0.032), _iron)
	G.box(lantern, "LanternFlame", Vector3(0, -0.015, 0), Vector3(0.08, 0.18, 0.08), _glow)
	for x in [-0.14, 0.14]:
		for z in [-0.14, 0.14]:
			G.box(lantern, "WroughtFrame", Vector3(x, 0, z), Vector3(0.025, 0.38, 0.025), _iron)
	for y in [-0.21, 0.21]:
		G.box(lantern, "LanternPlate", Vector3(0, y, 0), Vector3(0.35, 0.07, 0.35), _iron)
	var primary := absf(at.x) < 0.1 and at.z < 0.0
	Lighting.omni(lantern, Vector3(0, -0.36, 0), Color("#ffbc7b"),
			2.7 if primary else 2.15, 9.5 if primary else 7.7, primary)


func _barrel(room: Node3D, at: Vector3) -> void:
	var barrel := CylinderMesh.new()
	barrel.height = 0.95
	barrel.top_radius = 0.46
	barrel.bottom_radius = 0.5
	barrel.radial_segments = 15
	G.mesh_part(room, "OakCask", at + Vector3.UP * 0.475, barrel, _wood)
	G.collider(room, "CaskCollision", at + Vector3.UP * 0.47, Vector3(0.86, 0.94, 0.86))
	for y in [0.14, 0.78]:
		var hoop := TorusMesh.new()
		hoop.inner_radius = 0.445
		hoop.outer_radius = 0.495 if y > 0.5 else 0.515
		G.mesh_part(room, "IronHoop", at + Vector3.UP * y, hoop, _iron)


func _cats(room: Node3D) -> void:
	var coats := ["#282624", "#b9814c", "#e4d6c6", "#7d7a80", "#ac715d", "#554038", "#6f665d", "#c5a475"]
	var markings := ["#c4bcb0", "#f0d7b3", "#9d8b7b", "#d9d3ca", "#4d3832", "#eadbc0", "#a99481", "#f1e4d8"]
	for i in 16:
		var local := Vector3(-16.1 + (i % 8) * 4.55, 0.04, -8.65 if i < 8 else 7.45)
		var cat := Cat.new()
		cat.name = "PalaceCat%02d" % (i + 1)
		cat.configure(room.to_global(local), true, Color(coats[i % 8]), Color(markings[(i + i / 8) % 8]), 2.5 + (i % 3) * 0.6, i + 913)
		cat.position = local
		cat.scale = Vector3.ONE * (0.87 + (i % 5) * 0.067)
		room.add_child(cat)
