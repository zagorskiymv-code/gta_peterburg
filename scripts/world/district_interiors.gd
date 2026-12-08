extends Node3D

const G = preload("res://scripts/world/district_geometry.gd")
const Period = preload("res://scripts/ui/period_theme.gd")
const INTERACTION_RADIUS := 2.1
const ROOM_HEIGHT := 1800.0

var _player: CharacterBody3D
var _camera: Camera3D
var _original_environment: Environment
var _environment := Environment.new()
var _doors: Array[Node3D] = []
var _exits: Array[Node3D] = []
var _prompts: Array[Label3D] = []
var _exit_prompts: Array[Label3D] = []
var _active := -1
var _nearby := -1
var _wood := G.solid_material(Color("#613c2c"))
var _gold := G.solid_material(Color("#c7a361"))
var _cream := G.solid_material(Color("#d4c2a1"))
var _lamp_glass := G.solid_material(Color("#ffe0a4"))


func configure(world: Node3D, player: CharacterBody3D) -> void:
	_player = player
	_camera = player.get_node("CameraPivot/SpringArm3D/Camera3D")
	_original_environment = _camera.environment
	_environment.background_energy_multiplier = 0.0
	_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_environment.ambient_light_color = Color("#d0bed4")
	_environment.ambient_light_energy = 0.46
	_environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_lamp_glass.emission_enabled = true
	_lamp_glass.emission = Color("#ffcd84")

	var singer: Node3D = world.get_node("Landmarks/SingerHouse")
	var palace: Node3D = world.get_node("Landmarks/WinterPalace")
	_add_room(singer, "Дом Зингера", Vector3(-7.9, 0.18, -1.392), -90.0, false)
	_add_room(palace, "Зимний дворец", Vector3(0, 0.16, 13.95), 0.0, true)
	_player.died.connect(_on_player_died)


func _add_room(building: Node3D, title: String, entry: Vector3, yaw: float, palace: bool) -> void:
	var entrance := G.group(building, "InteriorEntrance", entry)
	entrance.rotation_degrees.y = yaw
	_doors.append(entrance)
	_prompts.append(_prompt(entrance, "F — войти · " + title))

	var room := G.group(self, "PalaceGallery" if palace else "SingerShowroom")
	room.global_position = building.global_position + Vector3.UP * ROOM_HEIGHT
	var exit := G.group(room, "StreetExit", Vector3(0, 0.08, 4.65))
	_exits.append(exit)
	_exit_prompts.append(_prompt(exit, "F — выйти на улицу"))
	_build_room(room, palace)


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


func _physics_process(_delta: float) -> void:
	_nearby = -1
	if _active >= 0:
		var exit := _exits[_active]
		_exit_prompts[_active].visible = _can_enter() and _within_reach(exit)
		return
	for index in _doors.size():
		var close := _can_enter() and _within_reach(_doors[index])
		_prompts[index].visible = close
		if close:
			_nearby = index


func _can_enter() -> bool:
	return not _player.is_dead and _player.is_physics_processing() and _camera.is_current()


func _within_reach(door: Node3D) -> bool:
	return _player.global_position.distance_squared_to(door.global_position) <= INTERACTION_RADIUS * INTERACTION_RADIUS


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo or event.physical_keycode != KEY_F:
		return
	if not _can_enter():
		return
	if _active >= 0:
		if not _within_reach(_exits[_active]):
			return
		var door := _doors[_active]
		_exit_prompts[_active].hide()
		_leave()
		_teleport(door.global_position, -door.global_basis.z)
	elif _nearby >= 0 and _within_reach(_doors[_nearby]):
		_active = _nearby
		_prompts[_active].hide()
		_camera.environment = _environment
		_camera.add_to_group(&"interior_camera")
		_teleport(_exits[_active].global_position + Vector3.FORWARD * 0.85, Vector3.BACK)
	else:
		return
	get_viewport().set_input_as_handled()


func _teleport(destination: Vector3, camera_back: Vector3) -> void:
	_player.respawn_at(destination)
	_player.camera_yaw = atan2(camera_back.x, camera_back.z)
	_player._update_camera_pivot()


func _on_player_died(_reason: StringName) -> void:
	if _active >= 0:
		_exit_prompts[_active].hide()
		_leave()


func _leave() -> void:
	_active = -1
	_camera.environment = _original_environment
	_camera.remove_from_group(&"interior_camera")


func _build_room(room: Node3D, palace: bool) -> void:
	var width := 13.0 if palace else 10.0
	var height := 5.3 if palace else 4.1
	var wool := G.solid_material(Color("#873336") if palace else Color("#37584f"))
	var walls := G.solid_material(Color("#b98c65") if palace else Color("#749183"))
	var floor_wood := G.solid_material(Color("#92704b") if palace else Color("#795b47"))
	G.box(room, "Parquet", Vector3(0, -0.15, 0), Vector3(width, 0.3, 12.0), _wood, true)
	_parquet(room, width, floor_wood)
	G.box(room, "Ceiling", Vector3(0, height, 0), Vector3(width, 0.24, 12.0), _cream, true)
	for side in [-1, 1]:
		var edge: float = side * width * 0.5
		G.box(room, "SideWall", Vector3(edge, height * 0.5, 0), Vector3(0.25, height, 12), walls, true)
		G.box(room, "EndWall", Vector3(0, height * 0.5, side * 6), Vector3(width, height, 0.25), walls, true)
		for y in [0.2, 1.14, height - 0.22]:
			G.box(room, "SideMoulding", Vector3(edge - side * 0.15, y, 0), Vector3(0.13, 0.13, 11.8), _wood)
			G.box(room, "EndMoulding", Vector3(0, y, side * 5.85), Vector3(width - 0.1, 0.13, 0.13), _wood)
		for z in [-3.9, 0.0, 3.9]:
			if palace:
				_gallery_panel(room, Vector3(edge, 0, z), side, wool)
			else:
				_singer_display(room, Vector3(edge, 0, z), side, wool)

	G.box(room, "Runner", Vector3(0, 0.012, -0.45), Vector3(2.5, 0.025, 9.0), wool)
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
	_nameplate(room, "Парадная галерея" if palace else "Товарищество Зингеръ", wool, walls)
	if palace:
		for x in [-3.0, 3.0]:
			G.box(room, "SetteeBase", Vector3(x, 0.22, -4.95), Vector3(2.5, 0.44, 0.72), _wood, true)
			G.box(room, "VelvetSeat", Vector3(x, 0.48, -4.95), Vector3(2.4, 0.16, 0.68), wool)
			G.box(room, "VelvetBack", Vector3(x, 0.78, -5.27), Vector3(2.4, 0.58, 0.16), wool)
	else:
		G.box(room, "SalesCounter", Vector3(0, 0.55, -4.6), Vector3(3.2, 1.1, 0.86), _wood, true)
		G.box(room, "CounterTop", Vector3(0, 1.12, -4.6), Vector3(3.35, 0.12, 1.0), _gold)


func _parquet(room: Node3D, width: float, base: StandardMaterial3D) -> void:
	var board := BoxMesh.new()
	var tiles := [[], [], []]
	for row in 30:
		var step := width / 10.0
		var offset := 0.0 if row % 2 == 0 else step * 0.5
		for column in 11:
			var left := maxf(-width * 0.5, (column - 5) * step - offset)
			var right := minf(width * 0.5, (column - 4) * step - offset)
			if right - left > 0.02:
				var at := Vector3((left + right) * 0.5, 0.004, (row - 14.5) * 0.40)
				tiles[(row * 7 + column * 11) % 3].append(
						G.box_transform(at, Vector3(right - left - 0.009, 0.008, 0.391)))
	for tone in tiles.size():
		var transforms: Array[Transform3D] = []
		transforms.assign(tiles[tone])
		var color := base.albedo_color.lerp(_wood.albedo_color, tone * 0.14)
		G.batch(room, "Floorboards", board, G.solid_material(color), transforms)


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
	crest.radius = 0.33
	crest.height = 0.9
	var relief := G.mesh_part(panel, "GiltMedallion", Vector3(0, 2.63, 0.22), crest, _gold)
	relief.scale.z = 0.19


func _singer_display(room: Node3D, at: Vector3, side: int, cloth: Material) -> void:
	var stand := G.group(room, "SewingMachineDisplay", at + Vector3(-side * 1.0, 0, 0))
	stand.rotation_degrees.y = -side * 90.0
	G.box(stand, "Cabinet", Vector3(0, 0.44, 0), Vector3(1.47, 0.88, 0.69), _wood, true)
	G.box(stand, "Tabletop", Vector3(0, 0.91, 0), Vector3(1.64, 0.10, 0.80), _wood)
	G.box(stand, "Cloth", Vector3(0, 0.97, 0), Vector3(1.2, 0.03, 0.56), cloth)
	var iron := G.solid_material(Color("#262d2a"))
	G.box(stand, "MachineBed", Vector3(0, 1.02, 0), Vector3(0.68, 0.08, 0.29), iron)
	G.box(stand, "MachinePillar", Vector3(0.22, 1.19, 0), Vector3(0.15, 0.34, 0.14), iron)
	G.box(stand, "MachineArm", Vector3(0, 1.34, 0), Vector3(0.55, 0.11, 0.14), iron)
	G.box(stand, "Needle", Vector3(-0.25, 1.17, 0), Vector3(0.018, 0.27, 0.018), _gold)
	var wheel := TorusMesh.new()
	wheel.inner_radius = 0.10
	wheel.outer_radius = 0.135
	var part := G.mesh_part(stand, "Handwheel", Vector3(0.33, 1.24, 0), wheel, iron)
	part.rotation_degrees.z = 90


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
	var light := OmniLight3D.new()
	light.position.y = -1.18
	light.light_color = Color("#ffe4bb")
	light.light_energy = 1.6
	light.omni_range = 9.0
	lamp.add_child(light)
