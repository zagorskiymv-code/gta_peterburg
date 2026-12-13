extends RefCounted

const G = preload("res://scripts/world/district_geometry.gd")
const Lighting = preload("res://scripts/world/interior_lighting.gd")
const Surfaces = preload("res://scripts/world/district_surfaces.gd")
const FRESCO := preload("res://resources/textures/isaac_dome_fresco.png")
const ALTAR_GLASS := preload("res://resources/textures/isaac_altar_stained_glass.png")
const STONE := preload("res://materials/isaac_interior_stone.gdshader")
const HALF_WIDTH := 27.0
const HALF_LENGTH := 38.0
const PORTAL_HALF_WIDTH := 3.3
const PORTAL_HEIGHT := 9.8
const CROSSING := 11.6
const DOME_RADIUS := 10.9

var _ivory := _stone("#d7cebe", "#a3998e", 0, 0.46)
var _siena := _stone("#c5a77d", "#8d6a48", 0, 0.43)
var _green := _stone("#4f6455", "#252e2b")
var _malachite := _stone("#3d8065", "#174438", 1, 0.30)
var _lapis := _stone("#385986", "#172842", 2, 0.33)
var _red := _stone("#925849", "#542f32", 0, 0.40)
var _gold := G.solid_material(Color("#c5a15e"))
var _bronze := Surfaces.make(Color("#5a4737"), Surfaces.Finish.BRONZE)
var _vault := G.solid_material(Color("#9a7958"))
var _blue := G.solid_material(Color("#536b81"))
var _window := _emission("#afd0d9", 0.43)
var _candle := _emission("#ffc875", 1.7)
var _silver := G.solid_material(Color("#ddd6c9"))


func build(room: Node3D) -> void:
	_gold.metallic = 0.61
	_gold.roughness = 0.46
	G.box(room, "MarblePavement", Vector3(0, -0.21, 0), Vector3(54, 0.42, 76), _ivory, true)
	_floor(room)
	for side in [-1, 1]:
		var wall := G.group(room, "AisleWall", Vector3(side * HALF_WIDTH, 0, 0))
		wall.rotation_degrees.y = -side * 90.0
		_wall(wall, 76.0, side == 1)
		var end := G.group(room, "EndWall", Vector3(0, 0, side * HALF_LENGTH))
		end.rotation_degrees.y = 180.0 if side == 1 else 0.0
		_wall(end, 54.0, false, true)
		_side_aisle(room, side)
		for z in [-12.7, 12.7]:
			_pier(room, Vector3(side * 12.7, 0, z), true)

		var nave := G.group(room, "NaveVault", Vector3(0, 0, side * CROSSING))
		nave.rotation_degrees.y = 180.0 if side == -1 else 0.0
		_barrel_vault(nave, CROSSING, 26.4, 25.0, 12.0)
		_seal_vault_end(nave, CROSSING, 26.4, 25.0, 12.0)
		var transept := G.group(room, "TranseptVault", Vector3(side * CROSSING, 0, 0))
		transept.rotation_degrees.y = side * 90.0
		_barrel_vault(transept, CROSSING, 15.4, 25.0, 12.0)
		_seal_vault_end(transept, CROSSING, 15.4, 25.0, 12.0)

	_dome(room)
	_iconostasis(room)
	_portal(room, Vector3(26.65, 0, 0), -PI * 0.5)
	for z in [-18.4, 0.0, 22.0]:
		_chandelier(room, Vector3(0, 8.8, z), 1.9 if z else 2.75, 12 if z else 18)
	for x in [-19.0, 19.0]:
		for z in [-22.0, 15.0]:
			_chandelier(room, Vector3(x, 6.5, z), 0.95, 8)
			_light(room, Vector3(x, 13.0, z), Color("#cbdde8"), 1.9, 23.0)
	for x in [-8.0, 8.0]:
		_light(room, Vector3(x, 8.0, -23.6), Color("#ffdbab"), 2.5, 25.0)
	for y in [27.0, 47.0, 64.0]:
		_light(room, Vector3(0, y, 0), Color("#d4e4ee"), 2.7, 36.0)


func _wall(wall: Node3D, span: float, has_door: bool, end_wall := false) -> void:
	G.box(wall, "MarbleWall", Vector3(0, 13.0, 0), Vector3(span, 26.0, 0.54), _ivory, true)
	for y: float in [0.35, 2.38, 9.6, 18.0, 23.9]:
		var finish: Material = _red if y < 3.0 else _gold
		if has_door and y - 0.19 < PORTAL_HEIGHT:
			var run := span * 0.5 - PORTAL_HALF_WIDTH
			for side in [-1, 1]:
				G.box(wall, "CorniceReturn", Vector3(side * (PORTAL_HALF_WIDTH + run * 0.5), y, 0.33),
						Vector3(run, 0.38, 0.62), finish)
		else:
			G.box(wall, "ContinuousCornice", Vector3(0, y, 0.33), Vector3(span, 0.38, 0.62), finish)
	var count := roundi(span / 9.4)
	var bay := span / count
	for index in count:
		var x := span * (float(index + 0.5) / count - 0.5)
		var pilaster_x := x - 3.43
		var panel_x := x
		if has_door and absf(x) < bay:
			# Mirror the two entrance bays around the bronze portal. The regular
			# rhythm would put one marble shaft through the right-hand leaf.
			pilaster_x = signf(x) * (PORTAL_HALF_WIDTH + 0.68)
			panel_x = signf(x) * (PORTAL_HALF_WIDTH + 3.3)
		_column(wall, "MarblePilaster", Vector3(pilaster_x, 0.3, 0.49), 12.2, 0.43, _green)
		_mosaic(wall, Vector3(panel_x, 5.2, 0.52), 3.8, 5.2, index)
		# At the ends the first aisle lights must clear both the spring
		# course (outer edge 13.35 m) and the coffers above its return.
		var window_x := x
		if end_wall and absf(absf(x) - CROSSING) < bay * 0.5:
			window_x = signf(x) * (CROSSING + 4.0)
		_window_frame(wall, Vector3(window_x, 13.3, 0.48), 2.05, 5.6)


func _side_aisle(room: Node3D, side: int) -> void:
	for z in [-28.8, -20.6, 20.6, 28.8]:
		_pier(room, Vector3(side * CROSSING, 0, z), false)
	for z in [-24.8, 24.8]:
		var bay := G.group(room, "SideAisleVault", Vector3(side * 20.0, 0, z - 13.2))
		_barrel_vault(bay, 7.1, 26.4, 16.4, 6.3)
		_seal_vault_end(bay, 7.1, 0.0, 16.4, 6.3)
		_seal_vault_end(bay, 7.1, 26.4, 16.4, 6.3)
		G.box(room, "ClerestoryMasonry", Vector3(side * 11.84, 20.7, z),
				Vector3(0.58, 8.6, 26.4), _ivory)
		for y in [16.5, 23.9]:
			G.box(room, "ClerestoryCornice", Vector3(side * 11.84, y, z), Vector3(1.0, 0.28, 26.4), _gold)
		G.box(room, "AisleSpringCourse", Vector3(side * 12.55, 16.54, z), Vector3(1.6, 0.40, 26.4), _ivory)
		G.box(room, "AisleRoofEnclosure", Vector3(side * 19.35, 25.1, z), Vector3(15.7, 0.32, 26.4), _vault)


func _pier(room: Node3D, at: Vector3, crossing: bool) -> void:
	var pier := G.group(room, "CrossingPylon" if crossing else "NavePier", at)
	var width := 3.65 if crossing else 2.16
	var height := 25.6 if crossing else 17.1
	G.box(pier, "StoneCore", Vector3.UP * height * 0.5, Vector3(width, height, width), _siena, true)
	for y in [0.48, 1.2, height - 1.17, height - 0.25]:
		G.box(pier, "CarvedImpost", Vector3.UP * y, Vector3(width + 0.48, 0.39, width + 0.48), _green if y < 2 else _gold)
	for side in 4:
		var face := G.group(pier, "MarbleFacing")
		face.rotation_degrees.y = side * 90.0
		G.box(face, "GreenMarbleBorder", Vector3(0, height * 0.48, width * 0.5 + 0.035),
				Vector3(width * 0.78, height * 0.76, 0.105), _green)
		G.box(face, "SienaMarbleInset", Vector3(0, height * 0.48, width * 0.5 + 0.1),
				Vector3(width * 0.64, height * 0.72, 0.065), _siena)
		if crossing:
			_mosaic(face, Vector3(0, 5.85, width * 0.5 + 0.22), 2.25, 4.0, side + 1)


func _floor(room: Node3D) -> void:
	var light: Array[Transform3D] = []
	var dark: Array[Transform3D] = []
	for x in range(-9, 9):
		for z in range(-12, 12):
			var at := Vector3((x + 0.5) * 2.98, 0.011, (z + 0.5) * 3.12)
			if Vector2(at.x, at.z).length() < 7.85:
				continue
			light.append(G.box_transform(at, Vector3(2.94, 0.022, 3.08)))
			dark.append(Transform3D(Basis(Vector3.UP, PI * 0.25), at + Vector3.UP * 0.017) *
					G.box_transform(Vector3.ZERO, Vector3(0.56, 0.012, 0.56)))
	G.batch(room, "PolychromeMarbleTiles", BoxMesh.new(), _siena, light)
	G.batch(room, "GreenMarbleInlays", BoxMesh.new(), _green, dark)
	_disc(room, "RosetteBackground", Vector3(0, 0.035, 0), 8.2, _red)
	_disc(room, "RosetteBorder", Vector3(0, 0.045, 0), 7.7, _ivory)
	_disc(room, "RosetteCenter", Vector3(0, 0.055, 0), 7.35, _green)
	for index in 16:
		var petal := G.group(room, "MarbleRosettePetal")
		petal.rotation.y = TAU * index / 16.0
		G.box(petal, "Petal", Vector3(0, 0.075, 3.8), Vector3(0.42, 0.014, 6.2), _siena)
		G.box(petal, "PetalTip", Vector3(0, 0.079, 6.25), Vector3(0.9, 0.014, 0.9), _ivory).rotation.y = PI / 4.0
	_disc(room, "RosetteHeart", Vector3(0, 0.083, 0), 1.35, _red)


func _barrel_vault(parent: Node3D, radius: float, length: float, spring: float, rise: float) -> void:
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 32:
		var a := PI * i / 32.0
		var b := PI * (i + 1) / 32.0
		var p := Vector3(radius * cos(a), spring + rise * sin(a), 0)
		var q := Vector3(radius * cos(b), spring + rise * sin(b), 0)
		_quad(mesh, p, q, q + Vector3.BACK * length, p + Vector3.BACK * length)
	mesh.generate_normals()
	G.mesh_part(parent, "VaultSoffit", Vector3.ZERO, mesh.commit(), _double_sided(_vault))
	var coffers: Array[Transform3D] = []
	var insets: Array[Transform3D] = []
	var rows := maxi(2, roundi(length / 3.3))
	for i in range(1, 12):
		var angle := PI * i / 12.0
		for row in rows:
			var at := Vector3((radius - 0.08) * cos(angle), spring + (rise - 0.15) * sin(angle), length * (row + 0.5) / rows)
			var pose := Transform3D(Basis(Vector3.BACK, angle - PI * 0.5), at)
			coffers.append(pose * G.box_transform(Vector3.ZERO, Vector3(radius * 0.20, 0.22, length / rows * 0.83)))
			insets.append(pose * G.box_transform(Vector3(0, -0.16, 0), Vector3(radius * 0.16, 0.12, length / rows * 0.67)))
	G.batch(parent, "GiltCofferFrames", BoxMesh.new(), _gold, coffers)
	G.batch(parent, "PaintedCofferInsets", BoxMesh.new(), _blue, insets)


func _seal_vault_end(parent: Node3D, radius: float, z: float, spring: float, rise: float) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 32:
		var a := PI * i / 32.0
		var b := PI * (i + 1) / 32.0
		var p := Vector3(radius * cos(a), spring + rise * sin(a), z)
		var q := Vector3(radius * cos(b), spring + rise * sin(b), z)
		_quad(surface, p, q, Vector3(q.x, spring - 0.14, z), Vector3(p.x, spring - 0.14, z))
	surface.generate_normals()
	G.mesh_part(parent, "ArchedTympanum", Vector3.ZERO, surface.commit(), _double_sided(_vault))


func _dome(room: Node3D) -> void:
	_pendentives(room)
	_ring(room, 47.0, DOME_RADIUS, 0.82)
	_ring(room, 58.2, DOME_RADIUS, 0.93)
	_ring(room, 68.7, 4.45, 0.62)
	for i in 24:
		var angle := TAU * i / 24.0
		var bay := G.group(room, "DomeDrumBay", Vector3(cos(angle), 0, sin(angle)) * (DOME_RADIUS + 0.16))
		bay.rotation.y = -angle - PI * 0.5
		G.box(bay, "DrumWall", Vector3(0, 52.3, -0.18), Vector3(2.94, 11.1, 0.6), _ivory)
		_window_frame(bay, Vector3(0, 49.4, 0.17), 1.8, 6.75)
		_column(bay, "DrumPilaster", Vector3(1.33, 47.5, 0.28), 10.55, 0.23, _gold)

	var shell := SurfaceTool.new()
	shell.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ring in 15:
		var y0 := ring / 15.0
		var y1 := (ring + 1) / 15.0
		for i in 96:
			var a := TAU * i / 96.0
			var b := TAU * (i + 1) / 96.0
			var p := _dome_point(a, y0)
			var q := _dome_point(b, y0)
			var r := _dome_point(b, y1)
			var t := _dome_point(a, y1)
			for vertex: Vector3 in [p, q, r, p, r, t]:
				shell.set_uv(Vector2(0.5, 0.5) + Vector2(vertex.x, vertex.z) * (0.495 / DOME_RADIUS))
				shell.add_vertex(vertex)
	shell.generate_normals()
	var painted_plaster := StandardMaterial3D.new()
	painted_plaster.cull_mode = BaseMaterial3D.CULL_DISABLED
	painted_plaster.albedo_texture = FRESCO
	painted_plaster.roughness = 0.95
	painted_plaster.emission_enabled = true
	painted_plaster.emission_texture = FRESCO
	painted_plaster.emission_energy_multiplier = 0.14
	G.mesh_part(room, "PaintedInnerDome", Vector3.ZERO, shell.commit(), painted_plaster)
	for y in [71.0, 76.0, 82.0, 86.8]:
		var radius: float = 4.45 - (y - 69.0) * 0.085
		_ring(room, y, radius, 0.37)
		if y < 86.8:
			for i in 16:
				var angle := TAU * i / 16.0
				var direction := Vector3(cos(angle), 0, sin(angle))
				var panel := G.group(room, "LanternOpening", direction * radius + Vector3.UP * y)
				panel.rotation.y = -angle - PI * 0.5
				G.box(panel, "LanternDrum", Vector3(0, 2.3, -0.22), Vector3(1.9, 5.2, 0.48), _ivory)
				_window_frame(panel, Vector3(0, 0.65, 0.04), 0.84, 3.2)
	_disc(room, "LanternCap", Vector3(0, 88.0, 0), 3.2, _gold)
	_relief_oval(room, "SilverDove", Vector3(0, 86.5, 0), Vector3(0.36, 0.3, 0.8), _silver)
	for side in [-1, 1]:
		var wing := _relief_oval(room, "DoveWing", Vector3(side * 0.59, 86.53, 0), Vector3(1.08, 0.13, 0.54), _silver)
		wing.rotation.y = side * 0.31


func _pendentives(room: Node3D) -> void:
	var transition := SurfaceTool.new()
	transition.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 96:
		var a := TAU * i / 96.0
		var b := TAU * (i + 1) / 96.0
		var v := Vector3(cos(a), 0, sin(a))
		var w := Vector3(cos(b), 0, sin(b))
		var v_span := CROSSING / maxf(absf(v.x), absf(v.z))
		var w_span := CROSSING / maxf(absf(w.x), absf(w.z))
		var bottom_a := v * v_span
		var bottom_b := w * w_span
		bottom_a.y = _crossing_arch_height(bottom_a)
		bottom_b.y = _crossing_arch_height(bottom_b)
		_quad(transition, bottom_a, bottom_b, w * DOME_RADIUS + Vector3.UP * 47.0,
				v * DOME_RADIUS + Vector3.UP * 47.0)
	transition.generate_normals()
	G.mesh_part(room, "Pendentives", Vector3.ZERO, transition.commit(), _double_sided(_vault))
	for i in 4:
		var decoration := G.group(room, "PendentiveMosaic", Vector3(9.0, 40.2, 9.0).rotated(Vector3.UP, PI * i * 0.5))
		decoration.rotation = Vector3(0.30, -3.0 * PI / 4.0 + PI * i * 0.5, 0)
		_mosaic(decoration, Vector3.ZERO, 3.2, 4.6, i)


static func _crossing_arch_height(at: Vector3) -> float:
	var across := minf(absf(at.x), absf(at.z)) / CROSSING
	return 25.0 + 12.0 * sqrt(maxf(0.0, 1.0 - across * across))


func _dome_point(angle: float, row: float) -> Vector3:
	var t := row * 1.15
	var radius := DOME_RADIUS * cos(t)
	return Vector3(radius * cos(angle), 58.2 + 11.8 * sin(t), radius * sin(angle))


func _iconostasis(room: Node3D) -> void:
	var screen := G.group(room, "MainIconostasis", Vector3(0, 0, -30.0))
	for level in 3:
		G.box(screen, "QuartziteSoleaStep", Vector3(0, 0.08 + level * 0.15, 2.1 - level * 0.28),
				Vector3(24.4, 0.16, 4.9 - level * 0.57), _red)
	G.collider(screen, "AltarBoundary", Vector3(0, 1.2, 0.65), Vector3(25.0, 2.4, 0.24))
	_solea_rail(screen)
	for side in [-1, 1]:
		G.box(screen, "WhiteMarbleIconostasisWing", Vector3(side * 7.05, 10.8, -0.08), Vector3(11.0, 21.6, 0.72), _ivory)
		for index in 5:
			var x: float = side * (2.78 + index * 2.02)
			_column(screen, "MalachiteCorinthianColumn", Vector3(x, 0.56, 0.91), 13.9, 0.53, _malachite)
		for index in 4:
			_mosaic(screen, Vector3(side * (3.79 + index * 2.02), 4.55, 0.35), 1.42, 3.7, index + 2)
			_mosaic(screen, Vector3(side * (3.79 + index * 2.02), 11.0, 0.35), 1.42, 3.05, index)
		_column(screen, "LapisRoyalDoorColumn", Vector3(side * 1.68, 0.59, 0.91), 9.4, 0.46, _lapis)
		G.box(screen, "RoyalDoorLeaf", Vector3(side * 0.68, 3.0, -0.09), Vector3(1.32, 4.95, 0.32), _gold)
		_mosaic(screen, Vector3(side * 0.68, 3.1, 0.12), 0.88, 2.5, side + 1)
		for x in [15.7, 20.4]:
			var chapel := Vector3(side * x, 0, -1.6)
			_column(screen, "ChapelColumn", chapel + Vector3(-1.6, 0, 0.2), 8.3, 0.43, _green)
			_column(screen, "ChapelColumn", chapel + Vector3(1.6, 0, 0.2), 8.3, 0.43, _green)
			_mosaic(screen, chapel + Vector3(0, 3.3, 0), 2.48, 4.3, int(x))
	for y in [14.2, 15.0, 20.8]:
		G.box(screen, "GildedEntablature", Vector3(0, y, 0.3), Vector3(25.4, 0.54, 1.56), _gold)
	_altar_window(screen)


func _altar_window(screen: Node3D) -> void:
	var at := Vector3(0, 9.44, -2.44)
	var pane := QuadMesh.new()
	pane.size = Vector2(3.43, 8.96)
	var glass := StandardMaterial3D.new()
	glass.albedo_texture = ALTAR_GLASS
	glass.roughness = 0.41
	glass.emission_enabled = true
	glass.emission_texture = ALTAR_GLASS
	glass.emission_energy_multiplier = 1.08
	G.box(screen, "AltarWindowRecess", at - Vector3.BACK * 0.12, Vector3(3.68, 9.16, 0.20), _bronze)
	G.mesh_part(screen, "ResurrectionStainedGlass", at, pane, glass).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for x in [-1.59, 1.59]:
		G.box(screen, "AltarWindowSideMoulding", at + Vector3(x, -0.56, 0.065),
				Vector3(0.13, 7.79, 0.19), _gold)
	G.box(screen, "AltarWindowSill", at + Vector3(0, -4.51, 0.065), Vector3(3.45, 0.16, 0.27), _ivory)
	Lighting.omni(screen, Vector3(0, 8.8, 1.76), Color("#e9c2a8"), 1.08, 11.6)


func _solea_rail(screen: Node3D) -> void:
	var spindles: Array[Transform3D] = []
	var collars: Array[Transform3D] = []
	for side in [-1, 1]:
		G.box(screen, "WhiteMarbleRail", Vector3(side * 7.35, 1.22, 0.71), Vector3(9.74, 0.13, 0.24), _ivory)
		G.box(screen, "WhiteMarbleRailBase", Vector3(side * 7.35, 0.55, 0.71), Vector3(9.74, 0.19, 0.29), _ivory)
		for index in 26:
			var x: float = side * (2.65 + index * 0.376)
			var at := Vector3(x, 0.91, 0.71)
			spindles.append(Transform3D(Basis.IDENTITY, at))
			collars.append(G.box_transform(at, Vector3(0.065, 0.11, 0.065)))
		for x in [2.4, 7.32, 12.22]:
			G.box(screen, "MarbleRailPost", Vector3(side * x, 0.86, 0.71), Vector3(0.21, 0.86, 0.24), _ivory)
	var baluster := CylinderMesh.new()
	baluster.top_radius = 0.017
	baluster.bottom_radius = 0.031
	baluster.height = 0.54
	baluster.radial_segments = 8
	G.batch(screen, "GiltSoleaBalusters", baluster, _gold, spindles)
	G.batch(screen, "GiltBalusterKnuckles", BoxMesh.new(), _gold, collars)


func _portal(room: Node3D, at: Vector3, yaw: float) -> void:
	var door := G.group(room, "SouthBronzePortal", at)
	door.rotation.y = yaw
	G.box(door, "PortalArchitrave", Vector3(0, PORTAL_HEIGHT * 0.5, 0.04),
			Vector3(2.0 * PORTAL_HALF_WIDTH, PORTAL_HEIGHT, 0.53), _gold)
	for x in [-1.4, 1.4]:
		G.box(door, "BronzeLeaf", Vector3(x, 4.65, 0.36), Vector3(2.76, 9.30, 0.24), _bronze)
		for y in [1.65, 4.5, 7.4]:
			G.box(door, "BronzeReliefFrame", Vector3(x, y, 0.52), Vector3(2.17, 2.22, 0.15), _gold)
			_relief_oval(door, "ReliefMedallion", Vector3(x, y, 0.61), Vector3(1.62, 1.82, 0.14), _bronze)


func _window_frame(parent: Node3D, at: Vector3, width: float, height: float) -> void:
	G.box(parent, "WindowArchitrave", at + Vector3.UP * height * 0.5, Vector3(width + 0.33, height + 0.32, 0.24), _gold)
	G.box(parent, "LuminousGlazing", at + Vector3(0, height * 0.5, 0.15), Vector3(width, height, 0.085), _window)
	for ratio in [0.16, 0.47, 0.78]:
		G.box(parent, "BronzeWindowTransom", at + Vector3(0, height * ratio, 0.215), Vector3(width, 0.08, 0.075), _bronze)
	G.box(parent, "BronzeWindowMullion", at + Vector3(0, height * 0.5, 0.217), Vector3(0.081, height, 0.076), _bronze)


func _mosaic(parent: Node3D, at: Vector3, width: float, height: float, variant: int) -> void:
	var icon := G.group(parent, "GiltMosaicPanel", at)
	G.box(icon, "GiltBorder", Vector3.ZERO, Vector3(width, height, 0.22), _gold)
	G.box(icon, "ColoredField", Vector3(0, 0, 0.14), Vector3(width * 0.87, height * 0.90, 0.08), _blue if variant % 2 == 0 else _bronze)
	_relief_oval(icon, "GoldHalo", Vector3(0, height * 0.242, 0.21), Vector3(width * 0.34, height * 0.19, 0.07), _gold)
	_relief_oval(icon, "Drapery", Vector3(0, -height * 0.12, 0.24), Vector3(width * 0.50, height * 0.53, 0.12), _red if variant % 3 == 0 else _lapis)
	_relief_oval(icon, "Face", Vector3(0, height * 0.225, 0.27), Vector3(width * 0.18, height * 0.128, 0.08), _siena)
	for side in [-1, 1]:
		var fold := G.box(icon, "GildedMantleEdge", Vector3(side * width * 0.13, -height * 0.17, 0.31),
				Vector3(width * 0.024, height * 0.40, 0.06), _gold)
		fold.rotation.z = side * 0.18


func _chandelier(room: Node3D, at: Vector3, radius: float, count: int) -> void:
	var lamp := G.group(room, "GildedChandelier", at)
	var stem := 20.0 if radius > 1.0 else 10.0
	G.box(lamp, "Suspension", Vector3.UP * stem * 0.5, Vector3(0.10, stem, 0.10), _bronze)
	_ring(lamp, 0, radius, 0.19)
	_ring(lamp, 0.24, radius * 0.67, 0.13)
	for i in count:
		var arm := G.group(lamp, "CandleArm")
		arm.rotation.y = TAU * i / count
		G.box(arm, "GiltArm", Vector3(radius * 0.60, 0.02, 0), Vector3(radius * 0.89, 0.09, 0.11), _gold)
		_relief_oval(arm, "Flame", Vector3(radius, 0.31, 0), Vector3(0.11, 0.28, 0.11), _candle)
	_light(room, at - Vector3.UP * 0.4, Color("#ffcf9f"), 1.6, 16.0)


func _light(room: Node3D, at: Vector3, color: Color, energy: float, reach: float) -> void:
	Lighting.omni(room, at, color, energy, reach)


func _column(parent: Node3D, title: String, at: Vector3, height: float, radius: float, material: Material) -> void:
	var shaft := CylinderMesh.new()
	shaft.top_radius = radius * 0.84
	shaft.bottom_radius = radius
	shaft.height = height * 0.93
	shaft.radial_segments = 24
	G.mesh_part(parent, title, at + Vector3.UP * height * 0.49, shaft, material)
	G.box(parent, "MarblePlinth", at + Vector3.UP * 0.18, Vector3(radius * 2.55, 0.38, radius * 2.55), _ivory)
	var capital := CylinderMesh.new()
	capital.top_radius = radius * 1.37
	capital.bottom_radius = radius * 0.85
	capital.height = radius * 1.44
	capital.radial_segments = 12
	G.mesh_part(parent, "CorinthianCapital", at + Vector3.UP * height * 0.96, capital, _gold)


func _ring(parent: Node3D, height: float, radius: float, width: float) -> void:
	var ring := TorusMesh.new()
	ring.inner_radius = radius - width * 0.5
	ring.outer_radius = radius + width * 0.5
	ring.rings = 72
	ring.ring_segments = 10
	G.mesh_part(parent, "CircularGiltMoulding", Vector3.UP * height, ring, _gold)


func _disc(parent: Node3D, title: String, at: Vector3, radius: float, material: Material) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.radial_segments = 64
	mesh.height = 0.013
	G.mesh_part(parent, title, at, mesh, material)


func _relief_oval(parent: Node3D, title: String, at: Vector3, size: Vector3, material: Material) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	mesh.radial_segments = 12
	mesh.rings = 8
	var part := G.mesh_part(parent, title, at, mesh, material)
	part.scale = size
	return part


func _quad(mesh: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for vertex in [a, b, c, a, c, d]:
		mesh.add_vertex(vertex)


static func _double_sided(material: StandardMaterial3D) -> StandardMaterial3D:
	var copy := material.duplicate() as StandardMaterial3D
	copy.cull_mode = BaseMaterial3D.CULL_DISABLED
	return copy


static func _stone(base: String, vein: String, mineral := 0, polish := 0.38) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = STONE
	material.set_shader_parameter(&"stone", Color(base))
	material.set_shader_parameter(&"vein", Color(vein))
	material.set_shader_parameter(&"mineral", mineral)
	material.set_shader_parameter(&"polish", polish)
	return material


static func _emission(color: String, energy: float) -> StandardMaterial3D:
	var material := G.solid_material(Color(color))
	material.emission_enabled = true
	material.emission = Color(color)
	material.emission_energy_multiplier = energy
	return material
