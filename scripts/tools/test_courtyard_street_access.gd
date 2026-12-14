extends SceneTree

## godot --headless --path . --fixed-fps 60 --script res://scripts/tools/test_courtyard_street_access.gd
## Exercise the real hero's input, capsule, curb step and slide in the built world.
## A courtyard floor/threshold is not a pass: reach an existing public surface.
const Player := preload("res://scripts/player/player_controller.gd")
const PUBLIC_SURFACES := {
	"LindenFountainCourt": "SidewalkCollision2",
	"OrangeryLodgings": "GardenLaneCollision2",
	"EastGardenStreetCourt": "SouthStreetWalkCollision",
	"CompositorsCourt": "SouthStreetWalkCollision2",
	"CustodiansQuayCourt": "CrossStreetFlagstonesCollision8",
	"OuterRowCourt": "EastBankCarriagewayCollision",
	"SouthQuayCourt": "EastBankCarriagewayCollision",
	"SouthernCornerCourt": "SouthWalkEastCollision",
	"NorthMerchantCourt": "NevskySidewalksCollision",
	"NorthernQuayCourt": "NorthernQuayStreetCollision",
	"MillionnayaLaneCourt": "NorthernQuayStreetCollision",
	"WestBoundaryCourt": "AdmiraltyAxialWalkCollision",
	"AdmiraltyCrossCourt": "BypassSidewalksCollision",
	"IsaacGardenLaneCourt": "NevskySidewalksCollision",
	"PalaceServiceCourt": "GravelWalkCollision",
	"BindersCourt": "QuarterFootwayCollision",
	"JoinersCourt": "QuarterFootwayCollision",
	"DyersCourt": "QuarterFootwayCollision",
	"CartersCourt": "QuarterFootwayCollision",
}

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/world_scene"))
	await scene_changed
	await physics_frame
	await physics_frame
	var hero := current_scene.get_node("PlayerSpawn/Player") as Player
	var space := hero.get_world_3d().direct_space_state
	# Remove transient traffic from a test of static street access. Leave all
	# buildings, passages, terrain, curbs, railings and scenery collidable.
	hero.collision_mask = 1
	hero.set_physics_process(false)
	var reached := {}
	for item in get_nodes_in_group(&"perimeter_courtyards"):
		var block := item as Node3D
		if not current_scene.is_ancestor_of(block):
			continue
		var gate: Vector2 = block.get_meta(&"court_gate_inner")
		var outward: Vector2 = block.get_meta(&"court_gate_outward")
		var inside := gate - outward * 0.8
		hero.global_position = block.to_global(Vector3(inside.x, 0.08, inside.y))
		hero.velocity = Vector3.ZERO
		for i in 12:
			await physics_frame
			hero._physics_process(1.0 / Engine.physics_ticks_per_second)
		var heading := (block.global_basis * Vector3(outward.x, 0.0, outward.y)).normalized()
		hero.camera_yaw = atan2(-heading.x, -heading.z)
		hero.character_visual.global_rotation.y = hero.camera_yaw
		Input.action_press(&"move_forward")
		Input.action_press(&"sprint")
		var travel := 0.0
		var last := hero.global_position
		var public_floor := ""
		var on_public_ticks := 0
		for i in 440:
			await physics_frame
			# The western quay has an actual historic iron parapet. Take the
			# paved corner towards Admiralty rather than crossing that fence.
			if block.name == &"WestBoundaryCourt" and hero.global_position.z > -261.0:
				hero.camera_yaw = -PI * 0.5
			hero._physics_process(1.0 / Engine.physics_ticks_per_second)
			var pos := hero.global_position
			travel += pos.distance_to(last)
			last = pos
			var foot := space.intersect_ray(PhysicsRayQueryParameters3D.create(
					pos + Vector3.UP * 0.35, pos - Vector3.UP * 0.45, 1))
			if not foot.is_empty() and not block.is_ancestor_of(foot.collider):
				public_floor = str(foot.collider.name)
			else:
				public_floor = ""
			if hero.is_on_floor() and public_floor == PUBLIC_SURFACES.get(str(block.name), "<missing>"):
				on_public_ticks += 1
				# Six supported steps ensure that a single ray at the edge of a
				# potentially unreachable sidewalk cannot count as a success.
				if on_public_ticks >= 6:
					reached[str(block.name)] = true
					break
			else:
				on_public_ticks = 0
		Input.action_release(&"move_forward")
		Input.action_release(&"sprint")
		print("HERO_WALK ", block.name, " to=", public_floor, " end=", hero.global_position,
				" metres=", snappedf(travel,0.01), " pass=", reached.has(str(block.name)))
	print("COURTYARD STREET ACCESS: ", reached.size(), "/", PUBLIC_SURFACES.size(), " public routes")
	quit(0 if reached.size() == PUBLIC_SURFACES.size() else 1)
