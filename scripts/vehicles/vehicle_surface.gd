extends RefCounted

enum Kind { COBBLE, DIRT, MUD, GRASS, SAND, WOOD, SNOW, ICE, STONE }

const NAMES := ["Брусчатка", "Грунт", "Грязь", "Трава", "Песок", "Дерево", "Снег", "Лёд", "Камень"]
# Relative grip, rolling drag, braking bite and vibration.
const PROPERTIES := [
	Vector4(1.0, 1.0, 1.0, 0.72), Vector4(0.82, 1.6, 0.93, 0.38),
	Vector4(0.53, 5.2, 0.68, 0.24), Vector4(0.72, 2.5, 0.78, 0.36),
	Vector4(0.65, 5.0, 0.76, 0.22), Vector4(0.94, 0.8, 0.95, 0.57),
	Vector4(0.45, 2.8, 0.66, 0.26), Vector4(0.23, 0.6, 0.49, 0.08),
	Vector4(1.06, 0.87, 1.03, 0.22),
]
const WET_GRIP := [0.61, 0.65, 0.59, 0.61, 0.89, 0.52, 0.79, 0.85, 0.61]


static func identify(body: Node) -> Kind:
	if body.has_meta(&"road_surface"):
		return clampi(int(body.get_meta(&"road_surface")), 0, NAMES.size() - 1) as Kind
	var label := String(body.name).to_lower()
	if "timber" in label or "plank" in label:
		return Kind.WOOD
	if "lawn" in label or "grass" in label:
		return Kind.GRASS
	if "mud" in label:
		return Kind.MUD
	if "gravel" in label or "dirt" in label or "groundcollision" in label:
		return Kind.DIRT
	if "sand" in label:
		return Kind.SAND
	if "sidewalk" in label or "footway" in label or "quay" in label:
		return Kind.STONE
	return Kind.COBBLE


static func sample(kind: Kind, wetness: float) -> Vector4:
	var values: Vector4 = PROPERTIES[kind]
	values.x *= lerpf(1.0, WET_GRIP[kind], wetness)
	values.y *= 1.0 + wetness * (1.3 if kind in [Kind.DIRT, Kind.MUD, Kind.GRASS] else 0.06)
	values.z *= lerpf(1.0, 0.86, wetness)
	if kind == Kind.DIRT:
		var soaked := smoothstep(0.62, 1.0, wetness)
		var mud: Vector4 = PROPERTIES[Kind.MUD]
		mud.x *= lerpf(1.0, WET_GRIP[Kind.MUD], wetness)
		values = values.lerp(mud, soaked * 0.75)
	return values
