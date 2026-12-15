extends Node3D

const GameAudio = preload("res://scripts/audio/audio_manager.gd")

signal transport_entered(vehicle: Node3D)

const G = preload("res://scripts/world/district_geometry.gd")
const Player = preload("res://scripts/player/player_controller.gd")
const Bike = preload("res://scripts/vehicles/penny_farthing.gd")
const Horse = preload("res://scripts/vehicles/riding_horse.gd")
const RiderTack = preload("res://scripts/vehicles/rider_tack.gd")
const Visual = preload("res://scripts/player/historical_character_visual.gd")

var player: Player
var stable: Node3D
var _mounted: Horse
var _tack: RiderTack
var _arm: SpringArm3D
var _camera: Camera3D
var _visual: Visual
var _visual_pose: Transform3D
var _key := false
var _drowned := false
var _layer: int
var _mask: int
var hud_hint := ""
var city_bicycle_rental := false
var city_horse_rental := false
var _bike_parking: Dictionary[Horse, Transform3D] = {}


func mounted_transport() -> Node3D:
	return _mounted


func configure(actor: Player, yard: Node3D, parking := PackedVector2Array()) -> void:
	player = actor
	stable = yard
	_visual = player.character_visual
	player.died.connect(func(_reason: StringName) -> void: _drowned = is_instance_valid(_mounted))
	_spawn_bicycles.call_deferred(parking)


func _input(event: InputEvent) -> void:
	if not is_instance_valid(_mounted) or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if event is InputEventMouseMotion:
		_arm.rotation.y = wrapf(_arm.rotation.y - event.screen_relative.x * Player.MOUSE_SENSITIVITY, -PI, PI)
		_arm.rotation.x = clampf(_arm.rotation.x - event.screen_relative.y * Player.MOUSE_SENSITIVITY, -1.20, 0.45)
		get_viewport().set_input_as_handled()


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_H and is_instance_valid(_mounted) and _mounted.bicycle:
		GameAudio.instance.play_event(&"bicycle_bell", _mounted, _mounted.global_position + Vector3.UP, -3.0, &"Vehicles")
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_E:
		if not player.is_dead and (is_instance_valid(_mounted) or is_instance_valid(_candidate())):
			player.interrupt_melee()
			_key = true
			get_viewport().set_input_as_handled()


func _physics_process(_delta: float) -> void:
	if _drowned:
		_drowned = false
		var horse := _mounted
		_dismount(horse.global_position)
		if horse.bicycle:
			horse.global_transform = _bike_parking[horse]
		else:
			horse.global_position = stable.to_global(Vector3(0, 0.08, 7.2))
		horse.reset_physics_interpolation()
		horse.velocity = Vector3.ZERO
	if is_instance_valid(_mounted):
		player.global_position = _mounted.global_position
		_pose_rider()
		if _key:
			var at := _exit_site()
			if at.is_finite():
				_dismount(at)
	elif _key:
		var nearby := _candidate()
		if nearby:
			_mount(nearby)
	_key = false
	var nearby := _candidate() if not is_instance_valid(_mounted) else null
	if is_instance_valid(_mounted):
		if _mounted.bicycle:
			hud_hint = "E — слезть · Пробел — тормоз · H — звонок"
		elif _mounted.delivery_mount:
			hud_hint = "E — спешиться · Shift — рысь"
		else:
			hud_hint = "E — спешиться · Shift — галоп · Пробел — прыжок"
	else:
		hud_hint = ("E — сесть на велосипед" if nearby is Horse and nearby.bicycle else "E — сесть на лошадь") if nearby else ""


func _pose_rider() -> void:
	if _mounted.bicycle:
		_visual.pose_cycling(_mounted.bike_model.crank_angle())
	else:
		_visual.pose_mounted()
		_follow_saddle(_mounted.horse.saddle_pose())


func _follow_saddle(pose: Transform3D) -> void:
	_visual.transform = pose
	_tack.sync(pose)


func _spawn_bicycles(custom: PackedVector2Array) -> void:
	await get_tree().physics_frame
	var parking := PackedVector2Array([
		Vector2(-5.8, 16), Vector2(6.2, -11), Vector2(6.1, 70), Vector2(-5.9, 48),
		Vector2(-9.95, -47), Vector2(10.3, -87), Vector2(9.35, -111), Vector2(-9.8, -139),
		Vector2(-13.1, -119), Vector2(44, 25), Vector2(66.5, -57), Vector2(64, 47),
		Vector2(28.5, 102), Vector2(34, 113), Vector2(-51.5, -214), Vector2(-59, -267),
		Vector2(-70, -240), Vector2(84.0, 68.5), Vector2(15.4, -46), Vector2(22, -54),
		Vector2(-33.5, -56), Vector2(32, -143), Vector2(-73.8, -150), Vector2(69, -199),
		Vector2(51.0, -235), Vector2(-18.1, -236), Vector2(28, 79), Vector2(32, 63),
		Vector2(-47, 75), Vector2(-58, 56), Vector2(83.0, 71.2), Vector2(67, 17),
	])
	if not custom.is_empty():
		parking = custom
	var blocked := _parking_exclusions(parking)
	var world := stable.get_world_3d().direct_space_state
	var container := Node3D.new()
	container.name = "ParkedBicycles"
	add_child(container)
	var parking_shape := BoxShape3D.new()
	parking_shape.size = Vector3(0.60, 1.71, 2.06)
	var fit := PhysicsShapeQueryParameters3D.new()
	fit.shape = parking_shape
	fit.collision_mask = 15
	for index in parking.size():
		if blocked[index]:
			continue
		var at := Vector3(parking[index].x, 0, parking[index].y)
		var floor_hit := world.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.22,
				at - Vector3.UP * 0.18, 1))
		if floor_hit.is_empty() or floor_hit.normal.y < 0.85:
			continue
		var floor_position: Vector3 = floor_hit.position
		var yaw := PI if index % 2 == 0 else 0.0
		fit.transform = Transform3D(Basis(Vector3.UP, yaw), floor_position + Vector3.UP * 0.94)
		if not world.intersect_shape(fit, 1).is_empty():
			continue
		var ride := Horse.new()
		ride.name = "PennyFarthing%02d" % (index + 1)
		ride.bicycle = true
		if index == 13 and not OS.has_environment("PETERSBURG_BASELINE"):
			ride.set_meta(&"city_rental", &"hire")
		ride.position = floor_position + Vector3.UP * 0.025
		ride.rotation.y = yaw
		var model := Bike.new()
		model.variant = index % 6
		ride.bike_model = model
		ride.add_child(model)
		container.add_child(ride)
		_bike_parking[ride] = ride.global_transform
		ride.rider_lost.connect(player.die)
	if custom.is_empty() and not OS.has_environment("PETERSBURG_BASELINE"):
		_add_rental_horse(container)


func _add_rental_horse(container: Node3D) -> void:
	var space := stable.get_world_3d().direct_space_state
	for point: Vector3 in [Vector3(-6.3, 0, 60), Vector3(-6.3, 0, 55), Vector3(-6.5, 0, 52)]:
		var ground := space.intersect_ray(PhysicsRayQueryParameters3D.create(point + Vector3.UP * 0.3,
				point - Vector3.UP * 0.25, 1))
		if ground.is_empty() or ground.normal.y < 0.85:
			continue
		var fit := PhysicsShapeQueryParameters3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(0.9, 2.0, 2.5)
		fit.shape = shape
		fit.collision_mask = 15
		fit.transform.origin = ground.position + Vector3.UP * 1.08
		if not space.intersect_shape(fit, 1).is_empty():
			continue
		var horse := Horse.new()
		horse.name = "RentalHorse"
		horse.set_meta(&"city_rental", &"stable")
		horse.horse = Horse.Horse.new()
		horse.add_child(horse.horse)
		horse.horse.equip_saddle()
		horse.position = ground.position + Vector3.UP * 0.035
		container.add_child(horse)
		horse.rider_lost.connect(player.die)
		break


func _parking_exclusions(sites: PackedVector2Array) -> PackedByteArray:
	# Take one snapshot at parking time, after the AP4 route extensions. Keep
	# the closing segment too, as in the original single-space clearance test.
	var blocked := PackedByteArray()
	blocked.resize(sites.size())
	for citizen in get_tree().get_nodes_in_group(&"street_citizens"):
		if not is_instance_valid(citizen.route):
			continue
		var path: Path3D = citizen.route
		var count := path.curve.point_count
		if count == 0:
			continue
		var point := path.to_global(path.curve.get_point_position(count - 1))
		var b := Vector2(point.x, point.z)
		for index in count:
			var a := b
			point = path.to_global(path.curve.get_point_position(index))
			b = Vector2(point.x, point.z)
			var bounds := Rect2(a, b - a).abs().grow(1.56)
			for i in sites.size():
				if blocked[i] or not bounds.has_point(sites[i]):
					continue
				var closest := Geometry2D.get_closest_point_to_segment(sites[i], a, b)
				if closest.distance_squared_to(sites[i]) < 1.55 * 1.55:
					blocked[i] = 1
	return blocked


func has_city_rental(id: String) -> bool:
	for horse in get_tree().get_nodes_in_group(&"riding_horses"):
		if horse.get_meta(&"city_rental", &"") == StringName(id):
			return true
	return false


func _candidate() -> Node3D:
	if not player.is_physics_processing() or player.is_dead or not player.is_on_floor():
		return null
	var best: Node3D
	var distance := 2.80 * 2.80
	var nearby := get_tree().get_nodes_in_group(&"riding_horses")
	var origin := player.global_position
	var inside := stable.to_local(origin)
	if absf(inside.x) < 4.62 and absf(inside.z) < 4.50:
		for stall in stable.get_children():
			if stall is AnimatableBody3D and stall.has_node("HorseVisual"):
				nearby.append(stall)
	for horse: Node3D in nearby:
		var gap := origin.distance_squared_to(horse.global_position)
		if gap >= distance:
			continue
		var rental: StringName = horse.get_meta(&"city_rental", &"")
		if (rental == &"hire" and not city_bicycle_rental) or (rental == &"stable" and not city_horse_rental):
			continue
		if not horse is Horse or horse.mount_allowed:
			distance = gap
			best = horse
	return best


func _mount(target: Node3D) -> void:
	if target is Horse:
		_mounted = target
	else:
		var entrance := _entrance()
		if not entrance.is_finite():
			return
		_mounted = Horse.new()
		_mounted.position = entrance
		_mounted.rotation.y = PI
		add_child(_mounted)
		_mounted.horse = target.get_node("HorseVisual")
		_mounted.horse.reparent(_mounted, false)
		_mounted.horse.equip_saddle()
		target.queue_free()
		_mounted.rider_lost.connect(player.die)
	_mounted.set_ridden(true)
	player.leave_combat_context()
	player.equipment.set_suspended(&"transport", true)
	_layer = player.collision_layer
	_mask = player.collision_mask
	player.collision_layer = 0
	player.collision_mask = 0
	player.velocity = Vector3.ZERO
	player.set_physics_process(false)
	_visual_pose = _visual.transform
	_visual.reparent(_mounted, false)
	if _mounted.bicycle:
		_visual.transform = Transform3D(Basis.IDENTITY, Vector3(0, 1.49, -0.08))
	else:
		_tack = RiderTack.new()
		_mounted.add_child(_tack)
		_tack.fit(_mounted.horse.head, _visual)
		_mounted.horse.saddle_pose_changed.connect(_follow_saddle)
	_pose_rider()
	_arm = SpringArm3D.new()
	_arm.spring_length = 4.9
	_arm.position = Vector3(0, 2.15, 0)
	_arm.rotation.x = -0.30
	_arm.collision_mask = 1
	_arm.add_excluded_object(_mounted.get_rid())
	_mounted.add_child(_arm)
	_camera = Camera3D.new()
	_camera.fov = 63.0
	_arm.add_child(_camera)
	_camera.make_current()
	transport_entered.emit(_mounted)


func _entrance() -> Vector3:
	var world := stable.get_world_3d().direct_space_state
	var gap := PhysicsShapeQueryParameters3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.83, 1.79, 2.58)
	gap.shape = shape
	gap.collision_mask = 15
	gap.exclude = [player.get_rid()]
	for x in [0.0, -1.20, 1.20, -2.45, 2.45]:
		var point := stable.to_global(Vector3(x, 0.06, 6.65))
		var ground := world.intersect_ray(PhysicsRayQueryParameters3D.create(point + Vector3.UP * 0.23,
				point - Vector3.UP * 0.29, 1, [player.get_rid()]))
		if ground.is_empty() or ground.normal.y < 0.85:
			continue
		var at: Vector3 = ground.position + Vector3.UP * 0.055
		gap.transform.origin = at + Vector3.UP
		if world.intersect_shape(gap, 1).is_empty():
			return at
	return Vector3.INF


func _dismount(at: Vector3) -> void:
	if not _mounted.bicycle:
		_mounted.horse.saddle_pose_changed.disconnect(_follow_saddle)
		_tack.queue_free()
		_tack = null
	_mounted.set_ridden(false)
	_mounted = null
	_arm.queue_free()
	player.global_position = at
	player.velocity = Vector3.ZERO
	player.collision_layer = _layer
	player.collision_mask = _mask
	_visual.reparent(player, false)
	_visual.transform = _visual_pose
	_visual.leave_seat()
	player.reset_physics_interpolation()
	player.set_physics_process(true)
	player.equipment.set_suspended(&"transport", false)
	if not player.is_dead:
		player.get_game_camera().make_current()


func _exit_site() -> Vector3:
	var space := _mounted.get_world_3d().direct_space_state
	var capsule := player.get_node("CollisionShape3D") as CollisionShape3D
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = capsule.shape
	query.collision_mask = _mask | 8
	query.exclude = [player.get_rid()]
	for offset: Vector3 in [Vector3(-1.18, 0, 0), Vector3(1.18, 0, 0), Vector3(0, 0, 1.95)]:
		var point := _mounted.to_global(offset)
		var floor_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(point + Vector3.UP * 0.43,
				point - Vector3.UP * 0.27, 1, [_mounted.get_rid(), player.get_rid()]))
		if floor_hit.is_empty() or floor_hit.normal.y < 0.83:
			continue
		var at: Vector3 = floor_hit.position + Vector3.UP * 0.04
		query.transform.origin = at + capsule.position
		if not space.intersect_shape(query, 1).is_empty():
			continue
		var shoulder := Vector3.UP * 0.9
		var ray := PhysicsRayQueryParameters3D.create(_mounted.global_position + shoulder, at + shoulder, 1 | 4 | 8,
				[_mounted.get_rid(), player.get_rid()])
		if space.intersect_ray(ray).is_empty():
			return at
	return Vector3.INF
