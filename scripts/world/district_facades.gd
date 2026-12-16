@tool
extends RefCounted

enum Kind { TENEMENT, MERCHANT, SHOP, CIVIC, WAREHOUSE }

const StaticDepth = preload("res://scripts/world/static_depth_mesh.gd")
const Geometry = preload("res://scripts/world/district_geometry.gd")
const Surfaces = preload("res://scripts/world/district_surfaces.gd")
const Finish = Surfaces.Finish
const Profile = preload("res://scripts/world/facade_profile.gd")
const Record = preload("res://scripts/world/city_building_record.gd")
const Registry = preload("res://scripts/world/city_building_registry.gd")
const CATALOG = preload("res://resources/architecture/frontages.tres")
const PURPOSES := [&"tenement", &"merchant_house", &"shop", &"civic", &"warehouse"]
const Modules := preload("res://scripts/world/frontage_modules.gd")
const Returns := preload("res://scripts/world/frontage_returns.gd")
const RoofSections := preload("res://scripts/world/frontage_roof.gd")
const WINDOW := preload("res://scenes/world/props/facade_window.tscn")

static var unit_box := StaticDepth.unit_box()
static var trim := Surfaces.make(Color("#c4b49a"), Finish.CUT_STONE)
static var stone := Surfaces.make(Color("#82786d"), Finish.CUT_STONE)
static var brick_stack := Geometry.solid_material(Color("#87594b"))
static var soot := Geometry.solid_material(Color("#544941"))
static var doors_panel := Surfaces.make(Color("#614638"), Finish.WOOD)
static var iron := Geometry.solid_material(Color("#343b38"))
static var drain := CylinderMesh.new()
static var glass := Surfaces.glazing()
static var wood := Surfaces.make(Color("#4d3528"), Finish.WOOD)
static var window_batches: Dictionary = {}
static var window_lintel: Transform3D
static var window_imposts: Array[Transform3D] = []

# Only finished, immutable shell materials may be shared. Surfaces.make()
# intentionally stays a factory: interiors and landmarks edit their uniforms.
const SHELL_MATERIAL_LIMIT := 128
static var _shell_materials: Dictionary[Array, ShaderMaterial] = {}


static func _shell_material(tint: Color, finish: Finish, weathering := 1.0) -> ShaderMaterial:
	var key := [tint, finish, weathering]
	if _shell_materials.has(key):
		return _shell_materials[key]
	var material := Surfaces.make(tint, finish)
	if finish == Finish.PLASTER:
		material.set_shader_parameter(&"plaster_weathering", weathering)
	if _shell_materials.size() < SHELL_MATERIAL_LIMIT:
		_shell_materials[key] = material
	return material


func _init() -> void:
	if not window_batches.is_empty():
		return
	drain.top_radius = 0.053
	drain.bottom_radius = 0.053
	drain.height = 1.0
	drain.radial_segments = 7
	var window_template := WINDOW.instantiate()
	for part: MeshInstance3D in window_template.find_children("*", "MeshInstance3D", false, false):
		if part.name == &"Lintel":
			window_lintel = part.transform
			# Keep the two springing blocks in the same batch as the solid
			# lintels. Only the arched bays need a clear span between them.
			var outer := window_lintel.basis.x.length() * 0.5
			var inside := Modules.FANLIGHT_RADIUS + 0.01
			var block := window_lintel.scaled_local(Vector3((outer - inside) / (outer * 2.0), 1, 1))
			for side: float in [-1.0, 1.0]:
				block.origin.x = side * (outer + inside) * 0.5
				window_imposts.append(block)
		var key := [part.mesh, part.material_override]
		if not window_batches.has(key):
			var pieces: Array[Transform3D] = []
			window_batches[key] = {"name": "Windows" + str(part.name), "pieces": pieces}
		window_batches[key].pieces.append(part.transform)
	window_template.free()


func add_building(parent: Node3D, label: String, location: Vector2, yaw: float,
		size: Vector2, floors: int, kind: Kind, color: Color, design_context: Dictionary = {},
		identity_center := Vector2.INF) -> void:
	var building := Geometry.group(parent, label, Vector3(location.x, -0.05, location.y))
	building.rotation_degrees.y = yaw
	var width := size.x
	var depth := size.y
	var front := depth * 0.5
	var floor_height := 2.85 if kind == Kind.WAREHOUSE else 2.65
	var height := 0.48 + floor_height * floors
	var id := _lot_id(parent, label, location if identity_center == Vector2.INF else identity_center)
	var variant := id.hash()
	var profile := _profile_for(kind, variant)
	var ctx := Modules.context(parent,design_context)
	# Only ordinary housing/tenements and surveyed ordinary frontage groups.
	# Key landmarks, civic buildings, industrial uses, story shops and gardens
	# never enter this default path. Individual converted lots can opt in.
	if ctx.is_empty() and kind in [Kind.TENEMENT,Kind.MERCHANT] and parent.name in [
			&"Buildings",&"AdditionalFrontages",&"SouthernPerimeterBlocks",&"CompletedStreetBlocks",
			&"WesternResidentialBlock",&"MainStreetWesternBlock",&"MorskayaCourtyards",
			&"SouthernServiceCourts",&"CanalCourtRanges",&"OuterCanalCourts"]:
		ctx = {"character":"quay" if "Quay" in label or "Canal" in String(parent.name) else "residential"}
	# These nine addresses are authored linking tenements, not the landmarks
	# next to them. Never whitelist the whole Landmarks or UrbanBlocks tree.
	if ctx.is_empty() and kind in [Kind.TENEMENT,Kind.MERCHANT]:
		var surveyed := false
		if parent.name == &"UrbanBlocks":
			surveyed = label in ["CanalNorthEnd","GardenFrontage","InnerCanalCourtyardHouse",
					"QuayEastHouse","QuayLodging","SouthStreetCorner"]
		elif parent.name == &"ConnectingFrontages" and parent.get_parent() and parent.get_parent().name == &"Landmarks":
			surveyed = label in ["AdmiraltyTenement","MorskayaHouse","VoznesenskyHouse"]
		if surveyed:
			ctx = {"character":"quay" if "Canal" in label or "Quay" in label else "residential"}
	if not ctx.is_empty() and not Modules.allowed(building,Modules.rectangle(size)): ctx.clear()
	var cfg: Dictionary = CATALOG.composition_for(id,ctx) if not ctx.is_empty() else {}

	var record := _describe(building, id, label, profile, floors, Vector3(width, height, depth))
	record.purpose = PURPOSES[kind]
	record.finishes = PackedStringArray(["brick" if kind == Kind.WAREHOUSE else "plaster", "granite", "painted_roof_sheet"])
	record.footprint = PackedVector2Array([
		Vector2(-width * 0.5, -front), Vector2(width * 0.5, -front),
		Vector2(width * 0.5, front), Vector2(-width * 0.5, front),
	])
	var door_x: float = Returns.PORTALS.get(id, 0.0)
	record.main_entrance = building.to_global(Vector3(door_x, 0.04, front + 0.60))
	record.has_main_entrance = true
	record.entrance_outward = building.global_basis.z.normalized()
	var wall: Material
	var roof_material: Material
	# Two-sided shells already carry their materials on each surface. Do
	# not allocate two temporary shaders and bind/unbind an override first.
	if cfg.is_empty():
		var tint := Color.from_hsv(color.h, minf(color.s * 1.12, 0.50), color.v * 0.88)
		wall = Surfaces.brick(tint.lerp(Color("#95594a"), 0.58)) if kind == Kind.WAREHOUSE \
				else _shell_material(tint, Finish.PLASTER, profile.weathering)
		var roof_colors := ["#344642", "#4a4e56", "#60433a", "#465653"]
		var roof_color := Color("#594039") if kind == Kind.WAREHOUSE else Color(roof_colors[variant % roof_colors.size()])
		# A shop also uses the roof finish as its batch key for the signboard.
		roof_material = Surfaces.make(roof_color, Finish.SHEET_METAL) if kind == Kind.SHOP \
				else _shell_material(roof_color, Finish.SHEET_METAL)
	var masonry := Geometry.box(building, "Masonry", Vector3(0, height * 0.5, 0), Vector3(width, height, depth), wall, true)
	if not cfg.is_empty():
		Modules.mark(building,cfg,[2],[0])
		record.architectural_style = cfg.family
		var shell := masonry.mesh as BoxMesh
		masonry.mesh = Modules.two_sided_box(shell,Modules.material("street_brick" if cfg.family == &"industrial_brick" else "street",variant),
				Modules.material("brick" if variant%3 else "court",variant))
		masonry.set_meta(&"ap4_box_size",shell.size)
		roof_material = Modules.material("roof",variant)

	var plinth_extent := Modules.PLINTH_OUTSET * 2.0
	Geometry.box(building, "Plinth", Vector3(0, 0.23, 0), Vector3(width + plinth_extent, 0.46, depth + plinth_extent), stone)
	Geometry.box(building, "Cornice", Vector3(0, height - 0.10, 0), Vector3(width + 0.36, 0.28, depth + 0.36), trim)
	var roof: Mesh
	var pitched := PrismMesh.new()
	var rise := (1.75 if kind == Kind.WAREHOUSE else 1.12) + (variant % 5) * 0.13
	pitched.size = Vector3(depth + 0.26, rise, width + 0.28)
	var is_mansard := kind == Kind.TENEMENT and width >= 9.0 and variant % 3 != 1
	var is_hipped := kind == Kind.MERCHANT or kind == Kind.CIVIC
	if not cfg.is_empty():
		is_mansard = cfg.roof == "attic"
		is_hipped = cfg.roof == "hip"
	roof = _trapezoid_roof(width, depth, rise, is_mansard) if is_mansard or is_hipped else pitched
	var roof_node := Geometry.mesh_part(building, "PitchedRoof", Vector3(0, height + rise * 0.5, 0), roof, roof_material)
	if not is_mansard and not is_hipped:
		roof_node.rotation_degrees.y = 90
	if is_mansard:
		# Sample the actual trapezoid at the sill. On a very shallow lot
		# the lower edge of the glazing otherwise disappears into the pitch.
		var slope_z := (front + 0.10) * lerpf(1.0, 0.64, (0.51 - 0.18) / rise)
		var dormer_z := maxf(front - 0.087, slope_z - 0.025 + 0.003)
		for nominal_x: float in [-width * 0.27, 0.0, width * 0.27]:
			var x := Returns.dormer(id, nominal_x)
			Geometry.box(building, "DormerCasing", Vector3(x,height+0.49,dormer_z-0.253),
					Vector3(0.69,0.57,0.49), trim)
			Geometry.box(building, "DormerGlass", Vector3(x,height+0.51,dormer_z),
					Vector3(0.42,0.36,0.05), iron)
	var stacks: Array[Transform3D] = []
	var caps: Array[Transform3D] = []
	var count := 2 if width > 13.0 or (width > 8.0 and variant % 3 == 0) else 1
	for i in count:
		var x := width * (0.28 if i == 0 else -0.27)
		var shaft_height := 0.88 + ((variant + i) % 4) * 0.25
		var shaft_width := 0.70 if kind == Kind.WAREHOUSE else 0.48 + (variant % 2) * 0.11
		var base := height - 0.03
		shaft_height += rise
		stacks.append(Geometry.box_transform(Vector3(x, base + shaft_height * 0.5, 0), Vector3(shaft_width, shaft_height, 0.58)))
		caps.append(Geometry.box_transform(Vector3(x, base + shaft_height, 0), Vector3(shaft_width + 0.12, 0.13, 0.69)))
	Geometry.batch(building, "BrickFlues", unit_box, brick_stack, stacks)
	Geometry.batch(building, "FlueCaps", unit_box, soot, caps)

	building.set_meta(&"facade_floors", floors)
	var window_transforms: Array[Transform3D] = []
	var trim_transforms: Array[Transform3D] = []
	var pipes: Array[Transform3D] = []
	var base_course: Array[Transform3D] = []
	var niche_jambs: Array[Transform3D] = []
	var ornaments: Array[Transform3D] = []
	var regular_spacing := 2.48 if kind in [Kind.WAREHOUSE, Kind.SHOP] else 2.18
	var arched_bays := {}
	var balcony := cfg.is_empty() and kind == Kind.MERCHANT and width >= 10.0
	var ap4_metal: Array[Transform3D] = []
	var ap4_glass: Array[Transform3D] = []
	var fanlights: Array[Transform3D] = []
	for side in 4:
		var orientation := Basis(Vector3.UP, side * PI * 0.5)
		var span := width if side % 2 == 0 else depth
		var wall_depth := depth * 0.5 if side % 2 == 0 else width * 0.5
		var side_transform := Transform3D(orientation, Vector3.ZERO)
		if not cfg.is_empty():
			var frame := Transform3D(orientation,orientation * Vector3(0,0,wall_depth))
			Modules.face(frame,span,height,floors,cfg,side==0,side==0,kind==Kind.SHOP and side==0,
					window_transforms,trim_transforms,ap4_metal,ap4_glass,fanlights,arched_bays,depth,id,side)
			continue
		for index in 3:
			var y := 0.08 + float(index) * 0.245
			base_course.append(side_transform * Geometry.box_transform(
					Vector3(0, y, wall_depth + 0.006), Vector3(span + 0.10, 0.211, 0.12 - index * 0.015)))
		trim_transforms.append(side_transform * Geometry.box_transform(
				Vector3(0, height - 0.29, wall_depth + 0.06), Vector3(span + 0.16, 0.11, 0.18)))
		var bays := Modules.bay_count(span, regular_spacing, side == 0)
		var axes := Returns.axes(id, side, span, bays)
		var bay_width := span / bays
		for floor_index in floors:
			var y := 1.73 + floor_index * floor_height
			if floor_index > 0:
				trim_transforms.append(Transform3D(orientation, Vector3.ZERO) * Geometry.box_transform(
						Vector3(0, y - 1.02, wall_depth), Vector3(span, 0.13, 0.18)))
			for bay in bays:
				if side == 0 and bay * 2 == bays - 1 and (floor_index == 0 or (balcony and floor_index == 1)):
					if floor_index == 0 and bays == 1:
						window_transforms.append(Transform3D(Basis.from_scale(Vector3(0.82, 0.16, 1.0)),
								Vector3(door_x, 2.86, front + 0.17)))
					continue
				var x: float = axes.get(bay, (bay + 0.5) * bay_width - span * 0.5)
				var dimensions := Vector3.ONE
				if kind == Kind.WAREHOUSE:
					dimensions = Vector3(0.82, 0.79, 1)
				elif floor_index == 0 and kind in [Kind.MERCHANT, Kind.SHOP] and side == 0:
					dimensions = Vector3(1.39, 1.19, 1) if kind == Kind.SHOP else Vector3(1.16, 1.12, 1)
				# A 1.05 m strip between the corner drain and QuayLodging
				# takes a slender service casement, including its jambs.
				if side == 0 and id == Returns.SLENDER_RETURN and axes.has(bay):
					dimensions.x = 0.53
				var placement := Vector3(x, y, wall_depth)
				window_transforms.append(Transform3D(orientation.scaled_local(dimensions), orientation * placement))
				for jamb_side in [-1.0, 1.0]:
					var jamb := placement + Vector3(jamb_side * 0.465 * dimensions.x, 0, 0.15)
					niche_jambs.append(side_transform * Geometry.box_transform(
							jamb, Vector3(0.13 * dimensions.x, 1.38 * dimensions.y, 0.22)))
				if floor_index == 0 and kind != Kind.WAREHOUSE:
					var key := placement + Vector3(0, 0.80 * dimensions.y, 0.15)
					trim_transforms.append(side_transform * Geometry.box_transform(
							key, Vector3(0.19, 0.23, 0.27)))
				if (side == 0 and floor_index == 1) or (kind == Kind.WAREHOUSE and floor_index == 0):
					var hood := placement + Vector3(0, 0.79 * dimensions.y, 0.19)
					_window_hood(ornaments, side_transform, hood, dimensions.x, profile.ornament)
		if side == 0 and profile.brackets:
			for bay in bays:
				var x: float = axes.get(bay, (bay + 0.5) * bay_width - span * 0.5)
				ornaments.append(Geometry.box_transform(Vector3(x, height - 0.32, front + 0.11),
						Vector3(0.25, 0.32, 0.29)))
		if profile.rusticated and side == 0:
			# Short courses fit the piers between ground-floor openings.
			for bay in range(1, bays):
				var x := bay * bay_width - span * 0.5
				var block_width := minf(0.56, bay_width - 1.53)
				if axes.has(bay) or axes.has(bay - 1):
					var left: float = axes.get(bay - 1, x - bay_width * 0.5)
					var right: float = axes.get(bay, x + bay_width * 0.5)
					x = (left + right) * 0.5
					var reveal := 1.76 if door_x != 0.0 else 1.20
					block_width = minf(block_width, right - left - reveal)
					if block_width < 0.04: continue
				for course in 6:
					ornaments.append(Geometry.box_transform(Vector3(x, 0.93 + 0.29 * course, front + 0.035),
							Vector3(block_width, 0.24, 0.13)))
		if side == 0 or side == 2:
			for sign_x in [-1, 1]:
				var inset := 0.05 if id == Returns.SLENDER_RETURN and side == 0 and sign_x == 1 else 0.25
				var position := Vector3(sign_x * (span * 0.5 - inset), height * 0.5, wall_depth + 0.07)
				pipes.append(Transform3D(orientation.scaled_local(Vector3(1, height - 0.33, 1)), orientation * position))
				if kind in [Kind.TENEMENT, Kind.MERCHANT]:
					trim_transforms.append(Transform3D(orientation, Vector3.ZERO) * Geometry.box_transform(
							Vector3(position.x - sign_x * 0.13, height * 0.5, wall_depth + 0.065),
							Vector3(0.20, height - 0.55, 0.14)))
	if not cfg.is_empty():
		Geometry.batch(building,"CastIronAndRainpipes",unit_box,iron,ap4_metal)
		Geometry.batch(building,"BasementLights",unit_box,glass,ap4_glass)
		Geometry.batch(building,"ArchedFanlights",Modules.fanlight_mesh(),glass,fanlights)
	Geometry.batch(building, "CutStoneBase", unit_box, stone, base_course)
	Geometry.batch(building, "WindowReveals", unit_box, trim, niche_jambs)
	Geometry.batch(building, "FacadeOrnaments", unit_box, trim, ornaments)
	Geometry.batch(building, "Downpipes", drain, iron, pipes)
	building.set_meta(&"facade_window_transforms", window_transforms)
	batch_windows(building, window_transforms, arched_bays)

	var portal := 2.2 if kind == Kind.WAREHOUSE else 1.28
	Geometry.box(building, "Portal", Vector3(door_x, 1.34, front + 0.08), Vector3(portal + 0.42, 2.65, 0.21), trim)
	Geometry.box(building, "DoubleDoor", Vector3(door_x, 1.26, front + 0.21), Vector3(portal, 2.45, 0.13), wood)
	Geometry.box(building, "DoorMeetingStile", Vector3(door_x, 1.26, front + 0.29), Vector3(0.065, 2.43, 0.05), iron)
	var panels: Array[Transform3D] = []
	for x in [-portal * 0.25, portal * 0.25]:
		for y in [0.59, 1.45, 2.00]:
			panels.append(Geometry.box_transform(Vector3(door_x + x, y, front + 0.29), Vector3(portal * 0.36, 0.29, 0.035)))
		panels.append(Geometry.box_transform(Vector3(door_x + x * 0.20, 1.10, front + 0.31), Vector3(0.04, 0.15, 0.055)))
	Geometry.batch(building, "DoorPanels", unit_box, doors_panel, panels)
	if kind == Kind.WAREHOUSE:
		var straps: Array[Transform3D] = []
		for x in [-portal * 0.25, portal * 0.25]:
			for y in [0.49, 1.65, 2.22]:
				straps.append(Geometry.box_transform(Vector3(door_x + x, y, front + 0.313),
						Vector3(portal * 0.44, 0.072, 0.029)))
			straps.append(Geometry.box_transform(Vector3(door_x + x * 0.25, 1.08, front + 0.334),
					Vector3(0.13, 0.16, 0.036)))
		Geometry.batch(building, "ForgedWarehouseDoorStraps", unit_box, iron, straps)

	trim_transforms.append(Geometry.box_transform(Vector3(door_x, 2.68, front + 0.18), Vector3(portal + 0.62, 0.17, 0.40)))
	if cfg.is_empty() and profile.pilasters and width >= 7.0:
		for side in [-1, 1]:
			var x: float = side * (width * 0.5 - 0.31)
			trim_transforms.append(Geometry.box_transform(Vector3(x, height * 0.5, front + 0.14), Vector3(0.36, height - 0.3, 0.31)))
			trim_transforms.append(Geometry.box_transform(Vector3(x, height - 0.32, front + 0.17), Vector3(0.58, 0.22, 0.43)))
	if balcony:
		Geometry.box(building, "BalconyFrenchDoor", Vector3(0, 4.65, front + 0.16),
				Vector3(1.13, 1.90, 0.19), wood)
		for x in [-0.24, 0.24]:
			Geometry.box(building, "BalconyDoorGlass", Vector3(x, 4.87, front + 0.263),
					Vector3(0.37, 1.14, 0.05), glass)
		Geometry.box(building, "BalconySlab", Vector3(0, 3.65, front + 0.43), Vector3(2.6, 0.14, 0.90), stone)
		var rails: Array[Transform3D] = []
		for i in 9:
			var x := -1.18 + i * 0.295
			rails.append(Geometry.box_transform(Vector3(x, 4.04, front + 0.85), Vector3(0.045, 0.72, 0.045)))
		rails.append(Geometry.box_transform(Vector3(0, 4.41, front + 0.85), Vector3(2.49, 0.08, 0.075)))
		for x in [-1.2, 1.2]:
			rails.append(Geometry.box_transform(Vector3(x, 4.41, front + 0.45), Vector3(0.07, 0.08, 0.82)))
		Geometry.batch(building, "WroughtIronBalcony", unit_box, iron, rails)
	if kind == Kind.CIVIC:
		var shaft := CylinderMesh.new()
		shaft.radial_segments = 10
		shaft.top_radius = 0.16
		shaft.bottom_radius = 0.20
		shaft.height = height - 0.5
		var colonnade: Array[Transform3D] = []
		# Keep every shaft on a pier, clear of the actual lintel even at its
		# wider foot. Resolve each pair symmetrically around the portal.
		var spacing := regular_spacing if cfg.is_empty() else float(cfg.module)
		var count_bays := Modules.bay_count(width, spacing, true)
		var cell := width / count_bays
		var half_lintel := window_lintel.basis.x.length() * 0.5
		# In the one- and three-bay library variants both shafts must
		# share the same pier. Fit the pair between portal and reveal.
		var portal_edge := (portal + 0.62) * 0.5
		var pier := (width * 0.5 if count_bays == 1 else cell - half_lintel) - portal_edge
		if count_bays <= 3:
			shaft.bottom_radius = clampf((pier - 0.06) * 0.25, 0.02, shaft.bottom_radius)
			shaft.top_radius = shaft.bottom_radius * 0.80
		var clearance := half_lintel + shaft.bottom_radius + 0.02
		for x: float in [-0.23, -0.15, 0.15, 0.23]:
			var axis := x * width
			var opening := roundf(axis / cell) * cell
			if count_bays <= 3:
				axis = signf(x) * (portal_edge + pier * (0.25 if absf(x) < 0.2 else 0.75))
			elif absf(axis - opening) < clearance:
				axis = opening + signf(x) * clearance * (1 if absf(axis) >= absf(opening) else -1)
			colonnade.append(Transform3D(Basis.IDENTITY, Vector3(axis, height * 0.5, front + 0.36)))
		Geometry.batch(building, "ClassicalColumns", shaft, trim, colonnade)
		var pediment := PrismMesh.new()
		pediment.size = Vector3(width * 0.54, 1.05, 0.45)
		Geometry.mesh_part(building, "CivicPediment", Vector3(0, height + 0.36, front - 0.04), pediment, trim)
	if kind == Kind.SHOP:
		Geometry.box(building, "Signboard", Vector3(0, 3.13, front + 0.15), Vector3(width - 1.25, 0.34, 0.16), roof_material)
		var sign_label := Label3D.new()
		sign_label.name = "HandPaintedSign"
		sign_label.position = Vector3(0, 3.13, front + 0.245)
		sign_label.text = "МАНУФАКТУРНАЯ ЛАВКА" if label == "NevskyDraper" else "ТОРГОВАЯ  ЛАВКА"
		if label == "NevskyDraper":
			record.title = "Мануфактурная лавка"
		sign_label.font_size = 38
		sign_label.pixel_size = 0.005
		sign_label.outline_size = 0
		sign_label.modulate = Color("#eed7a0")
		building.add_child(sign_label)
	Geometry.batch(building, "StoneTrim", unit_box, trim, trim_transforms)


func _profile_for(kind: Kind, variant: int) -> Profile:
	match kind:
		Kind.CIVIC:
			return CATALOG.civic
		Kind.WAREHOUSE:
			return CATALOG.warehouse
	var choices := CATALOG.commercial if kind in [Kind.SHOP, Kind.MERCHANT] else CATALOG.residential
	return choices[variant % choices.size()]


func _lot_id(parent: Node3D, label: String, location: Vector2) -> StringName:
	var district_path := ""
	var ancestor: Node = parent
	while ancestor:
		var script := ancestor.get_script() as Script
		if script and script.resource_path == "res://scripts/world/petersburg_district.gd":
			break
		district_path = String(ancestor.name) + "/" + district_path
		ancestor = ancestor.get_parent()
	return StringName("%s%s@%d,%d" % [district_path, label, roundi(location.x * 100), roundi(location.y * 100)])


func _describe(building: Node3D, id: StringName, label: String, profile: Profile,
		floors: int, dimensions: Vector3) -> Record:
	var record := Record.new()
	record.id = id
	record.title = label
	record.district = String(id).get_slice("/", 0)
	record.architectural_style = profile.id
	record.floors = floors
	record.dimensions = dimensions
	record.wear = profile.weathering
	record.frontage_transform = building.global_transform
	building.set_meta(&"city_building", record)
	building.add_to_group(Registry.GROUP)
	return record


func _window_hood(parts: Array[Transform3D], orientation: Transform3D, at: Vector3,
		width: float, ornament: Profile.Ornament) -> void:
	var half_span := width * 0.56
	if ornament == Profile.Ornament.LINTEL:
		parts.append(orientation * Geometry.box_transform(at, Vector3(half_span * 2.0, 0.13, 0.29)))
		return
	var rise := 0.22 if ornament == Profile.Ornament.ARCH else 0.15
	var segments := 2 if ornament == Profile.Ornament.PEDIMENT else 6
	var previous := at + Vector3.LEFT * half_span
	for index in range(1, segments + 1):
		var along := 2.0 * index / segments - 1.0
		var point := at + Vector3(along * half_span, rise * (1.0 - along * along), 0.0)
		var chord := point - previous
		var section := Basis(Vector3.BACK, atan2(chord.y, chord.x))
		section = section.scaled_local(Vector3(chord.length() + 0.04, 0.10, 0.24))
		parts.append(orientation * Transform3D(section, (point + previous) * 0.5))
		previous = point


func batch_windows(building: Node3D, placements: Array[Transform3D], arched_bays: Dictionary = {}) -> void:
	for key: Array in window_batches:
		var group: Dictionary = window_batches[key]
		var transforms: Array[Transform3D] = []
		for i in placements.size():
			var placement := placements[i]
			var arched := arched_bays.has(i)
			for piece: Transform3D in group.pieces:
				if arched and piece == window_lintel:
					for block in window_imposts:
						transforms.append(placement * block)
				else:
					transforms.append(placement * piece)
		Geometry.batch(building, group.name, key[0], key[1], transforms)


func _trapezoid_roof(width: float, depth: float, rise: float, mansard: bool) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_smooth_group(-1)
	var base := Vector2(width+0.20,depth+0.20) * 0.5
	var crown := base * (Vector2(0.82,0.64) if mansard else Vector2(0.70,0.18))
	var bottom := [Vector3(-base.x,-rise*0.5,-base.y),Vector3(base.x,-rise*0.5,-base.y),
		Vector3(base.x,-rise*0.5,base.y),Vector3(-base.x,-rise*0.5,base.y)]
	var top := [Vector3(-crown.x,rise*0.5,-crown.y),Vector3(crown.x,rise*0.5,-crown.y),
		Vector3(crown.x,rise*0.5,crown.y),Vector3(-crown.x,rise*0.5,crown.y)]
	for i in 4:
		var j := (i+1)%4
		for point: Vector3 in [bottom[i],bottom[j],top[j],bottom[i],top[j],top[i]]:
			surface.add_vertex(point)
	for i in [0,1,2,0,2,3]:
		surface.add_vertex(top[i])
	surface.generate_normals()
	return surface.commit()


func add_polygon_building(parent: Node3D, label: String, outline: PackedVector2Array,
		height: float, floors: int, color: Color, roof_color: Color, rise: float,
		shop_edges: Array = [], base := -0.05, party_edges: Array = [], home_door_edge := -1,
		identity_center := Vector2.INF, design_context: Dictionary = {}) -> void:
	# The convex outline follows the street and party walls in parent coordinates.
	var building := Geometry.group(parent, label, Vector3.UP * base)
	building.set_meta(&"plan_polygon", outline)
	building.set_meta(&"facade_floors", floors)
	var roof_center := Vector2.ZERO
	for point in outline:
		roof_center += point
	roof_center /= outline.size()
	var apex := Vector3(roof_center.x, height + rise, roof_center.y)
	var bounds := Rect2(outline[0], Vector2.ZERO)
	for point in outline:
		bounds = bounds.expand(point)
	var id := _lot_id(parent, label, bounds.get_center() if identity_center == Vector2.INF else identity_center)
	var ctx := Modules.context(parent,design_context)
	if not ctx.is_empty() and not Modules.allowed(parent,outline): ctx.clear()
	var cfg: Dictionary = CATALOG.composition_for(id,ctx) if not ctx.is_empty() else {}
	var street: Array = Array(ctx.get("street_edges",[0]))
	var court: Array = Array(ctx.get("court_edges",[2]))
	var purpose := Kind.SHOP if not shop_edges.is_empty() else Kind.TENEMENT
	var profile := _profile_for(purpose, id.hash())
	var record := _describe(building, id, label, profile, floors, Vector3(bounds.size.x, height, bounds.size.y))
	record.purpose = PURPOSES[purpose]
	record.footprint = outline
	record.finishes = PackedStringArray(["plaster", "painted_roof_sheet"])
	var masonry: Material
	var courtyard_material: Material
	var back := SurfaceTool.new()
	if cfg.is_empty():
		masonry = _shell_material(color, Finish.PLASTER, profile.weathering)
	else:
		Modules.mark(building,cfg,street,court)
		record.architectural_style = cfg.family
		var brick_front: bool = cfg.family == &"industrial_brick"
		var brick_back := id.hash()%3 != 0
		record.finishes = PackedStringArray(["brick" if brick_front else "plaster",
				"court_brick" if brick_back else "court_limewash","painted_roof_sheet"])
		masonry = Modules.material("street_brick" if brick_front else "street",id.hash())
		courtyard_material = Modules.material("brick" if brick_back else "court",id.hash())
		back.begin(Mesh.PRIMITIVE_TRIANGLES)
		back.set_smooth_group(-1)
	var back_used := false
	var metal_parts: Array[Transform3D] = []
	var cellar_glass: Array[Transform3D] = []
	var fanlights: Array[Transform3D] = []
	var wall := SurfaceTool.new()
	var roof_surface := SurfaceTool.new()
	for surface in [wall, roof_surface]:
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		surface.set_smooth_group(-1)
	var points := PackedVector3Array([apex])
	var moldings: Array[Transform3D] = []
	var windows: Array[Transform3D] = []
	var arched_bays := {}
	for i in outline.size():
		var a := Vector3(outline[i].x, 0, outline[i].y)
		var next := outline[(i + 1) % outline.size()]
		var b := Vector3(next.x, 0, next.y)
		var top_a := a + Vector3.UP * height
		var top_b := b + Vector3.UP * height
		points.append(a)
		points.append(top_a)
		var face_surface := wall
		if not cfg.is_empty() and i in court and not i in party_edges:
			face_surface = back
			back_used = true
		for vertex in [a, b, top_b, a, top_b, top_a]:
			face_surface.add_vertex(vertex)
		if cfg.is_empty():
			for vertex in [top_a, top_b, apex]:
				roof_surface.add_vertex(vertex)
		# Flush party walls still close the building shell and collider, but
		# buried ornament/window instances have no visible facade to decorate.
		if i in party_edges:
			continue
		var delta := b - a
		var side := Basis(Vector3.UP, atan2(-delta.z, delta.x) + PI)
		var outward := side.z
		var span := delta.length()
		var mid := (a + b) / 2.0
		var home_door := i == home_door_edge and span >= 1.65
		var has_door := (i in shop_edges and span >= 3.8) or home_door
		if not cfg.is_empty():
			Modules.face(Transform3D(side,mid),span,height,floors,cfg,i in street,has_door,
					i in shop_edges,windows,moldings,metal_parts,cellar_glass,fanlights,arched_bays)
		else:
			for y in [0.3, height / floors, height - 0.14]:
				moldings.append(Transform3D(side.scaled_local(Vector3(span, 0.17, 0.17)),
						mid + Vector3.UP * y + outward * 0.035))
			var bays := floori(span / 2.1)
			if has_door and bays % 2 == 0:
				bays += 1
			for bay in bays:
				var location := a.lerp(b, (bay + 0.5) / bays)
				for floor_index in floors:
					var storefront := floor_index == 0 and i in shop_edges
					if floor_index == 0 and has_door and bay * 2 == bays - 1:
						continue
					var elevation := (floor_index + 0.56) * height / floors
					var scale := Vector3(minf(1.35, span / bays / 1.32), 1.22, 1) if storefront else Vector3.ONE
					windows.append(Transform3D(side.scaled_local(scale), location + Vector3.UP * elevation))
				if i in shop_edges and not (has_door and bay * 2 == bays - 1):
					Geometry.box(building, "ShopLintel", location + Vector3.UP * 2.85 + outward * 0.11,
							Vector3(1.4, 0.28, 0.22), wood).basis = side
		if has_door:
			if not record.has_main_entrance:
				record.has_main_entrance = true
				record.main_entrance = building.to_global(mid + outward * 0.58 + Vector3.UP * 0.04)
				record.entrance_outward = (building.global_basis * outward).normalized()
			Geometry.box(building, "CourtDoor" if home_door else "ShopDoor", mid + Vector3.UP * 1.21 + outward * 0.17,
					Vector3(1.0, 2.42, 0.12), wood).basis = side
	for index in range(1, outline.size() - 1):
		for i in [0, index + 1, index]:
			wall.add_vertex(Vector3(outline[i].x, 0, outline[i].y))
	if not cfg.is_empty():
		RoofSections.build(roof_surface,outline,height,rise,cfg.roof,points)
	for surface in [wall, roof_surface]:
		surface.generate_normals()
	var roof_mat: Material
	if cfg.is_empty():
		Geometry.mesh_part(building, "PolygonMasonry", Vector3.ZERO, wall.commit(), masonry)
		roof_mat = _shell_material(roof_color, Finish.SHEET_METAL)
	else:
		wall.set_material(masonry)
		var shell := wall.commit()
		if back_used:
			back.set_material(courtyard_material)
			back.generate_normals()
			back.commit(shell)
		Geometry.mesh_part(building, "PolygonMasonry", Vector3.ZERO, shell, null)
		roof_mat = Modules.material("roof",id.hash())
		Geometry.batch(building,"CastIronAndRainpipes",unit_box,iron,metal_parts)
		Geometry.batch(building,"BasementLights",unit_box,glass,cellar_glass)
		Geometry.batch(building,"ArchedFanlights",Modules.fanlight_mesh(),glass,fanlights)
	Geometry.mesh_part(building, "HippedRoof", Vector3.ZERO, roof_surface.commit(), roof_mat)
	Geometry.batch(building, "StoneCourses", unit_box, trim, moldings)
	batch_windows(building, windows, arched_bays)
	Geometry.box(building, "Chimney", apex + Vector3.UP * 0.26, Vector3(0.54, 0.84, 0.60), brick_stack)
	var body := StaticBody3D.new()
	body.name = "PolygonMasonryCollision"
	body.collision_mask = 0
	var collider := CollisionShape3D.new()
	var solid := ConvexPolygonShape3D.new()
	solid.points = points
	collider.shape = solid
	body.add_child(collider)
	building.add_child(body)
