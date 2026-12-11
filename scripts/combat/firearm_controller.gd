extends RefCounted

const AudioLibrary = preload("res://scripts/audio/audio_library.gd")

signal status_changed

const Definition = preload("res://scripts/items/weapon_definition.gd")
const Inventory = preload("res://scripts/items/weapon_inventory.gd")
const Equipment = preload("res://scripts/items/equipment_controller.gd")
const Visual = preload("res://scripts/player/historical_character_visual.gd")
const Health = preload("res://scripts/combat/health_component.gd")
const WorldEffects = preload("res://scripts/combat/weapon_effects.gd")

var aim := 0.0
var is_aiming := false
var recoil := 0.0
var pose_weight := 0.0
var reload_remaining := 0.0
var cooling := 0.0
var _pending := false
var _draw := 0.0
var _rifle_cycling := false
var _rifle_action_sound := false
var _inventory: Inventory
var _equipment: Equipment


func configure(inventory: Inventory, equipment: Equipment) -> void:
	_inventory = inventory
	_equipment = equipment


func weapon_changed() -> void:
	cancel()
	_draw = 0.0
	_rifle_cycling = false


func cancel() -> void:
	_pending = false
	aim = 0.0
	is_aiming = false
	recoil = 0.0
	pose_weight = 0.0
	_finish_reload()


func has_queued_shot() -> bool:
	return _pending


func request_shot() -> void:
	if cooling <= 0.0 and reload_remaining <= 0.0:
		_pending = true


func reload(owner: CharacterBody3D) -> void:
	var weapon := _equipment.equipped
	if not weapon or not weapon.is_firearm() or cooling > 0.0 or reload_remaining > 0.0:
		return
	var count := _inventory.ammo_for(weapon)
	if count.x >= weapon.ammo_capacity or count.y == 0:
		return
	_pending = false
	reload_remaining = weapon.reload_time
	WorldEffects.play_at(owner, owner.global_position + Vector3.UP, weapon.reload_sound, -11.0)
	status_changed.emit()


func tick(owner: CharacterBody3D, delta: float, aim_requested: bool, enabled: bool) -> void:
	cooling = maxf(0.0, cooling - delta)
	_rifle_cycling = _rifle_cycling and cooling > 0.0
	recoil = move_toward(recoil, 0.0, delta * 4.6)
	var weapon := _equipment.equipped
	if not enabled or not weapon:
		if reload_remaining > 0.0:
			_finish_reload()
		_pending = false
	is_aiming = enabled and aim_requested and weapon != null and reload_remaining <= 0.0
	aim = move_toward(aim, 1.0 if is_aiming else 0.0, delta * 4.7)
	_draw = move_toward(_draw, 1.0, delta * 3.8)
	pose_weight = move_toward(pose_weight, _draw if enabled and weapon else 0.0, delta * 8.0)
	if reload_remaining <= 0.0:
		return
	reload_remaining -= delta
	if reload_remaining > 0.0:
		return
	var revolver := weapon.slot == Definition.Slot.PISTOL
	_inventory.reload_rounds(weapon, 1 if revolver else weapon.ammo_capacity)
	var count := _inventory.ammo_for(weapon)
	if revolver and count.x < weapon.ammo_capacity and count.y > 0:
		reload_remaining = weapon.reload_time
		WorldEffects.play_at(owner, owner.global_position + Vector3.UP, weapon.reload_sound, -11.0)
	else:
		reload_remaining = 0.0
		status_changed.emit()


func _rifle_cycle_progress(weapon: Definition) -> float:
	return 1.0 - cooling / weapon.attack_interval if _rifle_cycling else 1.0


func rifle_action_pose() -> float:
	var weapon := _equipment.equipped
	if not _rifle_cycling or not weapon or weapon.slot != Definition.Slot.RIFLE:
		return 0.0
	var stage := _rifle_cycle_progress(weapon)
	return smoothstep(0.15, 0.38, stage) * (1.0 - smoothstep(0.65, 0.94, stage))


func orient_and_fire(owner: CharacterBody3D, camera: Camera3D, view: Vector3, grip: Vector3) -> void:
	var weapon := _equipment.equipped
	if not weapon or not weapon.is_firearm():
		return
	var rifle := weapon.slot == Definition.Slot.RIFLE
	var direction_pitch := recoil * weapon.recoil
	var roll := 0.0
	if rifle:
		var action := rifle_action_pose()
		direction_pitch += action * 0.045
		roll = action * -0.16
		if reload_remaining > 0.0:
			var loading := sin(PI * (1.0 - reload_remaining / weapon.reload_time))
			direction_pitch -= loading * 0.13
			roll -= loading * 0.22
	var orientation := Basis.looking_at(view.rotated(view.cross(Vector3.UP).normalized(), direction_pitch))
	orientation = orientation.rotated(-orientation.z, roll)
	_equipment.align_firearm(orientation)
	var model := _equipment.held_model()
	if model and model.has_method(&"show_action"):
		var stage := 1.0
		if reload_remaining > 0.0:
			stage = 1.0 - reload_remaining / weapon.reload_time
		elif rifle:
			var cycle := _rifle_cycle_progress(weapon)
			stage = smoothstep(0.14, 0.91, cycle)
			if _rifle_cycling and cycle >= 0.22 and not _rifle_action_sound:
				_rifle_action_sound = true
				WorldEffects.play_at(owner, grip, weapon.reload_sound, -16.0)
		var opened := smoothstep(0.0, 0.24, stage) * (1.0 - smoothstep(0.79, 1.0, stage))
		var travel := smoothstep(0.18, 0.42, stage) * (1.0 - smoothstep(0.59, 0.86, stage)) if rifle else 0.0
		model.show_action(opened, travel, _inventory.ammo_for(weapon).x)
		if rifle and model.has_method(&"show_rifle_loading"):
			model.show_rifle_loading(stage if reload_remaining > 0.0 else 0.0)
	if not _pending:
		return
	_pending = false
	if not _inventory.spend_round(weapon):
		cooling = 0.18
		WorldEffects.play_at(owner, grip, WorldEffects.EMPTY, -14.0)
		return
	cooling = weapon.attack_interval
	recoil = 1.0
	_rifle_cycling = rifle
	_rifle_action_sound = false
	var marker := model.get_node_or_null("Muzzle") as Marker3D if model else null
	var muzzle := grip + orientation * marker.position if marker else grip
	var screen_center := camera.get_viewport().get_visible_rect().size * 0.5
	var origin := camera.project_ray_origin(screen_center)
	var direction := camera.project_ray_normal(screen_center)
	var aim_hit := _shot_ray(owner, origin, origin + direction * (weapon.range_m + origin.distance_to(muzzle)))
	var aim_point: Vector3 = aim_hit.get("position", origin + direction * weapon.range_m)
	var travel := (aim_point - muzzle).normalized()
	if travel.dot(direction) < 0.2:
		travel = direction
	WorldEffects.muzzle(owner, muzzle, weapon.shot_sound, rifle, -orientation.z)
	if not camera.is_in_group(&"interior_camera"):
		owner.get_tree().call_group(&"street_citizens", &"hear_gunshot", muzzle)
	# Checks the clearance between the character and the visible muzzle before the shot.
	var blocked := _ray(owner, owner.global_position + Vector3.UP * 1.32, muzzle)
	var limit := muzzle + travel * weapon.range_m
	var hit := blocked if not blocked.is_empty() else _shot_ray(owner, muzzle, limit)
	if blocked.is_empty():
		WorldEffects.tracer(owner, muzzle, hit.get("position", limit), rifle)
	if hit.is_empty():
		return
	var actor := hit.collider as CharacterBody3D
	var health := actor.get_node_or_null("Health") as Health if actor else null
	var practice := actor != null and actor.is_in_group(&"practice_target")
	if health and (not actor.is_in_group(&"story_contacts") or health.is_in_group(&"story_damage_policy")):
		var headshot: bool = hit.get("headshot", false)
		var damage := health.get_current_health() if headshot else weapon.damage
		if health.apply_damage(damage, &"firearm", owner, travel) and not practice:
			if headshot:
				var visual := actor.get_node_or_null("CharacterVisual") as Visual
				if visual:
					visual.remove_head()
			owner.get_tree().call_group(&"contact_effects", &"show_contact", actor, hit.position,
					travel, 0.82, health.is_dead(), hit.normal, &"headshot" if headshot else &"firearm")
			return
	var collider := hit.collider as CollisionObject3D
	var material := AudioLibrary.material_at(collider, 0.0)
	var wood: bool = practice or material in [&"wood", &"parquet"] or (collider != null and collider.get_meta(&"wood_impact", false) == true)
	var metal := material == &"metal" or (collider != null and (collider.collision_layer & 8) != 0)
	WorldEffects.surface_hit(owner, hit.position, hit.normal, wood, metal, material)


func _finish_reload() -> void:
	if reload_remaining > 0.0:
		reload_remaining = 0.0
		status_changed.emit()


func _shot_ray(owner: CharacterBody3D, from: Vector3, to: Vector3) -> Dictionary:
	var hit := _ray(owner, from, to)
	var closest := from.distance_to(hit.get("position", to))
	var body: Node3D = hit.get("collider") as Node3D
	var seat_ray := PhysicsRayQueryParameters3D.create(from, to, 16, [owner.get_rid()])
	seat_ray.hit_from_inside = true
	var occupant_hit := owner.get_world_3d().direct_space_state.intersect_ray(seat_ray)
	if not occupant_hit.is_empty():
		var occupant := occupant_hit.collider as CharacterBody3D
		var distance := from.distance_to(occupant_hit.position)
		if distance <= closest or (_is_own_vehicle(occupant, body)
				and _clear_shot_to(owner, from, occupant_hit.position, body as CollisionObject3D)):
			hit = occupant_hit
			closest = distance
	for node in owner.get_tree().get_nodes_in_group(&"humanoid_hit_visual"):
		var visual := node as Visual
		var actor := visual.get_parent() as CharacterBody3D
		if actor == owner or not actor.is_visible_in_tree() or (actor.collision_layer & (2 | 4 | 16)) == 0:
			continue
		var center := visual.head_hit_center()
		var radius := visual.head_hit_radius()
		if Geometry3D.get_closest_point_to_segment(center, from, to).distance_squared_to(center) > radius * radius:
			continue
		var health := actor.get_node_or_null("Health") as Health
		if health == null or not health.accepts_damage() \
				or (actor.is_in_group(&"story_contacts") and not health.is_in_group(&"story_damage_policy")):
			continue
		var head_hit := Geometry3D.segment_intersects_sphere(from, to, center, radius)
		if head_hit.is_empty():
			continue
		var distance := from.distance_to(head_hit[0])
		# The broad movement capsule can stick out in front of its own head.
		if distance > closest:
			var same_vehicle := _is_own_vehicle(actor, body)
			var same_actor: bool = actor == body or hit.get("collider") == actor
			if not same_vehicle and (not same_actor or distance > closest + 0.40):
				continue
			var envelope := body as CollisionObject3D if same_vehicle else actor as CollisionObject3D
			if not _clear_shot_to(owner, from, head_hit[0], envelope):
				continue
		hit = {"collider": actor, "position": head_hit[0], "normal": head_hit[1], "headshot": true}
		closest = distance
		body = null
	return hit


func _is_own_vehicle(actor: CharacterBody3D, collider: Node3D) -> bool:
	return collider != null and actor.has_method(&"vehicle_body") and actor.call(&"vehicle_body") == collider


func _clear_shot_to(owner: CharacterBody3D, from: Vector3, to: Vector3, envelope: CollisionObject3D) -> bool:
	var cover := PhysicsRayQueryParameters3D.create(from, to, 1 | 2 | 4 | 8,
			[owner.get_rid(), envelope.get_rid()])
	return owner.get_world_3d().direct_space_state.intersect_ray(cover).is_empty()


func _ray(owner: CharacterBody3D, from: Vector3, to: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to, 1 | 2 | 4 | 8, [owner.get_rid()])
	query.hit_from_inside = true
	return owner.get_world_3d().direct_space_state.intersect_ray(query)
