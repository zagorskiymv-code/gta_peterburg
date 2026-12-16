extends Node3D

const GameAudio = preload("res://scripts/audio/audio_manager.gd")

signal saddle_pose_changed(pose: Transform3D)

const G = preload("res://scripts/world/district_geometry.gd")
const Anatomy = preload("res://scripts/vehicles/horse_anatomy.gd")
const HorseRig = preload("res://scripts/vehicles/horse_rig.gd")
const HorseStride = preload("res://scripts/vehicles/horse_stride.gd")
const CoatSurface = preload("res://materials/characters/animal_coat.gdshader")
const FurAtlas := preload("res://resources/textures/characters/fur_albedo.png")
const COATS := ["#774832", "#a1502b", "#2e2826", "#b4b4aa", "#c39453"]
const MANES := ["#33241f", "#6a3325", "#21201e", "#726c64", "#e0c494"]
const UPPER := 0.655
const RIDER_SEAT := Vector3(0, 1.74, -0.08)

static var _head_mesh: ArrayMesh
static var _hoof_mesh: ArrayMesh
static var _noseband: ArrayMesh
static var _backstrap: ArrayMesh
static var _blanket: ArrayMesh
static var _saddle: ArrayMesh

var coat_index := 0
var harnessed := false
var saddled := false
var head: Node3D
var _tail: Node3D
var _trunk: Node3D
var _legs: Array[Node3D] = []
var _knees: Array[Node3D] = []
var _fetlocks: Array[Node3D] = []
var _hooves: Array[Node3D] = []
var _bit_attachments: Array[Marker3D] = []
var _shaft_attachments: Array[Marker3D] = []
var _hoof_support := [false, false, false, false]
var _hoof_tracking := false
var _rest_pose_ready := false
var _breath_time := 0.0
var _call_delay := 0.0
var _phase := 0.0
var _idle := 0.0
var _gait := 0.0
var _canter := 0.0
var _trot := 0.0
var _stride := HorseStride.new()
var _rig: HorseRig
static var _dark := G.solid_material(Color("#302821"))
static var _brass := G.solid_material(Color("#b48855"))
static var _bit_ring: TorusMesh
static var _collar: TorusMesh
static var _coat_palettes: Dictionary[int, Array] = {}


func _ready() -> void:
	_call_delay = GameAudio.instance.rng.randf_range(22.0, 78.0)
	if _bit_ring == null:
		_dark.roughness = 0.64
		_brass.metallic = 0.68
		_brass.roughness = 0.51
		_bit_ring = TorusMesh.new()
		_bit_ring.inner_radius = 0.020
		_bit_ring.outer_radius = 0.034
		_bit_ring.rings = 12
		_bit_ring.ring_segments = 4
		_head_mesh = Anatomy.head()
		_hoof_mesh = Anatomy.hoof()
		_noseband = Anatomy.noseband()
		_backstrap = Anatomy.backstrap()
		_collar = TorusMesh.new()
		_collar.inner_radius = 0.37
		_collar.outer_radius = 0.48
		_collar.rings = 20
		_collar.ring_segments = 6
	var palette := _palette(coat_index)
	_trunk = G.group(self, "Trunk")
	head = G.group(_trunk, "Head", Vector3(0, 1.96, -0.92))
	G.mesh_part(head, "HeadAndJaw", Vector3.ZERO, _head_mesh, palette[3])
	_tail = G.group(_trunk, "TailBase", Vector3(0, 1.52, 0.91))
	for fore in [true, false]:
		for side in [-1.0, 1.0]:
			_leg(Vector3(side * 0.222, 1.27, -0.57 if fore else 0.60), fore)
	if harnessed:
		G.mesh_part(_trunk, "Backstrap", Vector3.ZERO, _backstrap, _dark)
		var breast_collar := G.mesh_part(_trunk, "PaddedHarnessCollar", Vector3(0, 1.52, -0.60), _collar, _dark)
		breast_collar.rotation.x = 0.75
		breast_collar.scale = Vector3(0.57, 0.78, 0.95)
		for side in [-1.0, 1.0]:
			G.box(_trunk, "HarnessBuckle", Vector3(side * 0.344, 1.32, -0.23), Vector3(0.024, 0.052, 0.072), _brass)
			var strap := G.box(head, "Cheekpiece", Vector3(side * 0.137, -0.127, -0.210),
					Vector3(0.021, 0.415, 0.029), _dark)
			strap.rotation = Vector3(0.68, 0, -side * 0.082)
			var ring := G.mesh_part(head, "BitRing", Vector3(side * 0.133, -0.281, -0.335), _bit_ring, _brass)
			ring.rotation.z = PI * 0.5
			var bit := Marker3D.new()
			bit.name = "LeftBitAttachment" if side < 0.0 else "RightBitAttachment"
			bit.position = Vector3(side * 0.13, -0.281, -0.335)
			head.add_child(bit)
			_bit_attachments.append(bit)
			var shaft := Marker3D.new()
			shaft.name = "LeftShaftAttachment" if side < 0.0 else "RightShaftAttachment"
			shaft.position = Vector3(side * 0.34, 1.21, -0.38)
			add_child(shaft)
			_shaft_attachments.append(shaft)
		G.mesh_part(head, "Noseband", Vector3.ZERO, _noseband, _dark)
	if saddled:
		equip_saddle()
	_rig = HorseRig.new()
	_rig.name = "HorseSkeleton"
	add_child(_rig)
	_rig.build(self, palette[0], palette[1], palette[2])
	animate_gait(0.016, 0.0)


static func _palette(index: int) -> Array:
	if _coat_palettes.has(index):
		return _coat_palettes[index]
	var coat := Color(COATS[posmod(index, COATS.size())])
	var mane := Color(MANES[posmod(index, MANES.size())])
	var fur := ShaderMaterial.new()
	fur.shader = CoatSurface
	fur.set_shader_parameter(&"fur_albedo", FurAtlas)
	fur.set_shader_parameter(&"coat_pattern", float(index))
	fur.set_shader_parameter(&"coat", coat)
	fur.set_shader_parameter(&"marking", coat.lightened(0.15))
	fur.set_shader_parameter(&"sheen", 0.27)
	var mane_fur := fur.duplicate() as ShaderMaterial
	mane_fur.set_shader_parameter(&"fur_tile", 3)
	mane_fur.set_shader_parameter(&"coat", mane)
	mane_fur.set_shader_parameter(&"marking", mane)
	var leg_fur := fur.duplicate() as ShaderMaterial
	leg_fur.set_shader_parameter(&"dark_lower_leg", 0.38)
	var face := fur.duplicate() as ShaderMaterial
	face.set_shader_parameter(&"horse_face", true)
	var palette := [fur, mane_fur, leg_fur, face]
	# Nonstandard coat patterns still render, without growing a process-wide cache.
	if index >= 0 and index < COATS.size():
		_coat_palettes[index] = palette
	return palette


func bit_attachment(index: int) -> Marker3D:
	return _bit_attachments[index]


func shaft_attachment(index: int) -> Marker3D:
	return _shaft_attachments[index]


func equip_saddle() -> void:
	saddled = true
	if _trunk == null or _trunk.has_node("Saddle"):
		return
	var blanket := G.solid_material(Color("#69403b"))
	var leather := G.solid_material(Color("#4c3426"))
	if _blanket == null:
		_blanket = Anatomy.blanket()
		_saddle = Anatomy.saddle()
	G.mesh_part(_trunk, "SaddleBlanket", Vector3.ZERO, _blanket, blanket)
	G.mesh_part(_trunk, "Saddle", Vector3.ZERO, _saddle, leather)


func saddle_pose() -> Transform3D:
	return transform * _trunk.transform.translated_local(RIDER_SEAT)


func animate_gait(delta: float, distance: float, fast := false, airborne := false, vertical_speed := 0.0, trotting := false) -> void:
	_idle += delta
	_stride.advance(global_transform, delta, distance, fast, airborne, trotting)
	_phase = _stride.phase
	_gait = _stride.motion
	_trot = _stride.trot
	_canter = _stride.canter
	_pose_trunk(vertical_speed)
	var moving := _stride.moving and not airborne
	var near := GameAudio.instance.audible(global_position, 33.0)
	# A square stance has no stride inputs left to integrate. Keep breathing,
	# tack, head, tail and rig live, and honour any outstanding road probe.
	var reuse := _rest_pose_ready and _stride.settled
	_rest_pose_ready = _stride.settled
	var updated_legs := 0
	for i in _legs.size():
		if reuse and not (near and _stride.feet[i].probe and Engine.is_in_physics_frame()):
			continue
		var rest := Vector3(-0.222 if i % 2 == 0 else 0.222, 0.0, -0.57 if i < 2 else 0.60)
		var foot := _stride.sample(i, rest)
		var planted := foot.planted and not airborne and _stride.airborne == 0.0
		var touch: bool = planted and moving and _hoof_tracking and not _hoof_support[i]
		# Reuse the actual sound contact for the loaded sole. No per-frame ray fan.
		if near and planted and (foot.probe or touch) and Engine.is_in_physics_frame():
			var hit := GameAudio.instance.probe_ground(self, to_global(foot.center))
			foot.probe = false
			foot.ground = INF
			if not hit.is_empty():
				if hit.collider is StaticBody3D and hit.normal.y > 0.65:
					foot.ground = hit.position.y
				if touch:
					GameAudio.instance.play_surface(&"hoof", self, hit.position, hit.collider, _canter * 3.5)
					GameAudio.instance.play_event(&"harness", self, head.global_position, -14.0, &"Animals")
		var floor_offset := 0.0
		if is_finite(foot.ground):
			floor_offset = clampf(foot.ground - global_position.y, -0.18, 0.18)
			floor_offset *= 1.0 - smoothstep(0.0, 0.115, foot.lift)
			# Never pull a swinging leg down to a stale contact on a lower road.
			if not planted:
				floor_offset = maxf(0.0, floor_offset)
		_pose_leg(i, rest, foot, floor_offset, vertical_speed)
		updated_legs |= 1 << i
		_hoof_support[i] = planted
	_hoof_tracking = moving
	_breath_time -= delta
	if near and moving and _breath_time <= 0.0:
		GameAudio.instance.play_event(&"breath", self, head.global_position, -7.0 + _canter * 5.0, &"Animals")
		_breath_time = lerpf(3.2, 1.05, maxf(_canter, _trot * 0.55))
	_call_delay -= delta
	if _call_delay <= 0.0 and not airborne:
		_call_delay = GameAudio.instance.rng.randf_range(54.0, 118.0)
		if near and not fast:
			GameAudio.instance.play_event(&"horse", self, head.global_position)
	_rig.sync_pose(sin(_phase * TAU) * 0.045 * _gait,
			sin(_idle * 2.0 - 0.7) * (0.12 + _gait * 0.14), updated_legs)
	if saddled:
		saddle_pose_changed.emit(saddle_pose())


func _leg(hip: Vector3, fore: bool) -> void:
	var upper := G.group(self, "ForeLeg" if fore else "HindLeg", hip)
	var knee := G.group(upper, "Knee", Vector3.DOWN * UPPER)
	var fetlock := G.group(knee, "Fetlock", Vector3.DOWN * 0.50)
	var hoof := G.group(fetlock, "HoofJoint", Vector3.DOWN * 0.165)
	G.mesh_part(hoof, "Hoof", Vector3.ZERO, _hoof_mesh, _dark).rotation.x = PI * 0.5
	_legs.append(upper)
	_knees.append(knee)
	_fetlocks.append(fetlock)
	_hooves.append(hoof)


func _pose_trunk(vertical_speed: float) -> void:
	var cycle := _phase * TAU
	var stride := _gait * (1.0 - _stride.airborne)
	# At walk the withers and croup alternate; the trot sinks under each
	# diagonal pair. Gallop has one suspension arc, not two even bounces.
	var walk := cos(cycle * 2.0)
	var bounce := lerpf(walk * 0.009, -cos(2.0 * (cycle - 1.32)) * 0.035, _trot)
	bounce = lerpf(bounce, cos(cycle + 0.95) * 0.057, _canter)
	var rock := lerpf(walk * 0.027, 0.0, _trot)
	rock = lerpf(rock, sin(cycle + 0.55) * 0.080, _canter)
	var pitch := rock * stride + clampf(vertical_speed * 0.050, -0.27, 0.28) * _stride.airborne
	var sway := -sin(cycle) * lerpf(0.022, 0.009, _trot) * stride
	var breath := sin(_idle * 2.3 + coat_index) * 0.007
	var turn := Basis(Vector3.RIGHT, pitch)
	# Rotate about the barrel, not about a point on the road two metres below the bit.
	var pivot := Vector3.UP * 1.35
	_trunk.transform = Transform3D(turn, pivot - turn * pivot + Vector3(sway, breath + bounce * stride, 0.0))
	var nod := lerpf(-walk * 0.068, sin(cycle * 2.0) * 0.027, _trot)
	head.rotation.x = sin(_idle * 1.4) * 0.041 + lerpf(nod, -sin(cycle) * 0.071, _canter) * stride
	head.rotation.y = sin(_idle * 0.7) * 0.075 * (1.0 - _gait) - sway * 0.9
	_tail.rotation.y = sin(_idle * 2.4) * 0.18 + sin(cycle - 0.65) * stride * 0.09


func _pose_leg(i: int, rest: Vector3, foot: HorseStride.Step, floor_offset: float, vertical_speed: float) -> void:
	var fore := i < 2
	var pitch := foot.pitch
	var pastern := foot.pastern
	# Rock around the heel on loading and the toe on release, not the joint origin.
	var sole := Vector2(0.057 if pitch >= 0.0 else -0.096, -0.087)
	var pivot := sole - sole.rotated(-pitch)
	var heading := Basis(Vector3.UP, foot.heading * (1.0 - _stride.airborne))
	var target := foot.center + heading * Vector3(0.0, floor_offset + 0.088 + foot.lift + pivot.y, pivot.x)
	if _stride.airborne > 0.0:
		var reaching := smoothstep(-2.2, 2.2, -vertical_speed)
		var tuck := Vector3(0.0, 0.54 if fore else 0.37, lerpf(0.28, -0.42, reaching) if fore else -0.30)
		target = target.lerp(rest + tuck, _stride.airborne)
		pitch = lerpf(pitch, lerpf(-0.46, 0.11, reaching) if fore else -0.48, _stride.airborne)
		pastern = lerpf(pastern, lerpf(-0.23, 0.25, reaching) if fore else -0.32, _stride.airborne)
	# Reconstruct the fetlock first, then solve the two longer segments in
	# the plane through its target. The hoof stays flat even while turning.
	var lower := -_fetlocks[i].position.y
	var fetlock := target + heading * Vector3(0.0, cos(pastern), sin(pastern)) * -_hooves[i].position.y
	var hip := rest
	var straight := 1.0 - _gait if fore else 0.0
	hip.y = lerpf(1.400 if fore else 1.375, 1.336 if fore else 1.319, _gait)
	hip.z += clampf((target.z - rest.z) * 0.23, -0.17, 0.17)
	var dx := fetlock.x - hip.x
	var dz := fetlock.z - hip.z
	var length := UPPER + lower - lerpf(0.007, 0.002, straight)
	var ceiling := fetlock.y + sqrt(maxf(0.01, length * length - dx * dx - dz * dz))
	# Yield through the shoulder just before full extension, without an
	# abrupt knee lock or shortening the support stroke.
	var radius := lerpf(0.05, 0.018, straight)
	var ease := maxf(0.0, radius - absf(hip.y - ceiling))
	hip.y = minf(hip.y, ceiling) - ease * ease / (4.0 * radius)
	var vertical := Vector2(dx, hip.y - fetlock.y).length()
	var reach := maxf(Vector2(vertical, dz).length(), UPPER - lower + 0.001)
	var a := acos(clampf((UPPER * UPPER + reach * reach - lower * lower) / (2.0 * UPPER * reach), -1.0, 1.0))
	var bend := acos(clampf((reach * reach - UPPER * UPPER - lower * lower) / (2.0 * UPPER * lower), -1.0, 1.0))
	var direction := 1.0 if fore else -1.0
	var upper_angle := atan2(-dz, vertical) + direction * a
	var knee_angle := -direction * bend
	var bank := Basis(Vector3.BACK, atan2(dx, hip.y - fetlock.y))
	_legs[i].transform = Transform3D(bank * Basis(Vector3.RIGHT, upper_angle), hip)
	_knees[i].rotation.x = knee_angle
	_fetlocks[i].basis = Basis(Vector3.RIGHT, -upper_angle - knee_angle) * bank.transposed() * heading * Basis(Vector3.RIGHT, pastern)
	_hooves[i].rotation.x = pitch - pastern
