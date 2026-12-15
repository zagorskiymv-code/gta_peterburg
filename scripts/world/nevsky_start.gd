extends RefCounted

const Geometry = preload("res://scripts/world/district_geometry.gd")
const Surfaces = preload("res://scripts/world/district_surfaces.gd")
const Racer = preload("res://scenes/vehicles/racer_1899.tscn")
const Bench = preload("res://scenes/world/props/wooden_bench.tscn")
const Period = preload("res://scripts/ui/period_theme.gd")

# Beginning of Nevsky by the Admiralty, in the surveyed capital's coordinates.
const ORIGIN := Vector3(-175, 0, -479.385)
const YAW := -1.7976


static func build(world: Node3D, fleet: Node3D) -> Marker3D:
	var court := Geometry.group(world, "AdmiraltyMotorStand", ORIGIN)
	court.rotation.y = YAW
	var granite := Surfaces.make(Color("#9e9387"), Surfaces.Finish.CUT_STONE)
	var timber := Surfaces.make(Color("#4b584e"), Surfaces.Finish.WOOD)
	var brass := Surfaces.make(Color("#b28c52"), Surfaces.Finish.BRONZE)

	# Inset paving and fixtures at the outer edge leave a clear walking strip.
	Geometry.box(court, "GraniteApron", Vector3(11.45, 0.091, 0), Vector3(3.6, 0.045, 14), world.flagstone)
	for station in range(-6, 7):
		Geometry.box(court, "PavingJoint", Vector3(11.45, 0.1143, station),
				Vector3(3.6, 0.002, 0.025), granite)
	var iron := Geometry.solid_material(Color("#383e38"))
	for z: float in [-5.9, 5.9]:
		Geometry.box(court, "KerbPost", Vector3(9.84, 0.38, z), Vector3(0.2, 0.63, 0.2), iron, true)
		Geometry.box(court, "KerbPostCap", Vector3(9.84, 0.73, z), Vector3(0.23, 0.09, 0.23), brass)
	for end in [-1, 1]:
		Geometry.box(court, "PavingBorder", Vector3(11.45, 0.115, end * 6.85),
				Vector3(3.6, 0.018, 0.22), brass)
		var z: float = end * 5.2
		Geometry.box(court, "PostPlinth", Vector3(12.85, 0.24, z), Vector3(0.39, 0.27, 0.39), granite, true)
		Geometry.box(court, "CastIronPost", Vector3(12.85, 0.67, z), Vector3(0.14, 0.72, 0.14), timber, true)
		Geometry.box(court, "PostCap", Vector3(12.85, 1.06, z), Vector3(0.22, 0.12, 0.22), brass)

	var bench := Bench.instantiate() as Node3D
	bench.position = Vector3(12.75, 0.105, 2.7)
	bench.rotation.y = -PI * 0.5
	court.add_child(bench)

	var sign_at := Vector3(12.8, 1.64, -5.2)
	Geometry.box(court, "SignPole", sign_at - Vector3.UP * 0.69, Vector3(0.11, 1.49, 0.11), timber, true)
	Geometry.box(court, "MotorStandSign", sign_at, Vector3(0.11, 0.52, 1.66), timber)
	var sign := Label3D.new()
	sign.text = "МОТОРНЫЕ ЭКИПАЖИ"
	sign.font = Period.typeface()
	sign.font_size = 48
	sign.pixel_size = 0.0019
	sign.modulate = Color("#eed6a3")
	sign.rotation.y = -PI * 0.5
	sign.position = sign_at - Vector3.RIGHT * 0.063
	court.add_child(sign)

	_park(fleet, "AdmiraltyRacer", court.to_global(Vector3(7.85, 0.086, -3.2)), YAW, 1)
	_park(fleet, "NevskyEastRacer", Vector3(132.22, 0.086, -400.38), YAW, 3)
	_park(fleet, "IslandRacer", Vector3(-398.6, 0.086, -566.85), -1.17, 4)

	var start := Marker3D.new()
	start.name = "FreePlayStart"
	start.position = Vector3(10.95, 0.17, 0.35)
	# Frame the parked racer and the view down the avenue from the pavement.
	start.rotation.y = 0.57
	court.add_child(start)
	return start


static func _park(fleet: Node3D, label: String, site: Vector3, yaw: float, color_index: int) -> void:
	var car := Racer.instantiate()
	car.name = label
	car.position = fleet.to_local(site)
	car.rotation.y = yaw
	car.paint = color_index
	fleet.add_child(car)
