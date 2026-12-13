class_name HumanAppearance
extends RefCounted

## Anatomy and pigmentation are derived only at spawn, never from a LOD,
## transient instance ID, RNG stream or a world-space position.
## Keep a fixed casting vocabulary; Wardrobe preloads Visual, so preloading
## Wardrobe here would form a cycle.
enum Role { DEFAULT, FROCK_COAT, OVERCOAT, LADY_IN_DRESS, LADY_IN_CAPE, SENTRY, PATROLMAN,
	WORKER, MERCHANT, CLERK, TOWNSWOMAN, ELDER, VENDOR, COACHMAN }

# Shoulder breadth, rib-cage width, trunk depth, forearm/upper-arm reach.
const BODIES := [
	Vector4(1.00, 1.00, 1.00, 1.00), # medium
	Vector4(.952, .918, .912, 1.047), # spare, long-limbed
	Vector4(1.112, 1.058, 1.033, 1.015), # broad shoulders
	Vector4(1.098, 1.121, 1.158, .972), # corpulent
	Vector4(1.022, .960, .943, 1.037), # wiry
	Vector4(.988, 1.041, 1.088, .969), # compact
	Vector4(.968, .934, .974, .968), # narrow fitted bodice
	Vector4(1.029, 1.066, 1.102, .983), # fuller fitted bodice
]
# Stature multiplier; hip width; relative weight; neutral forward head carriage in m.
const STATURE := [
	Vector4(1.000, 1.000, 1.00, .000), Vector4(1.034, .946, .86, .007),
	Vector4(1.022, 1.035, 1.13, .001), Vector4(.995, 1.101, 1.26, .010),
	Vector4(1.011, .966, .92, .004), Vector4(.962, 1.044, 1.08, .012),
	Vector4(1.009, 1.006, .85, .002), Vector4(.993, 1.091, 1.02, .004),
]
const IRIS := [Color("#4b382b"), Color("#617a8b"), Color("#786046"),
	Color("#616449"), Color("#425c63"), Color("#708076")]
const HAIR := [Color("#422f23"), Color("#664435"), Color("#38302a"), Color("#755443"),
	Color("#54392f"), Color("#816448")]
const SKIN := [Color("#b47d61"), Color("#c79478"), Color("#c48c6f"), Color("#a97558"),
	Color("#d7a489"), Color("#b68c71")]

var seed_value: int
var face_id: int
var build_id: int
var age: int
var skin: Color
var hair: Color
var iris: Color
var feminine: bool
var beard: bool
var moustache: bool
var height_scale: float
var relative_mass: float


static func create(profile: int, complexion: Color, hair_color: Color, portrait_seed: int,
		outfit: int) -> HumanAppearance:
	# A launch after a pull can precede the editor scan that registers HumanAppearance.
	var person := new()
	person.seed_value = portrait_seed
	person.feminine = outfit in [Role.LADY_IN_DRESS, Role.LADY_IN_CAPE, Role.TOWNSWOMAN]
	# Preserve authored story contacts when their seed is deliberately omitted.
	var story := portrait_seed == 0
	var pick := hash(Vector2i(portrait_seed, 1899 + outfit))
	person.face_id = posmod(profile, 24) if story else posmod(pick, 24)
	if person.feminine:
		person.face_id = 24 + posmod(pick, 8)
	var build := posmod(pick >> 6, 6)
	if person.feminine:
		build = 6 + (build % 2)
	elif story:
		build = 0
	elif outfit in [Role.MERCHANT, Role.OVERCOAT]:
		build = [0, 2, 3, 3, 5, 5][build]
	elif outfit in [Role.SENTRY, Role.PATROLMAN]:
		build = [0, 0, 2, 2, 4, 5][build]
	elif outfit in [Role.CLERK, Role.ELDER]:
		build = [0, 1, 1, 4, 4, 5][build]
	person.build_id = build
	person.height_scale = 1.0 if story else STATURE[build].x * (1.0 + (posmod(pick >> 10, 3) - 1) * .009)
	person.relative_mass = STATURE[build].z * person.height_scale
	person.age = [22, 34, 46, 58][posmod(pick >> 13, 4)]
	if person.feminine:
		person.age = [22, 34, 34, 46][posmod(pick >> 13, 4)]
	elif outfit == Role.ELDER:
		person.age = 68 if pick & 64 else 76
	elif story and profile == 10:
		person.age = 58
	elif outfit in [Role.SENTRY, Role.CLERK]:
		person.age = [22, 34, 34, 46][posmod(pick >> 13, 4)]
	person.iris = IRIS[posmod(pick >> 16, IRIS.size())]
	person.skin = complexion if story else SKIN[posmod(pick >> 20, SKIN.size())]
	person.hair = hair_color if story else HAIR[posmod(pick >> 24, HAIR.size())]
	if person.feminine and not story:
		person.skin = [Color("#cf987a"), Color("#cf9e89"), Color("#dfa78c"), Color("#bc8a73")][posmod(pick >> 20, 4)]
	if person.age >= 58 and not story:
		person.hair = person.hair.lerp(Color("#b3aaa0"), .40 if person.age == 58 else .74)
	person.beard = not person.feminine and (outfit == Role.ELDER or (story and profile == 10)
			or (not story and person.age >= 34 and (pick >> 27) % 4 == 0 and outfit != Role.SENTRY))
	person.moustache = not person.feminine and (person.beard or outfit in [Role.SENTRY, Role.PATROLMAN]
			or profile == 10 or (person.age >= 34 and pick & 256 != 0))
	return person


## Retarget the *actual* cut and its trims before binding. Do not anisotropically
## scale the entire actor (which also deforms the face, foot path and headgear).
## Leg proportions remain in the analytic IK frame; world length follows stature.
func fit(visual: Node3D) -> void:
	var cut: Vector4 = BODIES[build_id]
	var stature: Vector4 = STATURE[build_id]
	visual.scale *= height_scale
	if not visual.head.get_node("BowlerBrim").visible and not visual.head.has_node("CapCrown"):
		var head = preload("res://scripts/player/character_head.gd")
		visual.head.get_node("Hair").mesh = head.portrait(face_id).hair
	visual.head.position.z -= stature.w + (.010 if age > 60 else 0.0)
	for child in visual.upper_body.get_children():
		if not child is MeshInstance3D:
			continue
		var part := child as MeshInstance3D
		var size := Vector3(cut.y, 1.0, cut.z)
		if part.name == &"CoatHem":
			size.x = maxf(size.x, 1.)
			size.z = maxf(size.z, 1.)
		part.position *= size
		part.basis = part.basis.scaled(size)
	for part_name: String in ["CoatSkirts", "GoredSkirt"]:
		var skirt := visual.body.get_node_or_null(part_name) as MeshInstance3D
		if skirt:
			# The common trouser block and boots are fixed in the IK frame.
			# Keep the slim coat clear of that same seat and leave hand room on
			# broad builds; floor-length gored skirts keep their original fit.
			var ease := Vector3(stature.y, 1., cut.z)
			if part_name == "CoatSkirts":
				ease.x = clampf(ease.x, 1., 1.035)
				ease.z = maxf(ease.z, 1.)
			skirt.basis = skirt.basis.scaled(ease)
	for arm: Node3D in visual.arms:
		arm.position.x *= cut.x
		arm.scale = Vector3(lerpf(cut.y, 1., .35), cut.w, lerpf(cut.z, 1., .40))
