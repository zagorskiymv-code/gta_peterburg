extends Node3D

const Target = preload("res://scripts/world/practice_target.gd")
const Definition = preload("res://scripts/items/weapon_definition.gd")
const G = preload("res://scripts/world/district_geometry.gd")
const Surfaces = preload("res://scripts/world/district_surfaces.gd")
const Lighting = preload("res://scripts/world/interior_lighting.gd")
const Period = preload("res://scripts/ui/period_theme.gd")
const RADIUS := 1.22

class Pickup:
	var prop: Node3D
	var prompt: Label3D
	var title: String
	var weapon: Definition
	var rounds := 0

var _player: CharacterBody3D
var _pickups: Array[Pickup] = []
var _targets: Array[Target] = []
var _active := false
var _wood := Surfaces.make(Color("#665039"), Surfaces.Finish.WOOD)
var _iron := G.solid_material(Color("#3a3530"))


func configure(player: CharacterBody3D) -> void:
	_player = player
	var bench := G.group(self, "ArmoryBench", Vector3(18.64, 0, 4.55))
	G.box(bench, "Counter", Vector3(0, 0.94, 0), Vector3(0.90, 0.12, 3.65), _wood, true)
	bench.get_node("CounterCollision").set_meta(&"wood_impact", true)
	G.box(bench, "LowerShelf", Vector3(0, 0.27, 0), Vector3(0.80, 0.08, 3.40), _wood)
	for x: float in [-0.36, 0.36]:
		for z: float in [-1.62, 1.62]:
			G.box(bench, "Leg", Vector3(x, 0.45, z), Vector3(0.12, 0.90, 0.13), _wood)
	var lamp := Lighting.omni(bench, Vector3(-0.88, 2.15, 0), Color("#ffd2a0"), 1.20, 3.8)
	lamp.name = "BenchFill"
	var header := _sign(bench, "Оружейный стол", Vector3(0.39, 1.72, 0), 0.0053)
	header.rotation.y = -PI * 0.5
	var catalog: Array[Definition] = _player.inventory.catalog
	_add(bench, catalog[0], -1.32, "Револьвер")
	_add(bench, catalog[1], -0.46, "Винтовка")
	_add(bench, catalog[2], 0.31, "Нож")
	_add(bench, catalog[0], 0.85, "Патроны к револьверу", 14)
	_add(bench, catalog[1], 1.44, "Патроны к винтовке", 10)
	for point in [Vector3(16.1, 0, -6.0), Vector3(17.2, 0, -8.7), Vector3(18.30, 0, -10.70)]:
		var target := Target.new()
		target.position = point
		add_child(target, true)
		_targets.append(target)
	_sign(self, "Мишени", Vector3(17.35, 1.76, -3.1), 0.0040)
	set_process(false)
	set_process_unhandled_key_input(false)


func set_active(active: bool) -> void:
	if active == _active:
		return
	_active = active
	set_process(active)
	set_process_unhandled_key_input(active)
	for pickup in _pickups:
		if active:
			pickup.prop.show()
		pickup.prompt.hide()
	if active:
		for target in _targets:
			target.reset()


func _process(_delta: float) -> void:
	var nearest := _nearby()
	for pickup in _pickups:
		pickup.prompt.visible = pickup == nearest
		if pickup == nearest:
			var full: bool = pickup.rounds > 0 and _player.inventory.ammo_for(pickup.weapon).y >= pickup.weapon.reserve_limit
			var owned: bool = pickup.rounds == 0 and _player.inventory.weapon_in(pickup.weapon.slot) == pickup.weapon
			var verb := "Запас полон · " if full else ("E — выбрать · " if owned else "E — взять · ")
			pickup.prompt.text = verb + pickup.title


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo or event.physical_keycode != KEY_E:
		return
	var pickup := _nearby()
	if not pickup:
		return
	if pickup.rounds > 0:
		if not _player.inventory.add_reserve(pickup.weapon.id, pickup.rounds):
			return
	else:
		_player.inventory.grant(pickup.weapon.id)
		_player.equipment.select_slot(pickup.weapon.slot)
	pickup.prompt.hide()
	pickup.prop.hide()
	get_viewport().set_input_as_handled()


func _nearby() -> Pickup:
	if not _active or not _player._can_use_equipment():
		return null
	var player_feet := _player.global_position
	var nearest: Pickup
	var best := RADIUS * RADIUS
	for pickup in _pickups:
		if not pickup.prop.visible:
			continue
		var point := pickup.prop.global_position
		var distance := player_feet.distance_squared_to(Vector3(point.x - 0.45, point.y - 0.96, point.z))
		if distance < best:
			best = distance
			nearest = pickup
	return nearest


func _add(bench: Node3D, weapon: Definition, z: float, title: String, rounds := 0) -> void:
	var pickup := Pickup.new()
	pickup.title = title
	pickup.weapon = weapon
	pickup.rounds = rounds
	pickup.prop = G.group(bench, "Supply", Vector3(0, 1.01, z))
	if rounds > 0:
		G.box(pickup.prop, "Crate", Vector3.UP * 0.09, Vector3(0.30, 0.18, 0.39), _wood)
		for edge: float in [-0.13, 0.13]:
			G.box(pickup.prop, "Strap", Vector3(0, 0.188, edge), Vector3(0.31, 0.018, 0.032), _iron)
		var tag := _sign(pickup.prop, str(rounds), Vector3(-0.158, 0.093, 0), 0.0024)
		tag.rotation.y = -PI * 0.5
	else:
		var prop := weapon.model.instantiate() as Node3D
		var long_gun := weapon.slot == Definition.Slot.RIFLE
		var revolver := weapon.slot == Definition.Slot.PISTOL
		prop.rotation.z = 0.49
		prop.position = Vector3(0.05, 0.13 if revolver else (0.10 if long_gun else 0.055), 0.30 if long_gun else 0.12)
		pickup.prop.add_child(prop)
		var felt := G.solid_material(Color("#574034"))
		G.box(pickup.prop, "FeltRest", Vector3(0, 0.005, -0.03 if long_gun else 0.0),
				Vector3(0.39, 0.018, 1.39 if long_gun else 0.34), felt)
		if long_gun:
			for z_offset: float in [-0.39, 0.54]:
				G.box(pickup.prop, "PaddedSaddle", Vector3(0.04, 0.027, z_offset),
						Vector3(0.10, 0.049, 0.075), felt)
	pickup.prompt = _sign(bench, "", Vector3(-0.36, 1.48, z), 0.0038)
	pickup.prompt.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	pickup.prompt.hide()
	_pickups.append(pickup)


func _sign(parent: Node3D, title: String, point: Vector3, pixels: float) -> Label3D:
	var label := Label3D.new()
	label.position = point
	label.text = title
	label.font = Period.typeface()
	label.pixel_size = pixels
	label.font_size = 45
	label.outline_size = 8
	label.modulate = Color("#eddaa9")
	parent.add_child(label)
	return label
