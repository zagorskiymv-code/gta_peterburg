extends Node3D

const Citizen = preload("res://scripts/npc/citizen_npc.gd")
const CivicRoom = preload("res://scripts/world/civic_room.gd")
const BuildingRecord = preload("res://scripts/world/city_building_record.gd")

const GameAudio = preload("res://scripts/audio/audio_manager.gd")

const G = preload("res://scripts/world/district_geometry.gd")
const Surfaces = preload("res://scripts/world/district_surfaces.gd")
const Finish = Surfaces.Finish
const Lighting = preload("res://scripts/world/interior_lighting.gd")
const PARQUET := preload("res://materials/interior_parquet.gdshader")
const TEXTILE := preload("res://materials/interior_textile.gdshader")
const Basement = preload("res://scripts/world/palace_basement.gd")
const Armory = preload("res://scripts/world/basement_armory.gd")
const SingerSleep = preload("res://scripts/world/singer_sleep.gd")
const Cathedral = preload("res://scripts/world/landmarks/isaac_interior.gd")
const Period = preload("res://scripts/ui/period_theme.gd")
const INTERACTION_RADIUS := 2.1
const ROOM_HEIGHT := 1800.0

var _player: CharacterBody3D
var _camera: Camera3D
var _original_environment: Environment
var _environments: Dictionary[Node3D, Environment] = {}
class Portal:
	var marker: Node3D
	var prompt: Label3D
	var inside: bool
	var destination: int

var _portals: Array[Portal] = []
# Each static address is indexed in every nearby cell, preserving insertion
# order for equal distances. The final interaction test remains full 3D.
const PORTAL_CELL := INTERACTION_RADIUS * 2.0
var _portal_grid: Dictionary[Vector3i, Array] = {}
var _portal_frame := Transform3D.IDENTITY
var _inside := false
var _current_room: Node3D
var _basement: Node3D
var _singer_room: Node3D
var _singer_sleep: SingerSleep
var _armory: Armory
var _avatar_hidden_by_camera := false
var _nearby: Portal
var _station_door: Portal
var _venues: Dictionary[int, Portal] = {}
var _visit_ground := PhysicsRayQueryParameters3D.new()
var _visit_clearance := PhysicsShapeQueryParameters3D.new()
var _civic_builder: CivicRoom
var _wood := Surfaces.make(Color("#604330"), Finish.WOOD)
var _gold := G.solid_material(Color("#bd9750"))
var _cream := Surfaces.make(Color("#d8cbb1"), Finish.CUT_STONE)
var _lamp_glass := G.solid_material(Color("#ffe0a4"))
var _fittings := G.solid_material(Color("#292c2a"))


func configure(world: Node3D, player: CharacterBody3D, cathedral_only := false) -> void:
	_player = player
	_camera = player.get_game_camera()
	_original_environment = _camera.environment
	_gold.metallic = 0.64
	_gold.roughness = 0.39
	_fittings.metallic = 0.35
	_fittings.roughness = 0.32
	_lamp_glass.emission_enabled = true
	_lamp_glass.emission = Color("#ffcf82")
	_lamp_glass.emission_energy_multiplier = 1.15

	if cathedral_only:
		_add_cathedral(world)
	else:
		_add_district(world, player)
	for room in _environments:
		_set_room_active(room, false)
	_index_portals()
	set_process(false) # Only the basement needs stair-camera clearance.
	_player.died.connect(_on_player_died)


func _add_cathedral(world: Node3D) -> void:
	var cathedral: Node3D = world.get_node("Landmarks/SaintIsaacsCathedral")
	var nave := G.group(self, "SaintIsaacsInterior", cathedral.global_position + Vector3.UP * (ROOM_HEIGHT + 48.0))
	nave.set_meta(&"location", "Исаакиевский собор")
	_environments[nave] = Lighting.environment(Color("#cfd4e0"), 0.31, 1.28)
	nave.set_meta(&"allows_high_view", true)
	nave.rotation_degrees.y = -90.0
	Cathedral.new().build(nave)
	_audio_zone(nave, Vector3(57, 34, 37), 0.44, &"Cathedral")
	_link(cathedral, Vector3(0, 1.03, 25.75), 0.0, "F — войти в Исаакиевский собор", false,
			nave, Vector3(25.2, 0.08, 0), -90.0, "F — выйти из собора")


func _add_district(world: Node3D, player: CharacterBody3D) -> void:
	var singer: Node3D = world.get_node("Landmarks/SingerHouse")
	var palace: Node3D = world.get_node("Landmarks/WinterPalace")
	_singer_room = _add_room(singer, "Магазин швейных машин", Vector3(-7.9, 0.18, -1.392), -90.0, false)
	_singer_sleep = SingerSleep.new()
	_singer_sleep.name = "SingerBed"
	_singer_sleep.position = Vector3(2.98, 0, -4.55)
	_singer_room.add_child(_singer_sleep)
	_singer_sleep.configure(player, world.get_node("Lighting"))
	var gallery := _add_room(palace, "Зимний дворец", Vector3(0, 0.16, 13.95), 0.0, true)
	var basement := G.group(self, "PalaceBasement", palace.global_position + Vector3.UP * (ROOM_HEIGHT - 32.0))
	_basement = basement
	basement.set_meta(&"location", "Подвал Зимнего дворца")
	_environments[basement] = Lighting.environment(Color("#c7ae9b"), 0.22, 0.53)
	var cellar_builder := Basement.new()
	cellar_builder.build(basement)
	_audio_zone(basement, Vector3(27, 8, 27), 0.16, &"Cellar")
	_armory = Armory.new()
	_armory.name = "Armory"
	basement.add_child(_armory)
	_armory.configure(player)
	cellar_builder.gallery_door(gallery)
	_link(gallery, Vector3(4.75, 0.08, -3.1), -90.0, "F — спуститься в подвал", true,
			basement, Vector3(0, 1.48, 11.6), 180.0, "F — вернуться в галерею")

	_add_cathedral(world)
	var draper: Node3D = world.get_node("Infill/UrbanBlocks/MainStreetWesternBlock/NevskyDraper")
	_add_draper(draper)
	var blocks := world.get_node("Infill/UrbanBlocks")
	_add_civic_room(blocks.get_node("MainStreetWesternBlock/CrossingCorner"),
			&"Tavern", "Трактир у перекрёстка", CivicRoom.Kind.TAVERN)
	_add_civic_room(blocks.get_node("MainStreetWesternBlock/NevskyHaberdasher"),
			&"Haberdashery", "Галантерейная лавка", CivicRoom.Kind.SHOP)
	_add_civic_room(blocks.get_node("WesternResidentialBlock/WestStreetTenement"),
			&"Tenement", "Квартира в доходном доме", CivicRoom.Kind.HOME)
	var court_tavern := _add_civic_room(blocks.get_node("WesternResidentialBlock/WestStreetMerchantReturn"),
			&"CourtTavern", "Трактир у двора", CivicRoom.Kind.TAVERN)
	_add_civic_room(blocks.get_node("WesternResidentialBlock/SouthWestReturn"),
			&"CourtApartment", "Квартира со стороны двора", CivicRoom.Kind.HOME)
	_station_door = _add_civic_room(blocks.get_node("MainStreetWesternBlock/SouthCourtFront"),
			&"PoliceStation", "Полицейский участок", CivicRoom.Kind.STATION)
	_street_sign(_station_door, "ПОЛИЦЕЙСКІЙ УЧАСТОКЪ")
	_street_sign(_venues[CivicRoom.Kind.TAVERN], "ТРАКТИРЪ")
	_street_sign(court_tavern, "ТРАКТИРЪ У ДВОРА")
	_street_sign(_venues[CivicRoom.Kind.SHOP], "ГАЛАНТЕРЕЙНАЯ ЛАВКА")


func _add_room(building: Node3D, title: String, entry: Vector3, yaw: float, palace: bool) -> Node3D:
	var room := G.group(self, "PalaceGallery" if palace else "SingerShowroom")
	room.global_position = building.global_position + Vector3.UP * ROOM_HEIGHT
	room.set_meta(&"location", "Парадная галерея" if palace else title)
	_environments[room] = Lighting.environment(Color("#ebd2b0"), 0.43, 0.58) if palace \
			else Lighting.environment(Color("#c4d2cc"), 0.41, 0.48)
	_build_room(room, palace)
	_audio_zone(room, Vector3(24 if palace else 14, 8, 12), 0.26 if palace else 0.12, &"Gallery" if palace else &"Showroom")
	_link(building, entry, yaw, "F — войти · " + title, false,
			room, Vector3(0, 0.08, 4.65), 180.0, "F — выйти на улицу")
	return room


func _add_draper(building: Node3D) -> void:
	var record := building.get_meta(&"city_building") as BuildingRecord
	var room := G.group(self, "DraperShop", building.global_position + Vector3.UP * ROOM_HEIGHT)
	room.set_meta(&"location", "Мануфактурная лавка")
	_environments[room] = Lighting.environment(Color("#dfc5a5"), 0.40, 0.52)
	_build_room(room, false, true)
	_audio_zone(room, Vector3(10, 5, 12), 0.12, &"Showroom")
	_link(building, building.to_local(record.main_entrance), 0, "F — войти · Мануфактурная лавка", false,
			room, Vector3(0, 0.08, 4.65), 180.0, "F — выйти на улицу")


func _add_civic_room(building: Node3D, id: StringName, title: String, kind: CivicRoom.Kind) -> Portal:
	var record := building.get_meta(&"city_building") as BuildingRecord
	assert(record.has_main_entrance)
	var room := G.group(self, String(id), building.global_position + Vector3.UP * (ROOM_HEIGHT + 22.0))
	room.set_meta(&"location", title)
	room.set_meta(&"civic_kind", kind)
	_environments[room] = Lighting.environment(Color("#c5ae96"), 0.42, 0.58)
	var index := _portals.size()
	_link(building, building.to_local(record.main_entrance), 0.0, "F — войти · " + title, false,
			room, Vector3(0, 0.08, 3.95), 180.0, "F — выйти на улицу")
	var door := _portals[index]
	if not _venues.has(kind):
		_venues[kind] = door
	return door


func _street_sign(door: Portal, title: String) -> void:
	var sign := Label3D.new()
	sign.name = "StreetSign"
	sign.text = title
	sign.font_size = 30
	sign.pixel_size = 0.0065
	sign.modulate = Color("#ead6a1")
	sign.outline_size = 7
	sign.outline_modulate = Color("#3d2c22")
	sign.position = Vector3(0, 2.63, -0.02)
	sign.visibility_range_end = 29.0
	door.marker.add_child(sign)


func venue_door(kind: int) -> Portal:
	return _venues.get(kind)


func _venue_room(door: Portal) -> Node3D:
	return _portals[door.destination].marker.get_parent()


func is_venue_open(door: Portal) -> bool:
	return _current_room == _venue_room(door)


func begin_visit(door: Portal, guest: Citizen) -> void:
	var room := _venue_room(door)
	var position := room.to_global(Vector3(-0.74, 0.07, -1.32))
	guest.global_position = position
	guest.velocity = Vector3.ZERO
	guest.set_city_pursuit(position)
	guest.reset_physics_interpolation()
	guest.visible = is_venue_open(door)
	guest.process_mode = Node.PROCESS_MODE_INHERIT if guest.visible else Node.PROCESS_MODE_DISABLED


func end_visit(door: Portal, guest: Citizen) -> bool:
	const OFFSETS := [Vector3(0, 0, 0.95), Vector3(-0.78, 0, 1.10), Vector3(0.78, 0, 1.10)]
	var space := guest.get_world_3d().direct_space_state
	var capsule := guest.get_node("CollisionShape3D") as CollisionShape3D
	_visit_clearance.shape = capsule.shape
	_visit_clearance.collision_mask = 15
	_visit_clearance.exclude = [guest.get_rid()]
	_visit_ground.exclude = _visit_clearance.exclude
	_visit_ground.collision_mask = 1
	for offset: Vector3 in OFFSETS:
		var landing := door.marker.to_global(offset)
		_visit_ground.from = landing + Vector3.UP * 0.35
		_visit_ground.to = landing - Vector3.UP * 0.4
		var ground := space.intersect_ray(_visit_ground)
		if ground.is_empty() or ground.normal.y < 0.83:
			continue
		var at: Vector3 = ground.position + Vector3.UP * 0.055
		_visit_clearance.transform.origin = at + capsule.position
		if not space.intersect_shape(_visit_clearance, 1).is_empty():
			continue
		guest.global_position = at
		guest.velocity = Vector3.ZERO
		guest.visible = true
		guest.process_mode = Node.PROCESS_MODE_INHERIT
		guest.reset_physics_interpolation()
		return true
	return false


func station_entrance() -> Vector3:
	return _station_door.marker.global_position


func at_station() -> bool:
	return _current_room == _portals[_station_door.destination].marker.get_parent()


func civic_kind() -> int:
	return int(_current_room.get_meta(&"civic_kind", -1)) if _current_room else -1


func _link(from: Node3D, entry: Vector3, from_yaw: float, from_text: String, from_inside: bool,
		to: Node3D, exit: Vector3, to_yaw: float, to_text: String) -> void:
	var a := _portal(from, entry, from_yaw, from_text, from_inside)
	var b := _portal(to, exit, to_yaw, to_text, true)
	a.destination = _portals.size() - 1
	b.destination = _portals.size() - 2


func _portal(parent: Node3D, at: Vector3, yaw: float, title: String, inside: bool) -> Portal:
	var portal := Portal.new()
	portal.marker = G.group(parent, "InteriorDoor", at)
	portal.marker.rotation_degrees.y = yaw
	portal.prompt = _prompt(portal.marker, title)
	portal.inside = inside
	_portals.append(portal)
	return portal


func _index_portals() -> void:
	_portal_grid.clear()
	_portal_frame = global_transform
	for door in _portals:
		var p := door.marker.global_position
		# Cover cells straddling a boundary even with single-precision positions.
		var radius := INTERACTION_RADIUS + 0.001
		for x in range(floori((p.x - radius) / PORTAL_CELL), floori((p.x + radius) / PORTAL_CELL) + 1):
			for z in range(floori((p.z - radius) / PORTAL_CELL), floori((p.z + radius) / PORTAL_CELL) + 1):
				var cell := Vector3i(x, int(door.inside), z)
				if not _portal_grid.has(cell):
					_portal_grid[cell] = []
				_portal_grid[cell].append(door)


func _prompt(parent: Node3D, message: String) -> Label3D:
	var prompt := Label3D.new()
	prompt.text = message
	prompt.position.y = 2.35
	prompt.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	prompt.modulate = Color("#f8e6bf")
	prompt.font_size = 44
	prompt.outline_size = 10
	prompt.pixel_size = 0.0045
	prompt.hide()
	parent.add_child(prompt)
	return prompt


func _process(_delta: float) -> void:
	var local := _basement.to_local(_player.global_position)
	var rear: float = _player.camera_pivot.global_basis.z.dot(_basement.global_basis.z)
	# The decorative cellar door is in front of the collision wall used by the spring arm.
	var landing := local.y > 0.71 and local.z > 10.5 and absf(local.x) < 1.65
	var clearance := maxf(0.45, (12.28 - local.z) / rear) if landing and rear > 0.3 else INF
	_apply_stair_camera(clearance)


func _apply_stair_camera(clearance: float) -> void:
	if not is_instance_valid(_player):
		return
	_player.set_interior_camera_clearance(clearance)
	var hide_avatar := clearance < 1.45 and _camera.is_current()
	if hide_avatar != _avatar_hidden_by_camera:
		_avatar_hidden_by_camera = hide_avatar
		_player.character_visual.visible = not hide_avatar


func _physics_process(_delta: float) -> void:
	if _singer_sleep and _current_room == _singer_room:
		_singer_sleep.refresh_prompt(true)
	var nearest: Portal
	if _can_enter():
		if global_transform != _portal_frame:
			_index_portals()
		var p := _player.global_position
		var cell := Vector3i(floori(p.x / PORTAL_CELL), int(_inside), floori(p.z / PORTAL_CELL))
		if _portal_grid.has(cell):
			var closest := INTERACTION_RADIUS * INTERACTION_RADIUS
			for portal: Portal in _portal_grid[cell]:
				var distance := p.distance_squared_to(portal.marker.global_position)
				if distance < closest:
					nearest = portal
					closest = distance
	if nearest == _nearby:
		return
	if _nearby:
		_nearby.prompt.hide()
	_nearby = nearest
	if _nearby:
		_nearby.prompt.show()

func _can_enter() -> bool:
	return not _player.is_dead and _player.is_physics_processing() and _camera.is_current()


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo or event.physical_keycode != KEY_F:
		return
	if not _can_enter():
		return
	if _nearby == null or _player.global_position.distance_to(_nearby.marker.global_position) > INTERACTION_RADIUS:
		if _singer_sleep and _current_room == _singer_room and _singer_sleep.try_sleep():
			get_viewport().set_input_as_handled()
		return
	_use_portal(_nearby)
	get_viewport().set_input_as_handled()


func _use_portal(door: Portal) -> void:
	var target := _portals[door.destination]
	if not _inside and target.inside:
		_player.interior_entrance = door.marker.global_position
	var room := target.marker.get_parent()
	_player.interior_location = room.get_meta(&"location", "") if target.inside else ""
	if target.inside and room.get_meta(&"allows_high_view", false):
		_player.set_camera_pitch_limit(76.0)
	else:
		_player.set_camera_pitch_limit()
	door.prompt.hide()
	_nearby = null
	_set_inside(room if target.inside else null)
	var facing := target.marker.global_basis.z
	var destination := target.marker.global_position
	if target.inside:
		destination += facing * 0.6
	_player.respawn_at(destination)
	GameAudio.instance.play_event(&"creak", self, target.marker.global_position + Vector3.UP * 0.9, -5.0)
	_player.camera_yaw = atan2(-facing.x, -facing.z)
	_player._update_camera_pivot()


func _on_player_died(_reason: StringName) -> void:
	_player.interior_location = ""
	_player.set_camera_pitch_limit()
	_set_inside(null)


func _set_inside(room: Node3D) -> void:
	if room == _current_room:
		return
	var was_inside := _inside
	if room:
		_set_room_active(room, true)
	if _current_room:
		_set_room_active(_current_room, false)
	if _singer_sleep and _current_room == _singer_room:
		_singer_sleep.refresh_prompt(false)
	_current_room = room
	if _armory:
		set_process(room == _basement)
		_armory.set_active(room == _basement)
	_inside = room != null
	if room != _basement:
		_apply_stair_camera(INF)
	_camera.environment = _environments[room] if _inside else _original_environment
	if _inside:
		if not was_inside:
			_camera.add_to_group(&"interior_camera")
		_camera.set_meta(&"audio_room", room.get_meta(&"audio_room", &"Room"))
		GameAudio.instance.set_room(room.get_meta(&"audio_room", &"Room"))
	else:
		_camera.remove_from_group(&"interior_camera")
		GameAudio.instance.set_room(&"Street")


func _set_room_active(room: Node3D, active: bool) -> void:
	if active and room.has_meta(&"civic_kind") and not room.has_meta(&"furnished"):
		if not _civic_builder:
			_civic_builder = CivicRoom.new()
		_civic_builder.build(room, room.get_meta(&"civic_kind"), room.get_meta(&"location"))
		_audio_zone(room, Vector3(8, 3.25, 10), 0.12, &"Showroom")
		room.set_meta(&"furnished", true)
	room.visible = active
	room.process_mode = Node.PROCESS_MODE_INHERIT if active else Node.PROCESS_MODE_DISABLED


func _audio_zone(room: Node3D, dimensions: Vector3, wet: float, profile: StringName) -> void:
	room.set_meta(&"audio_room", profile)
	GameAudio.Zone.mount(room, Vector3.UP * (dimensions.y * 0.5 - 1.0), dimensions, wet)


func _build_room(room: Node3D, palace: bool, draper := false) -> void:
	var width := 13.0 if palace else 10.0
	var height := 5.3 if palace else 4.1
	var wool := _fabric(Color("#6d2935") if palace else Color("#37584f"), Color("#c29f62"), false)
	var runner := _fabric(Color("#762b3a") if palace else Color("#2d5147"), Color("#c49d57"), true)
	var walls := Surfaces.make(Color("#d6bf94") if palace else Color("#85978b"), Finish.PLASTER)
	walls.set_shader_parameter(&"plaster_weathering", 0.21)
	var wainscot := Surfaces.make(Color("#c1ab84") if palace else Color("#49382c"),
			Finish.CUT_STONE if palace else Finish.WOOD)
	var floor_wood := ShaderMaterial.new()
	floor_wood.shader = PARQUET
	floor_wood.set_shader_parameter(&"room_size", Vector2(width, 12.0))
	floor_wood.set_shader_parameter(&"oak", Color("#a07649") if palace else Color("#987449"))
	floor_wood.set_shader_parameter(&"inlay", palace)
	G.box(room, "Parquet", Vector3(0, -0.15, 0), Vector3(width, 0.3, 12.0), floor_wood, true)
	G.box(room, "Ceiling", Vector3(0, height, 0), Vector3(width, 0.24, 12.0), _cream, true)
	_ceiling_trim(room, width, height, palace)
	for side in [-1, 1]:
		var edge: float = side * width * 0.5
		G.box(room, "SideWall", Vector3(edge, height * 0.5, 0), Vector3(0.25, height, 12), walls, true)
		G.box(room, "EndWall", Vector3(0, height * 0.5, side * 6), Vector3(width, height, 0.25), walls, true)
		G.box(room, "WainscotSide", Vector3(edge - side * 0.143, 0.55, 0), Vector3(0.07, 1.10, 11.8), wainscot)
		G.box(room, "WainscotEnd", Vector3(0, 0.55, side * 5.84), Vector3(width - 0.11, 1.1, 0.073), wainscot)
		for y in [0.2, 1.14]:
			var rail_finish := _cream if palace else _wood
			G.box(room, "SideMoulding", Vector3(edge - side * 0.15, y, 0), Vector3(0.13, 0.13, 11.8), rail_finish)
			G.box(room, "EndMoulding", Vector3(0, y, side * 5.85), Vector3(width - 0.1, 0.13, 0.13), rail_finish)
		for z in [-3.9, 0.0, 3.9]:
			if palace:
				_gallery_panel(room, Vector3(edge, 0, z), side, wool)
			elif draper:
				_cloth_shelves(room, Vector3(edge - side * 0.53, 0, z), side)
			else:
				_singer_display(room, Vector3(edge, 0, z), side, wool)

	G.box(room, "Runner", Vector3(0, 0.012, -0.45), Vector3(2.5, 0.025, 9.0), runner)
	for x in [-1.17, 1.17]:
		G.box(room, "RunnerBorder", Vector3(x, 0.028, -0.45), Vector3(0.045, 0.006, 8.86), _gold)
	G.box(room, "ExitFrame", Vector3(0, 1.44, 5.79), Vector3(2.02, 2.88, 0.15), _gold)
	G.box(room, "ExitDoors", Vector3(0, 1.36, 5.68), Vector3(1.76, 2.72, 0.13), _wood)
	for x in [-0.46, 0.46]:
		G.box(room, "DoorPanel", Vector3(x, 1.65, 5.59), Vector3(0.57, 1.64, 0.06), walls)
	for x in [-0.11, 0.11]:
		G.box(room, "Handle", Vector3(x, 1.12, 5.53), Vector3(0.06, 0.19, 0.08), _gold)
	for z in [-3.4, 0.0, 3.4]:
		_ceiling_lamp(room, Vector3(0, height, z), palace)
	var store_title := "Мануфактурная лавка" if draper else "Швейныя машины"
	_nameplate(room, "Парадная галерея" if palace else store_title, wool, walls)
	if palace:
		for x in [-3.0, 3.0]:
			G.box(room, "SetteeBase", Vector3(x, 0.22, -4.95), Vector3(2.5, 0.44, 0.72), _wood, true)
			G.box(room, "VelvetSeat", Vector3(x, 0.48, -4.95), Vector3(2.4, 0.16, 0.68), wool)
			G.box(room, "VelvetBack", Vector3(x, 0.78, -5.27), Vector3(2.4, 0.58, 0.16), wool)
			for offset in [-1.12, 1.12]:
				G.box(room, "SetteeArm", Vector3(x + offset, 0.63, -4.95), Vector3(0.16, 0.17, 0.65), _gold)
				G.box(room, "SetteeFoot", Vector3(x + offset, 0.12, -4.70), Vector3(0.13, 0.23, 0.15), _gold)
			_sconce(room, Vector3(x, 2.15, -5.75))
	else:
		G.box(room, "SalesCounter", Vector3(0, 0.55, -4.6), Vector3(3.2, 1.1, 0.86), _wood, true)
		G.box(room, "CounterTop", Vector3(0, 1.12, -4.6), Vector3(3.35, 0.12, 1.0), _wood)
		for x in [-1.04, 0.0, 1.04]:
			G.box(room, "CounterField", Vector3(x, 0.55, -4.155), Vector3(0.78, 0.70, 0.06), wainscot)
		for x in [-0.75, -0.28, 0.74]:
			var brochure := G.box(room, "PaperCatalogue", Vector3(x, 1.202, -4.37), Vector3(0.23, 0.043, 0.30), _cream)
			brochure.rotation.y = x * 0.22


func _cloth_shelves(room: Node3D, at: Vector3, direction: int) -> void:
	var casework := G.group(room, "DraperyShelves", at)
	casework.rotation.y = -direction * PI * 0.5
	G.collider(casework, "ShelfCollision", Vector3.UP * 1.05, Vector3(1.96, 2.10, 0.55))
	for edge in [-0.98, 0.98]:
		G.box(casework, "OakUpright", Vector3(edge, 1.05, 0), Vector3(0.09, 2.10, 0.51), _wood)
	for index in 4:
		G.box(casework, "Shelf", Vector3(0, 0.25 + 0.46 * index, 0), Vector3(1.92, 0.08, 0.51), _wood)
	var bolts := CylinderMesh.new()
	bolts.radial_segments = 12
	bolts.top_radius = 0.108
	bolts.bottom_radius = 0.108
	bolts.height = 0.41
	var shades := [Color("#8b5244"), Color("#4c5968"), Color("#555e42"), Color("#a9906c")]
	for index in shades.size():
		var positions: Array[Transform3D] = []
		for level in 4:
			for slot in 2:
				var x := -0.84 + ((index * 2 + slot + level * 3) % 8) * 0.24
				positions.append(Transform3D(Basis(Vector3.RIGHT, PI / 2.0),
						Vector3(x, 0.40 + level * 0.46, 0.012)))
		G.batch(casework, "ClothBolts", bolts, G.solid_material(shades[index]), positions)


func _fabric(tint: Color, ornament: Color, runner: bool) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = TEXTILE
	material.set_shader_parameter(&"fabric", tint)
	material.set_shader_parameter(&"pattern", ornament)
	material.set_shader_parameter(&"runner", runner)
	return material


func _ceiling_trim(room: Node3D, width: float, height: float, palace: bool) -> void:
	var profiles: Array[Transform3D] = []
	for side in [-1, 1]:
		for course in 3:
			var setback := 0.19 + course * 0.075
			var y := height - 0.40 + course * 0.105
			profiles.append(G.box_transform(Vector3(side * (width * 0.5 - setback), y, 0),
					Vector3(0.26, 0.103, 11.78)))
			profiles.append(G.box_transform(Vector3(0, y, side * (6.0 - setback)),
					Vector3(width - 0.39, 0.103, 0.26)))
	G.batch(room, "MouldedCeilingCornice", BoxMesh.new(), _cream, profiles)
	for z in [-3.4, 0.0, 3.4]:
		var radius := 0.88 if palace else 0.46
		var rim := TorusMesh.new()
		rim.inner_radius = radius - 0.08
		rim.outer_radius = radius
		rim.rings = 36
		rim.ring_segments = 8
		G.mesh_part(room, "CeilingRosetteRim", Vector3(0, height - 0.19, z), rim, _gold if palace else _cream)
		if palace:
			var leaves: Array[Transform3D] = []
			for i in 12:
				var turn := Basis(Vector3.UP, TAU * i / 12.0)
				leaves.append(Transform3D(turn, Vector3(0, height - 0.19, z)) *
						G.box_transform(Vector3(0, 0, 0.59), Vector3(0.065, 0.055, 0.45)))
			G.batch(room, "CeilingRosetteRays", BoxMesh.new(), _cream, leaves)


func _sconce(room: Node3D, at: Vector3) -> void:
	G.box(room, "SconceMount", at, Vector3(0.18, 0.56, 0.12), _gold)
	G.box(room, "SconceArm", at + Vector3(0, 0, 0.22), Vector3(0.047, 0.043, 0.42), _gold)
	G.box(room, "SconceCandle", at + Vector3(0, 0.16, 0.41), Vector3(0.079, 0.25, 0.077), _cream)
	G.box(room, "SconceFlame", at + Vector3(0, 0.318, 0.41), Vector3(0.042, 0.085, 0.042), _lamp_glass)
	Lighting.omni(room, at + Vector3(0, 0.38, 0.51), Color("#ffca87"), 0.74, 3.9)


func _nameplate(room: Node3D, title: String, background: Material, trim: Material) -> void:
	G.box(room, "BackWallPanel", Vector3(0, 2.6, -5.81), Vector3(5.2, 1.65, 0.10), trim)
	G.box(room, "NameplateFrame", Vector3(0, 2.6, -5.73), Vector3(3.98, 0.96, 0.09), _gold)
	G.box(room, "Nameplate", Vector3(0, 2.6, -5.67), Vector3(3.83, 0.81, 0.06), background)
	var sign := Label3D.new()
	sign.text = title
	sign.font = Period.typeface()
	sign.font_size = 82
	sign.pixel_size = 0.0038
	sign.modulate = Color("#f0d7a1")
	sign.outline_size = 0
	sign.position = Vector3(0, 2.6, -5.63)
	room.add_child(sign)


func _gallery_panel(room: Node3D, at: Vector3, side: int, velvet: Material) -> void:
	var panel := G.group(room, "GalleryPanel", at + Vector3(-side * 0.14, 0, 0))
	panel.rotation_degrees.y = -side * 90.0
	for x in [-1.28, 1.28]:
		var column := CylinderMesh.new()
		column.top_radius = 0.12
		column.bottom_radius = 0.19
		column.height = 3.9
		G.mesh_part(panel, "Pilaster", Vector3(x, 2.31, 0.04), column, _cream)
		G.box(panel, "Capital", Vector3(x, 4.26, 0.08), Vector3(0.39, 0.22, 0.32), _gold)
	G.box(panel, "GiltFrame", Vector3(0, 2.62, 0.10), Vector3(1.84, 2.22, 0.11), _gold)
	G.box(panel, "VelvetInset", Vector3(0, 2.62, 0.18), Vector3(1.64, 2.02, 0.07), velvet)
	var crest := SphereMesh.new()
	crest.radius = 0.29
	crest.height = 0.83
	var relief := G.mesh_part(panel, "GiltMedallion", Vector3(0, 2.67, 0.25), crest, _gold)
	relief.scale.z = 0.20
	var frame := TorusMesh.new()
	frame.inner_radius = 0.38
	frame.outer_radius = 0.44
	frame.rings = 28
	frame.ring_segments = 8
	var moulding := G.mesh_part(panel, "OvalMedallionMoulding", Vector3(0, 2.67, 0.24), frame, _gold)
	moulding.rotation.x = PI * 0.5
	moulding.scale.z = 1.33
	var ornaments: Array[Transform3D] = []
	for direction: float in [-1.0, 1.0]:
		for i in 6:
			var angle := (i * 0.19 + 0.27) * direction
			ornaments.append(Transform3D(Basis(Vector3.BACK, -angle), Vector3(direction * (0.32 + i * 0.069), 2.48 + i * 0.117, 0.258)) *
					G.box_transform(Vector3.ZERO, Vector3(0.06, 0.20, 0.036)))
	G.batch(panel, "GiltLaurelSprays", BoxMesh.new(), _gold, ornaments)


func _singer_display(room: Node3D, at: Vector3, side: int, cloth: Material) -> void:
	var stand := G.group(room, "SewingMachineDisplay", at + Vector3(-side * 1.0, 0, 0))
	stand.rotation_degrees.y = -side * 90.0
	G.box(stand, "Cabinet", Vector3(0, 0.44, 0), Vector3(1.47, 0.88, 0.69), _wood, true)
	G.box(stand, "Tabletop", Vector3(0, 0.91, 0), Vector3(1.64, 0.10, 0.80), _wood)
	G.box(stand, "Cloth", Vector3(0, 0.97, 0), Vector3(1.2, 0.03, 0.56), cloth)
	var iron := _fittings
	G.box(stand, "MachineBed", Vector3(0, 1.02, 0), Vector3(0.68, 0.08, 0.29), iron)
	var casting := CylinderMesh.new()
	casting.top_radius = 0.06
	casting.bottom_radius = 0.11
	casting.height = 0.34
	casting.radial_segments = 16
	var pillar := G.mesh_part(stand, "EnamelledMachinePillar", Vector3(0.22, 1.21, 0), casting, iron)
	pillar.rotation.z = -0.23
	var arm := CapsuleMesh.new()
	arm.radius = 0.067
	arm.height = 0.59
	arm.radial_segments = 14
	arm.rings = 6
	G.mesh_part(stand, "CurvedMachineArm", Vector3(-0.02, 1.36, 0), arm, iron).rotation.z = PI * 0.5
	G.box(stand, "NeedleHousing", Vector3(-0.265, 1.25, 0), Vector3(0.10, 0.24, 0.12), iron)
	G.box(stand, "Needle", Vector3(-0.265, 1.13, 0.006), Vector3(0.013, 0.14, 0.018), _gold)
	G.box(stand, "NeedlePlate", Vector3(-0.24, 1.067, 0), Vector3(0.18, 0.017, 0.20), _cream)
	G.box(stand, "GildedName", Vector3(0.015, 1.355, 0.064), Vector3(0.26, 0.03, 0.013), _gold)
	var wheel := TorusMesh.new()
	wheel.inner_radius = 0.087
	wheel.outer_radius = 0.122
	wheel.rings = 24
	wheel.ring_segments = 10
	var part := G.mesh_part(stand, "Handwheel", Vector3(0.35, 1.25, 0), wheel, iron)
	part.rotation_degrees.z = 90
	for angle in [0.0, PI / 3.0, TAU / 3.0]:
		G.box(stand, "FlywheelSpoke", Vector3(0.35, 1.25, 0), Vector3(0.024, 0.204, 0.018), iron).rotation.x = angle
	var thread := CylinderMesh.new()
	thread.height = 0.09
	thread.top_radius = 0.038
	thread.bottom_radius = 0.038
	thread.radial_segments = 12
	G.mesh_part(stand, "SpoolOfThread", Vector3(0.10, 1.47, 0.015), thread, _cream)
	for x in [-0.59, 0.59]:
		G.box(stand, "CabinetRecess", Vector3(x, 0.51, 0.365), Vector3(0.23, 0.57, 0.045), iron)
		G.box(stand, "BrassCabinetPull", Vector3(x, 0.59, 0.40), Vector3(0.13, 0.044, 0.052), _gold)


func _ceiling_lamp(room: Node3D, at: Vector3, palace: bool) -> void:
	var lamp := G.group(room, "Chandelier", at)
	G.box(lamp, "Rod", Vector3(0, -0.45, 0), Vector3(0.06, 0.92, 0.06), _gold)
	var count := 6 if palace else 3
	for index in count:
		var arm := G.group(lamp, "Arm", Vector3(0, -0.88, 0))
		arm.rotation.y = TAU * index / count
		G.box(arm, "Brass", Vector3(0.32, 0, 0), Vector3(0.64, 0.045, 0.045), _gold)
		var globe := SphereMesh.new()
		globe.radius = 0.13
		globe.height = 0.26
		G.mesh_part(arm, "Globe", Vector3(0.62, 0.13, 0), globe, _lamp_glass)
	var light := Lighting.omni(lamp, Vector3(0, -1.07, 0),
			Color("#ffddb0") if palace else Color("#ffe6bb"), 2.33 if palace else 2.0, 6.7, absf(at.z) < 0.1)
	light.light_size = 0.26
