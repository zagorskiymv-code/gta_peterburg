extends Node

# A stride is two steps. Contact and swing timing use CMU 07_04 and 82_11
# for walking and 16_45 and 16_55 for running.
const WALK_STRIDE := 1.28
const RUN_STRIDE := 2.34
const WALK_STANCE := 0.62
const WALK_LEAD := 0.38
const Foot = preload("res://scripts/player/human_foot_placement.gd")
const SOLE_LENGTH := Foot.HEEL.z - Foot.TOE.z

# Height of heel and forefoot above the ground in metres over eight equal
# swing intervals. Padding sets the take-off tangent and eases both ends of
# the boot into the strike. Defining each end avoids a vertical kink as the
# pivot switches from toe to heel midway through the swing.
const WALK_CLEARANCE: Array[Vector2] = [
	Vector2(0.108, 0.021),
	Vector2(0.165, 0.000), Vector2(0.193, 0.021), Vector2(0.187, 0.064),
	Vector2(0.147, 0.093), Vector2(0.097, 0.083), Vector2(0.056, 0.060),
	Vector2(0.028, 0.046), Vector2(0.009, 0.039), Vector2(0.000, 0.033),
	Vector2(0.009, 0.039),
]

const RUN_STANCE := 0.33
const FLIGHT_FOOT_LIFT := 0.052
const FLIGHT_PELVIS_RISE := 0.028
const MeleeClips = preload("res://scripts/player/hero_melee_clips.gd")
const CHANNELS := ["left_foot", "right_foot", "left_arm", "right_arm", "torso", "hip_drop"]
const REST_VALUES := [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, 0.0]

# Phase samples in radians from the Carnegie Mellon Motion Capture Database.
# BVH conversion by Bruce Hahne. Walking: 16_15, 35_01. Running: 35_17, 35_18. Upper body only, retargeted to this rig.
# https://github.com/una-dinosauria/cmu-mocap
const WALK_LEFT_ARM: Array[Vector2] = [
	Vector2(-0.184, 0.299), Vector2(-0.181, 0.269),
	Vector2(-0.153, 0.270), Vector2(-0.088, 0.277),
	Vector2(-0.009, 0.305), Vector2(0.077, 0.345),
	Vector2(0.114, 0.394), Vector2(0.098, 0.385),
	Vector2(0.032, 0.377), Vector2(-0.037, 0.363),
	Vector2(-0.100, 0.352), Vector2(-0.156, 0.335),
]
const WALK_RIGHT_ARM: Array[Vector2] = [
	Vector2(0.127, 0.380), Vector2(0.115, 0.373),
	Vector2(0.056, 0.380), Vector2(0.028, 0.340),
	Vector2(-0.031, 0.335), Vector2(-0.080, 0.336),
	Vector2(-0.107, 0.308), Vector2(-0.108, 0.283),
	Vector2(-0.089, 0.272), Vector2(-0.034, 0.282),
	Vector2(0.023, 0.328), Vector2(0.086, 0.372),
]
const WALK_TORSO: Array[Vector3] = [
	Vector3(-0.059, 0.055, 0.040), Vector3(-0.038, 0.065, 0.034),
	Vector3(-0.028, 0.072, 0.027), Vector3(-0.024, 0.025, 0.006),
	Vector3(-0.029, -0.012, -0.011), Vector3(-0.046, -0.038, -0.021),
	Vector3(-0.060, -0.064, -0.032), Vector3(-0.054, -0.080, -0.045),
	Vector3(-0.048, -0.072, -0.037), Vector3(-0.044, -0.032, -0.009),
	Vector3(-0.050, 0.021, 0.017), Vector3(-0.059, 0.060, 0.031),
]
const RUN_LEFT_ARM: Array[Vector2] = [
	Vector2(-0.541, 1.411), Vector2(-0.437, 1.423),
	Vector2(-0.161, 1.398), Vector2(0.114, 1.424),
	Vector2(0.226, 1.507), Vector2(0.245, 1.518),
	Vector2(0.210, 1.476), Vector2(0.120, 1.394),
	Vector2(-0.021, 1.318), Vector2(-0.221, 1.326),
	Vector2(-0.377, 1.359), Vector2(-0.472, 1.380),
]
const RUN_RIGHT_ARM: Array[Vector2] = [
	Vector2(0.250, 1.396), Vector2(0.205, 1.320),
	Vector2(0.058, 1.224), Vector2(-0.147, 1.257),
	Vector2(-0.305, 1.319), Vector2(-0.389, 1.341),
	Vector2(-0.389, 1.358), Vector2(-0.266, 1.330),
	Vector2(-0.056, 1.293), Vector2(0.140, 1.330),
	Vector2(0.243, 1.387), Vector2(0.290, 1.388),
]
const RUN_TORSO: Array[Vector3] = [
	Vector3(-0.152, 0.138, -0.009), Vector3(-0.155, 0.129, 0.018),
	Vector3(-0.180, 0.092, 0.047), Vector3(-0.195, 0.027, 0.046),
	Vector3(-0.193, -0.059, 0.023), Vector3(-0.177, -0.119, 0.002),
	Vector3(-0.168, -0.137, -0.010), Vector3(-0.168, -0.129, -0.023),
	Vector3(-0.183, -0.090, -0.031), Vector3(-0.194, -0.025, -0.032),
	Vector3(-0.179, 0.056, -0.022), Vector3(-0.145, 0.117, -0.009),
]

static var _library: AnimationLibrary
static var _graph: AnimationNodeBlendTree
static var _melee_library: AnimationLibrary
static var _melee_graph: AnimationNodeBlendTree

# Feet contain stride (forward is -Z), lift and ankle pitch. Arms contain
# shoulder pitch, elbow flexion and outward rotation. Angles are in radians.
var left_foot := Vector3.ZERO
var right_foot := Vector3.ZERO
var left_arm := Vector3.ZERO
var right_arm := Vector3.ZERO
var torso := Vector3.ZERO
var hip_drop := 0.0
var enable_melee := false
var melee_left_arm := Vector3.ZERO
var melee_right_arm := Vector3.ZERO
var melee_torso := Vector3.ZERO
var melee_yaw := Vector2.ZERO
var _player: AnimationPlayer
var _tree: AnimationTree


func _ready() -> void:
	if _library == null:
		_library = _build_library()
		_graph = _build_graph()
	if enable_melee:
		_prepare_melee_library()
	_player = AnimationPlayer.new()
	_player.name = "AnimationPlayer"
	_player.add_animation_library(&"", _melee_library if enable_melee else _library)
	add_child(_player)
	_tree = AnimationTree.new()
	_tree.name = "AnimationTree"
	_tree.anim_player = NodePath("../AnimationPlayer")
	_tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_tree.tree_root = _melee_graph if enable_melee else _graph
	add_child(_tree)


func enable_melee_support() -> void:
	if enable_melee:
		return
	enable_melee = true
	_prepare_melee_library()
	_player.remove_animation_library(&"")
	_player.add_animation_library(&"", _melee_library)
	_tree.tree_root = _melee_graph


func _prepare_melee_library() -> void:
	if _melee_library == null:
		_melee_library = _build_library()
		MeleeClips.add_to(_melee_library)
		_melee_graph = _build_graph(true)


func sample(delta: float, phase: float, moving: float, running: float, airborne: float,
		falling: float, landing_progress: float, landing_weight: float) -> void:
	_tree.set(&"parameters/Stride/seek_request", phase)
	_tree.set(&"parameters/Gait/blend_position", running)
	_tree.set(&"parameters/Ground/blend_amount", moving)
	_tree.set(&"parameters/AirPose/blend_position", falling)
	_tree.set(&"parameters/Flight/blend_amount", airborne)
	_tree.set(&"parameters/LandingTime/seek_request", landing_progress)
	_tree.set(&"parameters/Impact/add_amount", landing_weight)
	_tree.advance(delta)


func set_melee_sample(clip_index: int, time: float, active: bool) -> void:
	_tree.set(&"parameters/Melee/add_amount", 1.0 if active else 0.0)
	if active:
		_tree.set(&"parameters/Strike/blend_position", float(clip_index))
		_tree.set(&"parameters/StrikeTime/seek_request", time)


func _build_graph(include_melee := false) -> AnimationNodeBlendTree:
	var graph := AnimationNodeBlendTree.new()
	var gait := AnimationNodeBlendSpace1D.new()
	gait.min_space = 0.0
	gait.add_blend_point(_clip(&"Walk"), 0.0, -1, &"Walk")
	gait.add_blend_point(_clip(&"Run"), 1.0, -1, &"Run")
	var air := AnimationNodeBlendSpace1D.new()
	air.min_space = 0.0
	air.add_blend_point(_clip(&"Jump"), 0.0, -1, &"Jump")
	air.add_blend_point(_clip(&"Fall"), 1.0, -1, &"Fall")
	graph.add_node(&"Idle", _clip(&"Idle"), Vector2(0, 0))
	graph.add_node(&"Gait", gait, Vector2(0, 145))
	graph.add_node(&"Stride", AnimationNodeTimeSeek.new(), Vector2(200, 145))
	graph.add_node(&"Ground", AnimationNodeBlend2.new(), Vector2(400, 0))
	graph.add_node(&"AirPose", air, Vector2(400, 210))
	graph.add_node(&"Flight", AnimationNodeBlend2.new(), Vector2(620, 0))
	graph.add_node(&"Land", _clip(&"Land"), Vector2(400, 370))
	graph.add_node(&"LandingTime", AnimationNodeTimeSeek.new(), Vector2(620, 370))
	graph.add_node(&"Impact", AnimationNodeAdd2.new(), Vector2(830, 0))
	graph.connect_node(&"Stride", 0, &"Gait")
	graph.connect_node(&"Ground", 0, &"Idle")
	graph.connect_node(&"Ground", 1, &"Stride")
	graph.connect_node(&"Flight", 0, &"Ground")
	graph.connect_node(&"Flight", 1, &"AirPose")
	graph.connect_node(&"LandingTime", 0, &"Land")
	graph.connect_node(&"Impact", 0, &"Flight")
	graph.connect_node(&"Impact", 1, &"LandingTime")
	if include_melee:
		var strikes := AnimationNodeBlendSpace1D.new()
		strikes.min_space = 0.0
		strikes.max_space = float(MeleeClips.NAMES.size() - 1)
		strikes.blend_mode = AnimationNodeBlendSpace1D.BLEND_MODE_DISCRETE
		for index in MeleeClips.NAMES.size():
			strikes.add_blend_point(_clip(MeleeClips.NAMES[index]), float(index), -1, MeleeClips.NAMES[index])
		graph.add_node(&"Strike", strikes, Vector2(620, 560))
		graph.add_node(&"StrikeTime", AnimationNodeTimeSeek.new(), Vector2(830, 560))
		graph.add_node(&"Melee", AnimationNodeAdd2.new(), Vector2(1040, 0))
		graph.connect_node(&"StrikeTime", 0, &"Strike")
		graph.connect_node(&"Melee", 0, &"Impact")
		graph.connect_node(&"Melee", 1, &"StrikeTime")
		graph.connect_node(&"output", 0, &"Melee")
	else:
		graph.connect_node(&"output", 0, &"Impact")
	return graph


func _clip(label: StringName) -> AnimationNodeAnimation:
	var node := AnimationNodeAnimation.new()
	node.animation = label
	return node


func _build_library() -> AnimationLibrary:
	var library := AnimationLibrary.new()
	_add_clip(library, &"RESET", 1.0, [[0.0, REST_VALUES]])
	_add_clip(library, &"Idle", 4.0, [
		[0.0, _idle(0.0)], [1.0, _idle(1.0)], [2.0, _idle(0.0)],
		[3.0, _idle(-1.0)], [4.0, _idle(0.0)],
	], true)
	_add_clip(library, &"Walk", 1.0, _stride_keys(false), true)
	_add_clip(library, &"Run", 1.0, _stride_keys(true), true)
	_add_clip(library, &"Jump", 1.0, [[0.0, [
		Vector3(-0.15, 0.18, -0.07), Vector3(0.13, 0.085, 0.08),
		Vector3(0.38, 0.38, 0.22), Vector3(0.20, 0.32, 0.19), Vector3(-0.10, 0.05, 0.025), 0.054,
	]]])
	_add_clip(library, &"Fall", 1.0, [[0.0, [
		Vector3(-0.075, 0.10, 0), Vector3(0.095, 0.07, 0),
		Vector3(0.61, 0.43, 0.43), Vector3(0.51, 0.46, 0.40), Vector3(0.067, 0.03, -0.02), 0.064,
	]]])
	var recoil := [
		Vector3.ZERO, Vector3.ZERO, Vector3(0.18, 0.10, 0.03), Vector3(0.17, 0.11, 0.025),
		Vector3(-0.11, 0.0, 0.0), 0.079,
	]
	_add_clip(library, &"Land", 1.0, [[0.0, REST_VALUES], [0.24, recoil], [1.0, REST_VALUES]])
	return library


func _add_clip(library: AnimationLibrary, label: StringName, duration: float, keys: Array,
		looping := false) -> void:
	var animation := Animation.new()
	animation.length = duration
	animation.loop_mode = Animation.LOOP_LINEAR if looping else Animation.LOOP_NONE
	for channel in CHANNELS.size():
		var track := animation.add_track(Animation.TYPE_VALUE)
		animation.track_set_path(track, NodePath(".:" + CHANNELS[channel]))
		for key: Array in keys:
			animation.track_insert_key(track, key[0], key[1][channel])
	library.add_animation(label, animation)


func _idle(shift: float) -> Array:
	return [
		Vector3(-0.022, 0, 0), Vector3(0.022, 0, 0),
		Vector3(-shift * 0.035, 0.11, 0.068), Vector3(shift * 0.035, 0.11, 0.068),
		Vector3(0.005 * shift, 0.018 * shift, -0.020 * shift), 0.0,
	]


func _stride_keys(run: bool) -> Array:
	var keys: Array = []
	for i in 33:
		var cycle := float(i) / 32.0
		# The pelvis yields after contact and rises over the supporting leg.
		var compression := cos((cycle - (0.13 if run else 0.04)) * TAU * 2.0)
		var left := _arm(cycle, RUN_LEFT_ARM if run else WALK_LEFT_ARM, run, -1.0)
		var right := _arm(cycle, RUN_RIGHT_ARM if run else WALK_RIGHT_ARM, run, 1.0)
		var torso_profile := RUN_TORSO if run else WALK_TORSO
		var scaled := cycle * torso_profile.size()
		var index := floori(scaled)
		var count := torso_profile.size()
		var torso_angle := torso_profile[index % count].cubic_interpolate(
				torso_profile[(index + 1) % count], torso_profile[posmod(index - 1, count)],
				torso_profile[(index + 2) % count], scaled - index)
		keys.append([cycle, [
			Vector3.ZERO, Vector3.ZERO, left, right, torso_angle,
			(0.029 + 0.033 * compression) if run else (0.010 + 0.012 * compression),
		]])
	return keys


static func gait_foot(cycle: float, stride: float, stance: float, gait: float, run_lift: float) -> Vector3:
	var support_travel := stance * stride
	# In the running capture the ankle lands closer to the pelvis than it
	# leaves it. Most of the extension comes from pushing behind the body.
	var landing := -support_travel * lerpf(WALK_LEAD, 0.34, gait)
	var push_off := landing + support_travel
	if cycle < stance:
		var support := cycle / stance
		# First roll onto the sole, hold it flat under load, then roll off the
		# metatarsals. The heel and forefoot pivots stay fixed in world space.
		var pitch := asin(WALK_CLEARANCE[9].y / SOLE_LENGTH) * (1.0 - smoothstep(0.0, 0.22, support))
		# Continue lifting the heel into swing, keeping the toe pinned until
		# release. The roll rate at toe-off follows the first swing tangent.
		var rolling := smoothstep(0.68, 1.22, support) / smoothstep(0.68, 1.22, 1.0)
		pitch -= asin(WALK_CLEARANCE[1].x / SOLE_LENGTH) * rolling
		if gait > 0.0:
			var run_pitch := 0.035 * (1.0 - smoothstep(0.0, 0.16, support))
			run_pitch -= 0.60 * smoothstep(0.52, 1.0, support)
			pitch = lerpf(pitch, run_pitch, gait)
		return Vector3(landing + cycle * stride, 0.0, pitch)
	var swing := (cycle - stance) / (1.0 - stance)
	# Match the support-foot velocity at lift-off and landing. The leg trails
	# briefly before swinging forward, then retracts into the next contact.
	var follow_through := swing * (1.0 - swing) * (1.0 - 2.0 * swing)
	# Bring the knee through early, then give the shin time to extend before
	# touchdown. This bell has zero slope at both contacts.
	var arc := 4.0 * swing * (1.0 - swing)
	var progress := smoothstep(0.0, 1.0, swing) + 0.13 * arc * arc * (1.0 - gait)
	var travel := lerpf(push_off, landing, progress)
	travel += follow_through * stride * (1.0 - stance)
	var sample := swing * 8.0
	var index := mini(floori(sample), 7) + 1
	var ends := WALK_CLEARANCE[index].cubic_interpolate(WALK_CLEARANCE[index + 1],
			WALK_CLEARANCE[index - 1], WALK_CLEARANCE[index + 2], sample - float(index - 1))
	var pitch := asin((ends.y - ends.x) / SOLE_LENGTH)
	var lift := minf(ends.x, ends.y)
	if gait > 0.0:
		var flight := smoothstep(0.0, 0.34, swing) * (1.0 - smoothstep(0.52, 1.0, swing))
		var run_pitch := lerpf(-0.60, 0.035, smoothstep(0.05, 0.82, swing))
		run_pitch += 0.048 * smoothstep(0.57, 0.82, swing) * (1.0 - smoothstep(0.82, 1.0, swing))
		lift = lerpf(lift, flight * run_lift, gait)
		pitch = lerpf(pitch, run_pitch, gait)
	return Vector3(travel, lift, pitch)


static func pelvic_rotation(torso: Vector3, phase: float, gait: float, weight: float) -> Vector3:
	# Counter the sampled shoulder swing. Drop the unsupported side only after
	# accepting weight, returning to neutral during double support or flight.
	var support := fposmod(phase, 0.5)
	var end := lerpf(0.49, 0.33, gait)
	var load := smoothstep(0.0, 0.15, support) * (1.0 - smoothstep(0.20, end, support))
	var roll := load * (-0.024 if phase < 0.5 else 0.024)
	# The leading hip is already forward at heel strike. The thorax and
	# arms finish their counter-swing later, after the load has transferred.
	var twist := -0.085 * cos(TAU * (phase - 0.015))
	return Vector3(0.0, lerpf(twist, -torso.y * 0.66, gait), roll) * weight


static func suspension(phase: float, stance: float) -> float:
	# Two flight phases per cycle, between the trailing toe leaving and the
	# opposite foot touching down. Walking retains double support.
	if stance >= 0.5:
		return 0.0
	var time := maxf(fposmod(phase, 0.5) - stance, 0.0) / (0.5 - stance)
	return 4.0 * time * (1.0 - time)


func _arm(cycle: float, profile: Array[Vector2], run: bool, side: float) -> Vector3:
	var count := profile.size()
	var scaled := cycle * count
	var index := floori(scaled)
	var angles := profile[index % count].cubic_interpolate(profile[(index + 1) % count],
			profile[posmod(index - 1, count)], profile[(index + 2) % count], scaled - index)
	if run:
		return Vector3(angles.x, angles.y, 0.075)
	# Retarget the short captured swing to the hanging arms of this rig.
	# A bent forearm puts the hand ahead of the shoulder even at zero pitch.
	# Let the elbow open on the backswing and fold as the hand comes forward.
	var sweep := side * cos(TAU * cycle)
	var pitch := angles.x * 0.80 + sweep * 0.14 - 0.085
	var flex := angles.y * 0.85 + 0.075 * sweep
	return Vector3(pitch, flex, 0.072 - 0.025 * sweep)
