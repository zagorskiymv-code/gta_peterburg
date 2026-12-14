extends SceneTree

## godot --headless --path . --fixed-fps 60 --script res://scripts/tools/test_eastern_street_journey.gd
## One continuous trip in the shipping world, from behind the former boarded
## gate on Millionnaya, around the residential streets and into the prison hall.
## No teleport after setup, no jump, no forced velocities and no collision edits.
const Player := preload("res://scripts/player/player_controller.gd")
const ORIGIN := Vector3(61.0, 0.25, -251.4)
const STOPS := [
	["beyond the old gate", Vector2(97, -251.4)],
	["housing crossroads", Vector2(126, -251.4)],
	["eastern corner", Vector2(193, -251.4)],
	["south street", Vector2(193, -186)],
	["prison frontage", Vector2(158, -186)],
	["open gate", Vector2(158, -194)],
	["exercise yard", Vector2(158, -201)],
	["east wing approach", Vector2(169.9, -201)],
	["public hall entrance", Vector2(169.9, -209.4)],
	["inside the prison", Vector2(169.9, -213.5)],
]
var hero: Player
var travelled := 0.0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/world_scene"))
	await scene_changed
	hero = current_scene.get_node("PlayerSpawn/Player") as Player
	await physics_frame
	hero.global_position = ORIGIN
	for i in 45:
		await physics_frame
	if not hero.is_on_floor():
		push_error("Unsupported Millionnaya starting point: %s support=%s" % [hero.global_position, _floor_name()])
		quit(1)
		return
	Input.action_press(&"move_forward")
	Input.action_press(&"sprint")
	var successes := 0
	for entry in STOPS:
		var target: Vector2 = entry[1]
		var ok := await _walk(target)
		print("EAST JOURNEY: ", entry[0], " position=", hero.global_position,
				" floor=", _floor_name(), " ok=", ok)
		if not ok:
			break
		successes += 1
	Input.action_release(&"move_forward")
	Input.action_release(&"sprint")
	print("EAST STREET JOURNEY: %d/%d checkpoints, %.1f m" % [successes, STOPS.size(), travelled])
	var features := _check_new_street() if successes == STOPS.size() else false
	quit(0 if successes == STOPS.size() and features else 1)

func _walk(target: Vector2) -> bool:
	var start := Vector2(hero.global_position.x, hero.global_position.z)
	var budget := ceili((start.distance_to(target) / Player.SPRINT_SPEED + 3.0) * Engine.physics_ticks_per_second)
	for tick in budget:
		var before := hero.global_position
		var delta := target - Vector2(before.x, before.z)
		if delta.length() < 0.29 and hero.is_on_floor() and not _floor_name().is_empty():
			return true
		hero.camera_yaw = atan2(-delta.x, -delta.y)
		hero._update_camera_pivot()
		await physics_frame
		var step := before.distance_to(hero.global_position)
		# A void + automatic recovery to spawn must not look like a connection.
		if hero.is_dead or hero.global_position.y < -0.22 or step > 0.45:
			return false
		travelled += step
	return false

func _floor_name() -> String:
	var p := hero.global_position
	var ray := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.25, p - Vector3.UP * 0.5, 1)
	var hit := hero.get_world_3d().direct_space_state.intersect_ray(ray)
	return str(hit.collider.name) if not hit.is_empty() else ""


# Exercise integration, not a local reindex: the production scene has already
# built its lamp grid and streamed soldiers while the observer walked there.
func _check_new_street() -> bool:
	var city_lights := current_scene.get_node("Lighting")
	var batch := city_lights.get_node_or_null("DistantGasMantles") as MultiMeshInstance3D
	if not batch or not batch.multimesh:
		return false
	var all := get_nodes_in_group(&"district_lamp")
	var east := 0
	var indexed := 0
	for lamp: Node3D in all:
		var p := lamp.global_position
		if p.x <= 89.65 or p.z < -280 or p.z > -173:
			continue
		east += 1
		var cell: Vector2i = city_lights._lamp_cell(p)
		var sites: PackedVector3Array = city_lights._street_lamp_cells.get(cell, PackedVector3Array())
		if sites.has(p) and batch.multimesh.custom_aabb.has_point(batch.to_local(p)):
			indexed += 1
	var guards_yard := 0
	var guards_indoor := 0
	for guard: Node3D in get_nodes_in_group(&"east_prison_guards"):
		if not guard.is_visible_in_tree() or not guard.can_process():
			continue
		if guard.is_in_group(&"east_prison_yard_guards"):
			guards_yard += 1
		if guard.is_in_group(&"east_prison_interior_guards"):
			guards_indoor += 1
	city_lights.restore_city_time(23 * 60)
	var on_at_night := batch.visible
	city_lights.restore_city_time(12 * 60)
	var off_at_noon := not batch.visible
	print("EAST INTEGRATION: lamps ", indexed, "/", east, " of ", all.size(),
			", night/day=", on_at_night, "/", off_at_noon, "; visible active guards yard/inside=", guards_yard, "/", guards_indoor)
	return east >= 4 and indexed == east and all.size() == batch.multimesh.instance_count and on_at_night and off_at_noon and guards_yard >= 2 and guards_indoor >= 1
