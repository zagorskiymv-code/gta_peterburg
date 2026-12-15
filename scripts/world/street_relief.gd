@tool
extends RefCounted

const Geometry := preload("res://scripts/world/district_geometry.gd")

# Longitudinal stations (world X or Z) and crest height in metres. Leave
# level landings at crossings, gates and the canal bridge approaches.
const RISES := {
	"MainSouth": [Vector3(32, 63, 0.43)],
	"CrossStreet": [Vector3(-53, -33, 0.32), Vector3(-25, -10, 0.22), Vector3(9, 36, 0.48)],
	"Lane": [Vector3(-18, 21, 0.29)],
	"WestStreet": [Vector3(-86, -36, 0.31), Vector3(32, 64, 0.3)],
	"NorthernQuayStreet": [Vector3(-177, -128, 0.32)],
	"CrossStreetContinuation": [Vector3(103, 144, 0.59), Vector3(154, 190, 0.47)],
	"SouthQuarterStreet": [Vector3(104, 144, 0.33), Vector3(154, 190, 0.3)],
	"GardenLane": [Vector3(-76, -36, 0.39), Vector3(-18, 42, 0.46)],
	"EastQuayLane": [Vector3(-18, 42, 0.42)],
}


static func rise(station: float, spans: Array) -> float:
	for span: Vector3 in spans:
		if station > span.x and station < span.y:
			var t := inverse_lerp(span.x, span.y, station)
			return span.z * (0.5 - 0.5 * cos(TAU * t))
	return 0.0


static func build(parent: Node3D, label: String, bounds: Rect2, grade: float, paving: Material) -> bool:
	if not RISES.has(label):
		return false
	var along := bounds.size.max_axis_index()
	var across := 1 - along
	var spans: Array = RISES[label].filter(func(span: Vector3) -> bool:
		return span.x >= bounds.position[along] and span.y <= bounds.end[along])
	if spans.is_empty():
		return false
	var half := bounds.size[across] * 0.5
	var center := bounds.get_center()[across]
	var shoulder := half - (1.0 if label == "SouthQuarterStreet" else 0.5)
	var crown := minf(shoulder - 1.2, minf(half * 0.58, 2.6))
	var elevation := func(point: Vector2) -> float:
		var offset := absf(point[across] - center)
		# A broad running surface and a flat gutter at the existing kerb.
		return grade + rise(point[along], spans) * (1.0 - smoothstep(crown, shoulder, offset))
	var segments := Vector2i(bounds.size.ceil())
	segments[across] *= 2
	var road := Geometry.graded_surface(parent, label, bounds, segments, elevation, paving)
	road.add_to_group(&"graded_roads")
	road.set_meta(&"base_grade", grade)
	road.mesh.set_meta(&"rectangular_road", true)
	return true


# Local garden coordinates. Blend the knoll into the stone edging on all
# four sides and return the same sampler for the tree and shrub roots.
static func lawn(parent: Node3D, label: String, center: Vector2, size: Vector2,
		base: float, grass: Material) -> Callable:
	var height := minf(0.65, size[size.min_axis_index()] * 0.09)
	var elevation := func(point: Vector2) -> float:
		var uv := (point - center) / size
		var mound := cos(PI * uv.x) * cos(PI * uv.y)
		return base + height * mound * mound * (1.0 + 0.3 * sin(center.y + uv.x * 6.0))
	Geometry.graded_surface(parent, label, Rect2(center - size * 0.5, size),
			Vector2i((size * 2.0).ceil()), elevation, grass)
	return elevation
