extends Node3D

const GameAudio = preload("res://scripts/audio/audio_manager.gd")

signal saddle_pose_changed(pose: Transform3D)

const G = preload("res://scripts/world/district_geometry.gd")
const SectionMesh = preload("res://scripts/world/section_mesh.gd")
const HorseRig = preload("res://scripts/vehicles/horse_rig.gd")
const CoatSurface = preload("res://materials/characters/animal_coat.gdshader")
const FurAtlas := preload("res://resources/textures/characters/fur_albedo.png")
const COATS := ["#774832", "#a1502b", "#2e2826", "#b4b4aa", "#c39453"]
const MANES := ["#33241f", "#6a3325", "#21201e", "#726c64", "#e0c494"]
const UPPER := 0.655
const LOWER := 0.665
const STRIDE := 1.62
const RIDER_SEAT := Vector3(0, 1.74, -0.08)
const WALK_OFFSETS := [0.75, 0.25, 0.0, 0.5]
const TROT_OFFSETS := [0.0, 0.5, 0.5, 0.0]
const CANTER_OFFSETS := [-0.43, -0.55, 0.0, -0.13]

static var _barrel_mesh: ArrayMesh
static var _tail_mesh: ArrayMesh
static var _mane_mesh: ArrayMesh

var coat_index := 0
var harnessed := false
var saddled := false
var head: Node3D
var _tail: Node3D
var _trunk: Node3D
var _legs: Array[Node3D] = []
var _knees: Array[Node3D] = []
var _hooves: Array[Node3D] = []
var _bit_attachments: Array[Marker3D] = []
var _shaft_attachments: Array[Marker3D] = []
var _hoof_support := [false, false, false, false]
var _hoof_tracking := false
var _breath_time := 0.0
var _call_delay := 0.0
var _phase := 0.0
var _idle := 0.0
var _gait := 0.0
var _canter := 0.0
var _trot := 0.0
var _reverse := 0.0
var _rig: HorseRig
var _coat: StandardMaterial3D
var _mane: StandardMaterial3D
static var _dark := G.solid_material(Color("#302821"))
static var _mark := G.solid_material(Color("#ded1bc"))
static var _brass := G.solid_material(Color("#b48855"))
static var _oval: SphereMesh
static var _link: CylinderMesh
static var _collar: TorusMesh
static var _coat_palettes: Dictionary[int, Array] = {}
static var _oval_layouts: Dictionary[StringName, MultiMesh] = {}


func _ready() -> void:
	_call_delay = GameAudio.instance.rng.randf_range(22.0, 78.0)
	if _oval == null:
		_dark.roughness = 0.64
		_brass.metallic = 0.68
		_brass.roughness = 0.51
		_oval = SphereMesh.new()
		_oval.radius = 0.5
		_oval.height = 1.0
		_oval.radial_segments = 12
		_oval.rings = 6
		_link = CylinderMesh.new()
		_link.top_radius = 0.39
		_link.bottom_radius = 0.5
		_link.radial_segments = 7
		_link.height = 1.0
		_collar = TorusMesh.new()
		_collar.inner_radius = 0.37
		_collar.outer_radius = 0.48
		_collar.rings = 20
		_collar.ring_segments = 6
	var palette := _palette(coat_index)
	_coat = palette[0]
	_mane = palette[1]
	var fur: ShaderMaterial = palette[2]
	_trunk = G.group(self, "Trunk")
	if _barrel_mesh == null:
		_barrel_mesh = SectionMesh.build([
			Vector4(-0.96, 1.40, 0.002, 0.002), Vector4(-0.87, 1.39, 0.166, 0.225),
			Vector4(-0.71, 1.36, 0.263, 0.355), Vector4(-0.48, 1.36, 0.303, 0.397),
			Vector4(-0.23, 1.295, 0.337, 0.381), Vector4(0.06, 1.26, 0.347, 0.354),
			Vector4(0.31, 1.31, 0.296, 0.309), Vector4(0.54, 1.34, 0.335, 0.356),
			Vector4(0.75, 1.34, 0.324, 0.326), Vector4(0.89, 1.35, 0.232, 0.268),
			Vector4(1.0, 1.40, 0.112, 0.132), Vector4(1.04, 1.44, 0.002, 0.002)], 20)
		_tail_mesh = SectionMesh.build([
			Vector4(-0.03, 0.0, 0.047, 0.04), Vector4(0.05, 0.06, 0.057, 0.044),
			Vector4(0.23, 0.135, 0.076, 0.048), Vector4(0.45, 0.162, 0.078, 0.042),
			Vector4(0.69, 0.202, 0.057, 0.036), Vector4(0.89, 0.225, 0.004, 0.004)], 12)
		_mane_mesh = SectionMesh.build([
			Vector4(-1.03, 2.035, 0.002, 0.002), Vector4(-0.98, 2.022, 0.086, 0.077),
			Vector4(-0.84, 1.986, 0.102, 0.083), Vector4(-0.71, 1.924, 0.114, 0.088),
			Vector4(-0.58, 1.865, 0.114, 0.084), Vector4(-0.43, 1.793, 0.106, 0.076),
			Vector4(-0.31, 1.697, 0.079, 0.059), Vector4(-0.22, 1.63, 0.002, 0.002)], 12)
	_batch_ovals(_trunk, &"NeckAndThroat", fur, [
			_oval_pose(Vector3(0, 1.66, -0.72), Vector3(0.41, 0.87, 0.53), -0.41),
			_oval_pose(Vector3(0, 1.88, -0.91), Vector3(0.29, 0.43, 0.49), -0.38)])
	head = G.group(_trunk, "Head", Vector3(0, 1.96, -0.92))
	_batch_ovals(head, &"HeadAndJaw", fur, [
			_oval_pose(Vector3(0, -0.055, -0.060), Vector3(0.30, 0.34, 0.34)),
			_oval_pose(Vector3(0, -0.085, -0.19), Vector3(0.31, 0.49, 0.37), 0.57),
			_oval_pose(Vector3(0, -0.22, -0.24), Vector3(0.27, 0.29, 0.32))])
	_ellipsoid(head, "Muzzle", Vector3(0, -0.315, -0.35), Vector3(0.28, 0.18, 0.24), _mane)
	if coat_index in [1, 3]:
		_ellipsoid(head, "Blaze", Vector3(0, -0.11, -0.353), Vector3(0.074, 0.252, 0.036), _mark).rotation.x = 0.48
	var ears: Array[Transform3D] = []
	var face_details: Array[Transform3D] = []
	for side: float in [-1.0, 1.0]:
		ears.append(Transform3D(Basis(Vector3.BACK, -side * 0.17).scaled_local(Vector3(0.091, 0.215, 0.075)),
				Vector3(side * 0.095, 0.13, -0.025)))
		face_details.append(_oval_pose(Vector3(side * 0.143, 0.002, -0.19), Vector3(0.031, 0.038, 0.053)))
		face_details.append(_oval_pose(Vector3(side * 0.105, -0.296, -0.426), Vector3(0.043, 0.033, 0.025)))
	_batch_ovals(head, &"Ears", _coat, ears)
	_batch_ovals(head, &"EyesAndNostrils", _dark, face_details)
	_tail = G.group(_trunk, "TailBase", Vector3(0, 1.52, 0.91))
	for fore in [true, false]:
		for side in [-1.0, 1.0]:
			_leg(Vector3(side * 0.222, 1.27, -0.57 if fore else 0.60), fore)
	if harnessed:
		G.box(_trunk, "Backstrap", Vector3(0, 1.643, -0.23), Vector3(0.71, 0.045, 0.15), _dark)
		var breast_collar := G.mesh_part(_trunk, "PaddedHarnessCollar", Vector3(0, 1.52, -0.60), _collar, _dark)
		breast_collar.rotation.x = 0.75
		breast_collar.scale = Vector3(0.57, 0.78, 0.95)
		for side in [-1.0, 1.0]:
			G.box(_trunk, "Girth", Vector3(side * 0.333, 1.28, -0.23), Vector3(0.050, 0.65, 0.13), _dark)
			G.box(_trunk, "HarnessBuckle", Vector3(side * 0.367, 1.36, -0.23), Vector3(0.025, 0.065, 0.087), _brass)
			G.box(head, "Cheekpiece", Vector3(side * 0.151, -0.148, -0.237), Vector3(0.035, 0.35, 0.043), _dark).rotation.x = 0.50
			_ellipsoid(head, "BitRing", Vector3(side * 0.133, -0.281, -0.335), Vector3(0.045, 0.073, 0.073), _brass)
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
		G.box(head, "Noseband", Vector3(0, -0.268, -0.398), Vector3(0.277, 0.057, 0.041), _dark)
	if saddled:
		equip_saddle()
	_rig = HorseRig.new()
	_rig.name = "HorseSkeleton"
	add_child(_rig)
	_rig.build(self, _barrel_mesh, _mane_mesh, _tail_mesh, fur, palette[3], palette[4])
	animate_gait(0.016, 0.0)


# The four rigid layouts do not depend on coat or pose. The attachment and
# material override belong to each horse, but the GPU instance buffer can be shared.
static func _batch_ovals(parent: Node3D, label: StringName, finish: Material, poses: Array[Transform3D]) -> void:
	if not _oval_layouts.has(label):
		G.batch(parent, label, _oval, finish, poses)
		_oval_layouts[label] = (parent.get_node(NodePath(label)) as MultiMeshInstance3D).multimesh
		return
	var part := MultiMeshInstance3D.new()
	part.name = label
	part.multimesh = _oval_layouts[label]
	part.material_override = finish
	parent.add_child(part)


static func _oval_pose(center: Vector3, size: Vector3, pitch := 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.RIGHT, pitch).scaled_local(size), center)


static func _palette(index: int) -> Array:
	if _coat_palettes.has(index):
		return _coat_palettes[index]
	var coat := G.solid_material(Color(COATS[index % COATS.size()]))
	var mane := G.solid_material(Color(MANES[index % MANES.size()]))
	coat.roughness = 0.83
	mane.roughness = 0.90
	var fur := ShaderMaterial.new()
	fur.shader = CoatSurface
	fur.set_shader_parameter(&"fur_albedo", FurAtlas)
	fur.set_shader_parameter(&"coat_pattern", float(index))
	fur.set_shader_parameter(&"coat", coat.albedo_color)
	fur.set_shader_parameter(&"marking", coat.albedo_color.lightened(0.15))
	fur.set_shader_parameter(&"sheen", 0.27)
	var mane_fur := fur.duplicate() as ShaderMaterial
	mane_fur.set_shader_parameter(&"fur_tile", 3)
	mane_fur.set_shader_parameter(&"coat", mane.albedo_color)
	mane_fur.set_shader_parameter(&"marking", mane.albedo_color)
	var leg_fur := fur.duplicate() as ShaderMaterial
	leg_fur.set_shader_parameter(&"dark_lower_leg", 0.38)
	var palette := [coat, mane, fur, mane_fur, leg_fur]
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
	G.box(_trunk, "SaddleBlanket", Vector3(0, 1.60, 0.01), Vector3(0.54, 0.07, 0.51), blanket)
	G.box(_trunk, "Saddle", Vector3(0, 1.665, 0.02), Vector3(0.39, 0.11, 0.40), leather)


func saddle_pose() -> Transform3D:
	return transform * _trunk.transform.translated_local(RIDER_SEAT)


func animate_gait(delta: float, distance: float, fast := false, airborne := false, vertical_speed := 0.0, trotting := false) -> void:
	_idle += delta
	_canter = move_toward(_canter, 1.0 if fast else 0.0, delta * 2.8)
	_trot = move_toward(_trot, 1.0 if trotting else 0.0, delta * 3.4)
	if absf(distance) > 0.003:
		_reverse = move_toward(_reverse, 1.0 if distance < 0.0 else 0.0, delta * 5.0)
	var stride := lerpf(lerpf(lerpf(STRIDE, 2.45, _trot), 4.55, _canter), 1.10, _reverse)
	var duty := lerpf(lerpf(lerpf(0.62, 0.44, _trot), 0.28, _canter), 0.70, _reverse)
	_phase = fposmod(_phase + distance / stride, 1.0)
	_gait = move_toward(_gait, 1.0 if absf(distance) > 0.003 else 0.0, delta * 3.5)
	_trunk.position.y = sin(_idle * 2.3) * 0.009 + cos(_phase * TAU * 2.0) * lerpf(lerpf(0.022, 0.041, _trot), 0.059, _canter) * _gait
	head.rotation.x = sin(_idle * 1.4) * 0.05 + sin(_phase * TAU) * 0.062 * _gait
	head.rotation.y = sin(_idle * 0.7) * 0.075 * (1.0 - _gait)
	_tail.rotation.y = sin(_idle * 2.4) * 0.18
	_trunk.rotation.x = clampf(vertical_speed * 0.055, -0.29, 0.30) if airborne else sin(_phase * TAU) * _canter * 0.10
	var moving := not airborne and absf(distance) > 0.003
	var near := GameAudio.instance.audible(global_position, 33.0)
	for i in _legs.size():
		var fore := i < 2
		_legs[i].position.y = lerpf(1.383, lerpf(1.356 if fore else 1.327, 1.26, _canter), _gait)
		if airborne:
			var reaching := smoothstep(-2.2, 2.2, -vertical_speed)
			_pose_leg(i, lerpf(0.28, -0.42, reaching) if fore else -0.30,
					0.54 if fore else 0.37, lerpf(-0.46, 0.11, reaching) if fore else -0.48)
			continue
		# Hind contacts lead, followed by the front pair and a shared airborne phase.
		# At a trot, diagonal pairs land together.
		var trot_offset := lerpf(WALK_OFFSETS[i], TROT_OFFSETS[i], _trot)
		var offset := lerpf(lerpf(trot_offset, CANTER_OFFSETS[i], _canter), WALK_OFFSETS[i], _reverse)
		var t := fposmod(_phase + offset, 1.0)
		var planted := t < duty
		var swing := clampf((t - duty) / (1.0 - duty), 0.0, 1.0)
		# A planted hoof travels backward in model space at the speed of the horse.
		var reach := duty * stride * 0.5
		var z := lerpf(-reach, reach, t / duty) if planted else lerpf(reach, -reach, smoothstep(0.0, 1.0, swing))
		var swing_lift := lerpf(0.15 if fore else 0.18, 0.43, _canter) + 0.05 * _trot
		swing_lift = lerpf(swing_lift, 0.11, _reverse)
		var lift := 0.0 if planted else sin(PI * pow(swing, 0.91 if fore else 0.76)) * swing_lift
		var pitch := _hoof_pitch(t, duty, swing, fore) * _gait
		var sole := Vector2(0.057 if pitch >= 0.0 else -0.096, -0.087)
		var pivot := sole - sole.rotated(-pitch)
		var foot_z := z * _gait + pivot.x
		var foot_y := 0.088 + lift * _gait + maxf(0.0, pivot.y)
		# Let the shoulder and stifle yield near full reach without shortening the planted stride.
		var leg_reach := UPPER + LOWER - 0.012
		_legs[i].position.y = minf(_legs[i].position.y, foot_y + sqrt(maxf(0.0, leg_reach * leg_reach - foot_z * foot_z)))
		_pose_leg(i, foot_z, foot_y, pitch)
		if near and moving and _hoof_tracking and planted and not _hoof_support[i]:
			var hit := GameAudio.instance.probe_ground(self, _hooves[i].global_position)
			if not hit.is_empty():
				GameAudio.instance.play_surface(&"hoof", self, hit.position, hit.collider, _canter * 3.5)
				GameAudio.instance.play_event(&"harness", self, head.global_position, -14.0, &"Animals")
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
	_rig.sync_pose(sin(_phase * TAU) * 0.045 * _gait, sin(_idle * 2.0 - 0.7) * (0.12 + _gait * 0.14))
	if saddled:
		saddle_pose_changed.emit(saddle_pose())


func _leg(hip: Vector3, fore: bool) -> void:
	var upper := G.group(self, "ForeLeg" if fore else "HindLeg", hip)
	var knee := G.group(upper, "Knee", Vector3.DOWN * UPPER)
	var hoof := G.group(knee, "HoofJoint", Vector3.DOWN * LOWER)
	G.mesh_part(hoof, "Hoof", Vector3(0, -0.041, -0.023), _link, _dark).scale = Vector3(0.133, 0.092, 0.158)
	_legs.append(upper)
	_knees.append(knee)
	_hooves.append(hoof)


func _hoof_pitch(cycle: float, duty: float, swing: float, fore: bool) -> float:
	var touch := 0.11 if fore else 0.08
	var toe_off := 0.33 if fore else 0.42
	if cycle < duty:
		var support := cycle / duty
		return touch * (1.0 - smoothstep(0.0, 0.16, support)) - toe_off * smoothstep(0.76, 1.0, support)
	var fold := sin(PI * smoothstep(0.0, 0.78, swing)) * (0.32 if fore else 0.38)
	return lerpf(-toe_off, touch, smoothstep(0.23, 0.90, swing)) - fold


func _pose_leg(index: int, foot_z: float, foot_y: float, pitch: float) -> void:
	var vertical := _legs[index].position.y - foot_y
	var reach := clampf(Vector2(vertical, foot_z).length(), 0.24, UPPER + LOWER - 0.008)
	var a := acos(clampf((UPPER * UPPER + reach * reach - LOWER * LOWER) / (2.0 * UPPER * reach), -1.0, 1.0))
	var bend := acos(clampf((reach * reach - UPPER * UPPER - LOWER * LOWER) / (2.0 * UPPER * LOWER), -1.0, 1.0))
	var sign_bend := 1.0 if index < 2 else -1.0
	_legs[index].rotation.x = atan2(-foot_z, vertical) + sign_bend * a
	_knees[index].rotation.x = -sign_bend * bend
	_hooves[index].rotation.x = pitch - _legs[index].rotation.x - _knees[index].rotation.x


func _ellipsoid(parent: Node3D, title: String, center: Vector3, size: Vector3, material: Material) -> MeshInstance3D:
	var part := G.mesh_part(parent, title, center, _oval, material)
	part.scale = size
	return part
