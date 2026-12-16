@tool
extends Node3D

const Relief := preload("res://scripts/world/street_relief.gd")
const Animal = preload("res://scripts/npc/district_animal.gd")
const PalaceEast := preload("res://scripts/world/palace_east_quarter.gd")
const EastBank = preload("res://scripts/world/east_bank_quarter.gd")
const Surfaces = preload("res://scripts/world/district_surfaces.gd")
const Interiors = preload("res://scripts/world/district_interiors.gd")
const RouteLinks = preload("res://scripts/world/district_route_links.gd")
const Vegetation = preload("res://scripts/world/district_vegetation.gd")
const MissionManager = preload("res://scripts/systems/mission_manager.gd")
const NevskyStart := preload("res://scripts/world/nevsky_start.gd")
const OPENING_MISSION := preload("res://resources/missions/again_twenty_five.tres")
const CAR_MISSION := preload("res://resources/missions/wonder_on_wheels.tres")
const BARANOV_MISSION := preload("res://resources/missions/the_right_man.tres")
const HORSE_MISSION := preload("res://resources/missions/a_horse_not_a_bicycle.tres")
const DEAL_MISSION := preload("res://resources/missions/a_profitable_deal.tres")
const CHASE_MISSION := preload("res://resources/missions/the_constable_never_sleeps.tres")
const ConstableChase = preload("res://scripts/world/constable_chase.gd")
const HorseDelivery = preload("res://scripts/world/horse_delivery.gd")
const BARANOV := preload("res://scenes/npc/baranov.tscn")
const PAUSE_MENU := preload("res://scenes/ui/pause_menu.tscn")
const HUD := preload("res://scenes/ui/district_hud.tscn")
const Opening = preload("res://scripts/world/new_holland_opening.gd")
const WeaponEffects = preload("res://scripts/combat/weapon_effects.gd")
const PartyWalls = preload("res://scripts/world/party_wall_repairs.gd")
const BuildingRegistry = preload("res://scripts/world/city_building_registry.gd")
const CityRenderChunks = preload("res://scripts/world/city_render_chunks.gd")
const PerformanceOverlay = preload("res://scripts/ui/performance_overlay.gd")
const Preferences = preload("res://scripts/ui/game_preferences.gd")
const ContactEffects = preload("res://scripts/combat/contact_effects.gd")
@export var play_opening := false
@export var resume_campaign := false

const Geometry = preload("res://scripts/world/district_geometry.gd")
const ResidentialCourts = preload("res://scripts/world/residential_court_plan.gd")
const Infill = preload("res://scripts/world/petersburg_infill.gd")
const Courtyards = preload("res://scripts/world/petersburg_courtyards.gd")
const UrbanBlocks = preload("res://scripts/world/petersburg_urban_blocks.gd")
const Bridge = preload("res://scripts/world/arched_bridge.gd")
const WaterDeath = preload("res://scripts/world/water_death_zone.gd")
const Riding = preload("res://scripts/vehicles/district_riding.gd")
const Driving = preload("res://scripts/vehicles/district_driving.gd")
const Traffic = preload("res://scripts/systems/district_traffic.gd")
const Edges = preload("res://scripts/world/district_edges.gd")
const BackgroundCity = preload("res://scripts/world/background_city.gd")
const Reconstruction = preload("res://scripts/world/city_reconstruction.gd")
const Nevsky = preload("res://scripts/world/nevsky_avenue.gd")
const Landmarks = preload("res://scripts/world/petersburg_landmarks.gd")
const StreetDetails = preload("res://scripts/world/street_details.gd")
const Facades = preload("res://scripts/world/district_facades.gd")
const COBBLE := preload("res://materials/cobblestone.gdshader")
const WATER := preload("res://materials/canal_water.gdshader")
const LAMP := preload("res://scenes/world/props/gas_lamp.tscn")
const BENCH := preload("res://scenes/world/props/wooden_bench.tscn")

const LAND_EDGE := 90.0
const WEST_BANK := 48.0
const EAST_BANK := 62.0
const CROSS_STREET := -27.0
const BRIDGE_HALF_WIDTH := 5.0
const SQUARE_BOUNDS := Rect2(7, -56, 32, 23)
const SQUARE_RISE := 0.56

var paving := ShaderMaterial.new()
var turf := Surfaces.make(Color("#747b59"), Surfaces.Finish.LAWN)
var ground := Surfaces.make(Color("#8b867b"), Surfaces.Finish.GRAVEL)
var flagstone := Surfaces.make(Color("#a69d8d"), Surfaces.Finish.PAVEMENT)
var masonry := Geometry.solid_material(Color("#8b857a"))
var coping := Surfaces.make(Color("#b5a899"), Surfaces.Finish.CUT_STONE)
var quay_stone := Surfaces.make(Color("#8b857a"), Surfaces.Finish.QUAY_STONE)
var iron := Geometry.solid_material(Color("#333c38"))
var wood := Geometry.solid_material(Color("#584333"))
var unit_box := BoxMesh.new()


func _ready() -> void:
	var preferences: Preferences
	if not Engine.is_editor_hint():
		if has_meta(&"performance_preferences"):
			preferences = get_meta(&"performance_preferences") as Preferences
		if preferences == null:
			preferences = Preferences.new()
			preferences.load_values()
		# Let the renderer discover the enabled features before attaching procedural meshes.
		preferences.prepare_render_features(get_tree().root)
	paving.shader = COBBLE
	var reconstruction := Reconstruction.new()
	_build_streets()
	_build_frontages()
	if play_opening:
		_place_workshop_signs()
	Landmarks.new().build($Landmarks, paving, flagstone, ground)
	Nevsky.new().build($NevskyProspekt, paving, flagstone)
	Infill.new().build($Infill, paving, flagstone)
	Courtyards.new().build($Infill, paving)
	UrbanBlocks.new().build($Infill, paving, flagstone)
	_build_square()
	_build_canal()
	_place_district_props()
	reconstruction.south($Infill,paving)
	reconstruction.quays($Canal)
	reconstruction.admiralty($Landmarks,paving)
	reconstruction.holland($Landmarks,paving)
	reconstruction.squares($Landmarks,paving)
	BackgroundCity.new().build(self)
	Edges.new().build(self, paving, flagstone)
	EastBank.new().build(self, paving)
	PalaceEast.new().build(self, paving, flagstone)
	ResidentialCourts.new().build(self, paving, flagstone)
	StreetDetails.new().build(self)
	RouteLinks.new().build(self, paving, flagstone)
	preload("res://scripts/world/authentic_street_life.gd").new().build(self)
	if not Engine.is_editor_hint():
		add_child(preload("res://scenes/world/east_birmingham.tscn").instantiate())
		var approach := preload("res://scripts/world/birmenburg_approach.gd").new()
		approach.name = "BirmenburgApproach"
		approach.position = Vector3(201, 0, -27)
		add_child(approach)
		var capital := preload("res://scripts/world/capital1899/capital.gd").new()
		capital.name = "Capital1899"
		add_child(capital)
		var region := preload("res://scripts/world/region_1899.gd").new()
		region.name = "Region1899"
		add_child(region)
		var start := NevskyStart.build(self, $VehicleTrial)
		if not play_opening:
			$PlayerSpawn.global_position = start.global_position
			$DistrictRespawn.walk_heading = start.global_rotation.y
			$PlayerSpawn/Player.respawn_at(start.global_position)
			$DistrictRespawn.face_spawn()
		# Procedural districts and relocated landmarks can queue physics transforms
		# after entering the tree. Resolve them before the one-time shadow queries
		# so the new streets don't bake masonry at the old campaign positions.
		for district: Node3D in [$Landmarks, $EastBirmingham, capital]:
			for body: StaticBody3D in district.find_children("*", "StaticBody3D", true, false):
				if not body is AnimatableBody3D:
					body.force_update_transform()
		$Lighting.index_street_lamps(self)
		var registry := BuildingRegistry.new()
		registry.name = "CityBuildingRegistry"
		add_child(registry)
		registry.configure(self)
		var chunks := CityRenderChunks.new()
		chunks.name = "CityRenderChunks"
		add_child(chunks)
		chunks.configure(self)
		var performance_overlay := PerformanceOverlay.new()
		performance_overlay.name = "PerformanceOverlay"
		add_child(performance_overlay)
		var impacts := ContactEffects.new()
		impacts.name = "ContactEffects"
		var weapon_effects := WeaponEffects.new()
		weapon_effects.name = "WeaponEffects"
		add_child(weapon_effects)
		add_child(impacts)
		var interiors := Interiors.new()
		interiors.name = "DistrictInteriors"
		add_child(interiors)
		interiors.configure(self, $PlayerSpawn/Player)
		_populate_animals()
		var traffic := Traffic.new()
		traffic.name = "DistrictTraffic"
		add_child(traffic)
		traffic.configure($NevskyProspekt/Avenue, $NevskyProspekt/IsaacBypass)
		traffic.start_fleet()
		traffic.start_carriages()
		var driving := Driving.new()
		driving.name = "DistrictDriving"
		add_child(driving)
		var service_yard := $Infill/UrbanBlocks/HollandMotorYard
		driving.configure($PlayerSpawn/Player, $VehicleTrial/BenzVictoria,
				service_yard.get_node("RepairBay"), service_yard.get_node("FuelBay"))
		var riding := Riding.new()
		riding.name = "DistrictRiding"
		add_child(riding)
		riding.configure($PlayerSpawn/Player, $PalaceStables)
		var hud := HUD.instantiate()
		add_child(hud)
		hud.configure($PlayerSpawn/Player, driving, riding, $Lighting)
		add_to_group(&"fps_diagnostics")
		var pause_menu := PAUSE_MENU.instantiate()
		pause_menu.configure(self, $PlayerSpawn/Player, hud.get_node("Layout/Minimap")._plan, preferences)
		add_child(pause_menu)
		var missions := MissionManager.new()
		missions.name = "MissionManager"
		add_child(missions)
		missions.configure(self, $PlayerSpawn/Player, hud, OPENING_MISSION if play_opening else null,
				func() -> Node3D:
					var car := driving.current_vehicle()
					return car if car else riding.mounted_transport(),
				play_opening)
		driving.transport_entered.connect(missions.transport_entered)
		driving.transport_exited.connect(missions.transport_exited)
		riding.transport_entered.connect(missions.transport_entered)
		if play_opening:
			missions.configure_story([CAR_MISSION, BARANOV_MISSION, HORSE_MISSION, DEAL_MISSION, CHASE_MISSION], pause_menu)
			var delivery := HorseDelivery.new()
			delivery.name = "HorseDelivery"
			add_child(delivery)
			delivery.build($PalaceStables)
			missions.objective_changed.connect(delivery.objective_changed)
			var contacts := Geometry.group(self, "StoryContacts")
			var baranov := BARANOV.instantiate() as CharacterBody3D
			baranov.position = Vector3(-25.34, -0.049, 9.5)
			baranov.rotation_degrees.y = 90.0
			contacts.add_child(baranov)
			var chase := ConstableChase.new()
			chase.name = "ConstableChase"
			add_child(chase)
			chase.configure(missions, $PlayerSpawn/Player)
			if resume_campaign:
				if missions.resume_story() == DEAL_MISSION.id:
					$PlayerSpawn.global_position = Vector3(26.4, 0.065, 108.1)
					$PlayerSpawn/Player.respawn_at($PlayerSpawn.global_position)
			else:
				var opening := Opening.new()
				opening.name = "NewHollandOpening"
				add_child(opening)
				opening.finished.connect(missions.start)
				opening.start(self, $PlayerSpawn, $PlayerSpawn/Player, hud, pause_menu)
		if not OS.has_environment("PETERSBURG_BASELINE"):
			var city := preload("res://scripts/city/city_simulation.gd").new()
			city.name = "CitySimulation"
			add_child(city)
			city.add_to_group(&"city_simulation")
			city.configure(self, $PlayerSpawn/Player, hud, driving, riding)
			if play_opening or has_meta(&"city_lab"):
				pause_menu.petersburg_walk = city.walk


func _populate_animals() -> void:
	var animals := Geometry.group(self, "DistrictAnimals")
	var sites := [
		[Vector3(70.5, 0.03, -145.0), true, "#8c6042", "#e7d0ac", 3.4],
		[Vector3(73.5, 0.03, -178.5), false, "#9d704d", "#513623", 4.4],
		[Vector3(68.0, 0.03, -183.5), true, "#626060", "#ded3c6", 2.2],
		[Vector3(-65.0, 0.04, -240.3), false, "#5e4940", "#ceac87", 4.2],
		[Vector3(6.0, 0.03, -230.0), false, "#b29369", "#6a503b", 6.5],
		[Vector3(-38.5, 0.03, 31.7), true, "#af744d", "#efddbe", 1.8],
		[Vector3(32.0, 0.03, 115.0), true, "#514642", "#e0d4c2", 3.8],
		[Vector3(27.0, 0.03, 122.0), false, "#776152", "#d0b596", 4.2],
	]
	for index in sites.size():
		var site: Array = sites[index]
		var animal := Animal.new()
		animal.name = ("Cat" if site[1] else "Dog") + str(index + 1)
		animal.configure(site[0], site[1], Color(site[2]), Color(site[3]), site[4], 510 + index)
		animals.add_child(animal)


func _unhandled_key_input(event: InputEvent) -> void:
	if not Engine.is_editor_hint() and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F3:
		$PauseMenu.set_fps_visible(not $Diagnostics/Fps.visible)
		get_viewport().set_input_as_handled()


func set_show_fps(enabled: bool) -> void:
	$Diagnostics/Fps.visible = enabled
	if enabled:
		$Diagnostics/Fps.text = "FPS  %d" % Engine.get_frames_per_second()


func _process(_delta: float) -> void:
	if not Engine.is_editor_hint() and $Diagnostics/Fps.visible:
		$Diagnostics/Fps.text = "FPS  %d" % Engine.get_frames_per_second()


func _slab(parent: Node3D, label: String, x1: float, x2: float, z1: float, z2: float,
		top: float, depth: float, material: Material, solid := true) -> void:
	if solid and Relief.build(parent, label, Rect2(x1, z1, x2 - x1, z2 - z1), top, material):
		return
	var center := Vector3((x1 + x2) * 0.5, top - depth * 0.5, (z1 + z2) * 0.5)
	Geometry.box(parent, label, center, Vector3(x2 - x1, depth, z2 - z1), material, solid)


func _build_streets() -> void:
	var streets: Node3D = $Streets
	# Reserve the original block and the entire canal in the ground plan.
	_slab(streets, "WestGround", -90, -20, -90, 90, -0.05, 0.8, ground)
	_slab(streets, "NorthGround", -20, 20, -90, -20, -0.05, 0.8, ground)
	_slab(streets, "SouthGround", -20, 20, 20, 90, -0.05, 0.8, ground)
	_slab(streets, "InnerBankGround", 20, WEST_BANK, -90, 90, -0.05, 0.8, ground)
	_slab(streets, "OuterBankGround", EAST_BANK, 90, -90, 90, -0.05, 0.8, ground)
	_slab(streets, "MainSouth", -4, 4, 20, 76, 0, 0.09, paving)
	_slab(streets, "MainToCrossing", -4, 4, -22, -20, 0, 0.09, paving)
	_slab(streets, "CrossStreet", -78.5, WEST_BANK, -32, -22, 0, 0.09, paving)
	_slab(streets, "OuterBankStreet", EAST_BANK, 85, -32, -22, 0, 0.09, paving)
	_slab(streets, "Lane", -32, -26, -22, 25, 0, 0.09, paving)
	_slab(streets, "LaneToMain", -32, -4, 25, 31, 0, 0.09, paving)
	# Leave both ends of the southern cross street clear for turning traffic.
	for span: Vector2 in [Vector2(31, 65), Vector2(71, 76)]:
		_slab(streets, "SouthWalkWest", -7, -4, span.x, span.y, 0.065, 0.16, flagstone)
	for span: Vector2 in [Vector2(21, 64.9), Vector2(71.1, 76)]:
		_slab(streets, "SouthWalkEast", 4, 7, span.x, span.y, 0.065, 0.16, flagstone)
	for x in [-7.0, 4.0]:
		Geometry.graded_surface(streets, "NorthSidewalkRamp", Rect2(x, -22, 3, 2),
				Vector2i.ONE, func(point: Vector2) -> float:
					return lerpf(0.0, 0.121, (point.y + 22.0) * 0.5),
				flagstone)
	var west_crossing_lip := 0.071
	for x in [-7.0, 4.0]:
		var length := 2.92 if x < 0 else 1.0
		var end_height := west_crossing_lip if x < 0 else 0.065
		Geometry.graded_surface(streets, "SouthSidewalkRamp", Rect2(x, 20, 3, length),
				Vector2i.ONE, func(point: Vector2) -> float:
					return lerpf(0.121, end_height, (point.y - 20.0) / length),
				flagstone)
	_slab(streets, "SquareApproach", 7, 39, -33, -32, 0.02, 0.10, flagstone)

	# Leave open junction mouths for the main axis, the western alley and the bridge.
	for walk: Vector4 in [
		Vector4(-76, -60.5, -34, -32), Vector4(-54, -9, -34, -32), Vector4(-76, -60.5, -22, -20),
		Vector4(-54, -32, -22, -20), Vector4(-26, -7, -22, -20),
		Vector4(7, 23, -22, -20), Vector4(29, 40, -22, -20), Vector4(69, 86, -34, -32),
	]:
		_slab(streets, "CrossStreetFlagstones", walk.x, walk.y, walk.z, walk.w, 0.052, 0.14, flagstone)

	var boundary := Geometry.group(streets, "MasonryBoundary")
	Geometry.box(boundary, "BypassQuayWall", Vector3(-91.75, 0.62, -147.65), Vector3(0.52, 1.34, 111.3), masonry, true)
	Geometry.box(boundary, "QuayReturnNorth", Vector3(-90.65, 0.62, -203.26), Vector3(2.7, 1.34, 0.55), masonry, true)
	Geometry.box(boundary, "QuayReturnSouth", Vector3(-90.65, 0.62, -93.8), Vector3(2.7, 1.34, 0.55), masonry, true)
	_slab(streets, "BypassQuayGround", -92.0, -89.98, -203.53, -93.6, -0.05, 1.2, masonry)


func _build_frontages() -> void:
	var buildings: Node3D = $Buildings
	var facades := Facades.new()
	facades.add_building(buildings, "MainStreetSixthHouse", Vector2(11.5, 14), -90, Vector2(10, 8), 3, Facades.Kind.MERCHANT, Color("#e0c3a5"))
	facades.add_building(buildings, "NorthernTenement", Vector2(-16.55, -43.0), 90, Vector2(18.5, 9.1), 4, Facades.Kind.TENEMENT, Color("#c2cdb0"))
	facades.add_building(buildings, "SquareCivicHall", Vector2(25.95, -63.3), 0, Vector2(28.0, 12.6), 3, Facades.Kind.CIVIC, Color("#d9caa6"))
	# Use the actual spring-line of the shared arch; the original shops extended
	# 45 cm into the open throat. Keep the door, storefront and stable ID.
	var frontage_span := 16.1 if PartyWalls.eligible(buildings,Vector2(-30.8,-38.5),0,Vector2(17,9)) else 17.0
	facades.add_building(buildings, "WestCrossStreetShops", Vector2(-30.8, -38.5), 0, Vector2(frontage_span, 9), 2, Facades.Kind.SHOP, Color("#e3c790"))
	facades.add_building(buildings, "WestCrossStreetTenement", Vector2(-47.95, -38.3), 0, Vector2(10.9, 9.6), 4, Facades.Kind.TENEMENT, Color("#c7cbb8"))
	facades.add_building(buildings, "SouthMerchantHouse", Vector2(14, 34.2), -90, Vector2(17.4, 11), 3, Facades.Kind.MERCHANT, Color("#c1cbbb"))
	facades.add_building(buildings, "SouthTenement", Vector2(-13, 41.15), 90, Vector2(17.3, 10), 4, Facades.Kind.TENEMENT, Color("#dbc098"))
	facades.add_building(buildings, "InnerQuayWarehouse", Vector2(35.35, -12.1), 90, Vector2(13.4, 9.3), 2, Facades.Kind.WAREHOUSE, Color("#aa8976"))
	facades.add_building(buildings, "OuterQuayWarehouse", Vector2(76.75, -11.15), -90, Vector2(17.9, 10.1), 2, Facades.Kind.WAREHOUSE, Color("#b39a7f"))


func _place_workshop_signs() -> void:
	var frontage: Label3D = $Buildings/WestCrossStreetShops/HandPaintedSign
	frontage.text = "МЕХАНИЧЕСКАЯ  МАСТЕРСКАЯ"
	var signboard := Geometry.group($Buildings, "SouthWorkshopSign", Vector3(-7.79, 2.6, 47.1))
	signboard.rotation_degrees.y = 90.0
	Geometry.box(signboard, "Board", Vector3.ZERO, Vector3(2.8, 0.4, 0.1), wood)
	var lettering := Label3D.new()
	lettering.text = "РЕМОНТЪ ЭКИПАЖЕЙ"
	lettering.position.z = 0.06
	lettering.font_size = 35
	lettering.pixel_size = 0.004
	lettering.outline_size = 0
	lettering.modulate = Color("#eed7a0")
	signboard.add_child(lettering)


func _build_square() -> void:
	var square: Node3D = $Square
	var rise := SQUARE_RISE
	Geometry.graded_surface(square, "PavedSquare", SQUARE_BOUNDS, Vector2i(64, 46), _square_height, paving)
	for center: Vector3 in [Vector3(13, rise, -50.5), Vector3(33, rise, -50.5),
			Vector3(13, rise, -38.5), Vector3(33, rise, -38.5)]:
		Geometry.box(square, "TreeBed", center + Vector3.UP * 0.11, Vector3(4, 0.18, 3.5), coping)
		Geometry.box(square, "Planting", center + Vector3.UP * 0.19, Vector3(3.75, 0.10, 3.25), turf)
		Vegetation.tree(square, center + Vector3.UP * 0.24, 5.3, Vector3(0.43, 2.9, 0.43))
		for x in [-1.12, 1.12]:
			Vegetation.shrub(square, center + Vector3(x, 0.24, 0.80), 0.62)
	Geometry.box(square, "MonumentBase", Vector3(23, 0.19 + rise, -44.5), Vector3(3.3, 0.36, 3.3), coping, true)
	Geometry.box(square, "MonumentPlinth", Vector3(23, 0.96 + rise, -44.5), Vector3(1.84, 1.32, 1.84), masonry, true)
	Geometry.box(square, "MonumentCrown", Vector3(23, 1.68 + rise, -44.5), Vector3(2.02, 0.21, 2.02), coping)
	var obelisk := CylinderMesh.new()
	obelisk.top_radius = 0.13
	obelisk.bottom_radius = 0.63
	obelisk.height = 2.25
	obelisk.radial_segments = 4
	Geometry.mesh_part(square, "StoneObelisk", Vector3(23, 2.9 + rise, -44.5), obelisk, masonry).rotation_degrees.y = 45


func _square_height(point: Vector2) -> float:
	var edge := SQUARE_BOUNDS.size * 0.5 - (point - SQUARE_BOUNDS.get_center()).abs()
	return 0.02 + SQUARE_RISE * smoothstep(0.0, 3.5, minf(edge.x, edge.y))


func _build_canal() -> void:
	var canal: Node3D = $Canal
	var water_material := ShaderMaterial.new()
	water_material.shader = WATER
	var water_plane := PlaneMesh.new()
	water_plane.size = Vector2(EAST_BANK - WEST_BANK, LAND_EDGE * 2)
	Geometry.mesh_part(canal, "Water", Vector3((WEST_BANK + EAST_BANK) * 0.5, -2.35, 0), water_plane, water_material).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	WaterDeath.add_at_surface(canal, Vector3((WEST_BANK + EAST_BANK) * 0.5, -2.35, 0), water_plane.size)

	var north := CROSS_STREET - BRIDGE_HALF_WIDTH
	var south := CROSS_STREET + BRIDGE_HALF_WIDTH
	for bank_position: Vector2 in [Vector2(42, WEST_BANK), Vector2(EAST_BANK, 69)]:
		_slab(canal, "NorthQuay", bank_position.x, bank_position.y, -90, north, 0.02, 0.18, flagstone)
		_slab(canal, "SouthQuay", bank_position.x, bank_position.y, south, 90, 0.02, 0.18, flagstone)
	for x in [WEST_BANK, EAST_BANK]:
		var wall_x: float = x - 0.26 if x == WEST_BANK else x + 0.26
		Geometry.box(canal, "GraniteEmbankment", Vector3(wall_x, -1.48, 0), Vector3(0.52, 3.0, 180), quay_stone)
		_quay_railing(canal, x, -90, north)
		var existing_landing: float = 61.0 if x == WEST_BANK else 32.0
		var openings: Array[Vector2] = [
			Vector2(existing_landing, existing_landing + 1.2),
			Vector2(RouteLinks.FOOTBRIDGE_Z - RouteLinks.FOOTBRIDGE_HALF_WIDTH,
					RouteLinks.FOOTBRIDGE_Z + RouteLinks.FOOTBRIDGE_HALF_WIDTH),
			Vector2(RouteLinks.SOUTH_BRIDGE_Z - RouteLinks.SOUTH_BRIDGE_HALF_WIDTH,
					RouteLinks.SOUTH_BRIDGE_Z + RouteLinks.SOUTH_BRIDGE_HALF_WIDTH),
		]
		openings.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
		var start := south
		for gap in openings:
			_quay_railing(canal, x, start, gap.x)
			start = gap.y
		_quay_railing(canal, x, start, 90)

	Bridge.build(canal, WEST_BANK, EAST_BANK, north, south, paving, quay_stone, coping)
	Geometry.box(canal, "CanalEndWall", Vector3(55, -0.68, -90.1), Vector3(14, 3.5, 0.48), masonry, true)
	# The canal terminates where the northern extension begins.
	Geometry.box(canal, "CanalEndCoping", Vector3(55, 1.085, -90.1), Vector3(14.05, 0.18, 0.57), coping)


func _quay_railing(parent: Node3D, x: float, start: float, end: float) -> void:
	var rail := Geometry.group(parent, "QuayGuard")
	var center := (start + end) * 0.5
	var span := end - start
	Geometry.box(rail, "GraniteCurb", Vector3(x, 0.12, center), Vector3(0.38, 0.24, span), coping)
	for y: float in [0.54, 1.09]:
		Geometry.box(rail, "IronRail", Vector3(x, y, center), Vector3(0.08, 0.09, span), iron)
	var posts: Array[Transform3D] = []
	var bars: Array[Transform3D] = []
	var count := ceili(span / 2.2)
	for index in count + 1:
		var z := lerpf(start + 0.09, end - 0.09, float(index) / count)
		posts.append(Geometry.box_transform(Vector3(x, 0.65, z), Vector3(0.14, 0.93, 0.14)))
		posts.append(Geometry.box_transform(Vector3(x, 1.15, z), Vector3(0.20, 0.08, 0.20)))
		if index == count:
			continue
		var next := lerpf(start + 0.09, end - 0.09, float(index + 1) / count)
		for bar in range(1, 7):
			var bar_z := lerpf(z, next, bar / 7.0)
			bars.append(Geometry.box_transform(Vector3(x, 0.81, bar_z), Vector3(0.032, 0.57, 0.035)))
	Geometry.batch(rail, "IronBalusters", unit_box, iron, bars)
	Geometry.batch(rail, "IronPosts", unit_box, iron, posts)
	Geometry.collider(rail, "ContinuousGuard", Vector3(x, 0.57, center), Vector3(0.32, 1.14, span))


func _place_district_props() -> void:
	var props: Node3D = $Props
	for point: Vector2 in [Vector2(9, -54), Vector2(37, -54), Vector2(9, -35), Vector2(37, -35)]:
		_place_prop(props, LAMP, Vector3(point.x, _square_height(point), point.y), 0)
	for point: Vector3 in [
		Vector3(46, 0.02, -34), Vector3(46, 0.02, -20), Vector3(64, 0.02, -34), Vector3(64, 0.02, -20),
		Vector3(6, 0.065, 38), Vector3(-6, 0.065, 62),
		Vector3(-33.1, 0.052, -20.85), Vector3(-33, 0.044, 15)
	]:
		_place_prop(props, LAMP, point, 0)
	for point: Vector2 in [
		Vector2(16, -52), Vector2(30, -52), Vector2(17, -37), Vector2(29, -37)
	]:
		_place_prop(props, BENCH, Vector3(point.x, _square_height(point), point.y), 0 if point.y < -45 else 180)


func _place_prop(parent: Node3D, scene: PackedScene, center: Vector3, yaw: float) -> void:
	var prop: Node3D = scene.instantiate()
	prop.position = center
	prop.rotation_degrees.y = yaw
	parent.add_child(prop, true)
