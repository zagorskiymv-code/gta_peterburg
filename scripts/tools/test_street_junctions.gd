extends SceneTree
## Check the actual district's first static ground collider, not authored path metadata.

var failures := 0
var checks := 0
var space: PhysicsDirectSpaceState3D

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	if change_scene_to_file("res://scenes/world/petersburg_district.tscn") != OK:
		quit(1)
		return
	await scene_changed
	await physics_frame
	space = current_scene.get_world_3d().direct_space_state
	for lane in [[98.0,"EastQuayLane"],[149.0,"GardenLane"],[193.0,"WorkshopLane"]]:
		for z in [-33.5,-20.5]:
			for offset in [-1.0,0.0,1.0]:
				_ground(Vector2(lane[0] + offset,z), lane[1], 0.006)
		for z in [-27.0,51.0]:
			_ground(Vector2(lane[0],z), "CrossStreetContinuation" if z < 0 else "SouthQuarterStreet", 0.006)
	for x in [-9.0,-6.0,-2.0,0.0,2.0,6.0,9.0]:
		_ground(Vector2(x,-27), "CrossStreet", 0)
	_ground(Vector2(-9,-96), "IsaacCrossStreet", 0.01)
	_ground(Vector2(9,-121), "AdmiraltyCrossStreet", 0.0)
	_ground(Vector2(-9,-103), "BypassRoad", 0.043)
	_ground(Vector2(2,-103), "NevskyRoad", 0.045)
	# The Palace lane crosses the bent avenue diagonally, so probe the
	# two true edges rather than assuming a constant centerline X.
	var avenue := current_scene.get_node("NevskyProspekt/Avenue")
	var points: PackedVector3Array = avenue.get_meta(&"route_points")
	for i in points.size() - 1:
		if points[i].z >= -186.0 and points[i + 1].z < -186.0:
			var a := points[i]
			var b := points[i + 1]
			var axis := a.direction_to(b)
			var at := a.lerp(b, inverse_lerp(a.z, b.z, -186.0))
			var dx := 9.0 / absf(axis.z)
			for side: float in [-1,1]:
				var curb := Vector2(at.x + side * dx,-186.0)
				if curb.x <= -8.5:
					_ground(curb, "WestPalaceLane", 0.0)
				else:
					_ground(curb, "PalaceApproach", 0.01)
			break
	_ground(Vector2(-56,-191), "MarketStreet", 0.025)
	_ground(Vector2(-38,-204), "PalaceWestStreet", 0.025)
	_ground(Vector2(-57,-33), "WestStreet", 0)
	_ground(Vector2(-66,-265), "RentalServiceLane", 0.025)
	_ground(Vector2(-5.5,68), "SouthernCrossStreet", 0)
	_ground(Vector2(5.5,68), "SouthCrossStreetWest", 0.043)
	_ground(Vector2(-57,1.3), "WestStreet", 0)
	_ground(Vector2(-29,24.5), "Lane", 0)
	_ground(Vector2(71,40), "EastBankCarriageway", 0.043)
	_ground(Vector2(66.2,-26), "OuterBankStreet", 0)
	# Dry pedestrian and ramp controls: cutting roads cannot remove safe walkways.
	# Workshop frontages, their carriageway and the printworks return.
	for z in [-33.5, -20.5]:
		_ground(Vector2(195,z), "WorkshopLane", 0.006)
	for z in [-50.0, 16.0]:
		_ground(Vector2(194.6,z), "WorkshopFootway", 0.045)
		_ground(Vector2(192.5,z), "WorkshopLane", 0.006)
	for x in [156.0, 175.0, 188.0]:
		_ground(Vector2(x,43), "Sidewalk", 0.045)
		_ground(Vector2(x,46), "Sidewalk", 0.045)
		_ground(Vector2(x,48), "SouthQuarterStreet", 0.006)
	_ground(Vector2(190,56), "SouthStreetWalk", 0.031)
	_ground(Vector2(119,-33.5), "Sidewalk", 0.045)
	_ground(Vector2(-5.5,62), "SouthWalkWest", 0.065)
	_ground(Vector2(-5.5,74), "SouthWalkWest", 0.065)
	_ground(Vector2(67,40), "EastFootbridgeApproach", 0.044)
	_ground(Vector2(4.75,68), "SouthCrossStreetWest", 0.0215)
	print("STREET JUNCTIONS: %d probes, %d failures" % [checks,failures])
	quit(1 if failures else 0)

func _ground(p: Vector2, prefix: String, height: float) -> void:
	checks += 1
	var ray := PhysicsRayQueryParameters3D.create(Vector3(p.x,0.3,p.y),Vector3(p.x,-0.18,p.y),1)
	var hit := space.intersect_ray(ray)
	if hit.is_empty() or not String(hit.collider.name).begins_with(prefix) or absf(hit.position.y-height) > 0.003:
		failures += 1
		printerr("junction ",p," expected ",prefix," @",height," got ",
				"no ground" if hit.is_empty() else str(hit.collider.get_path()) + " @" + str(hit.position.y))
