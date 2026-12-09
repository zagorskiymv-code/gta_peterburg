extends Node

const MAX_CADENCE := 3.25
const WALK_STRIDE := 1.18
const RUN_STRIDE := 2.28
const CHANNELS := ["left_foot", "right_foot", "left_arm", "right_arm", "torso", "hip_drop"]
const REST_VALUES := [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, 0.0]

static var _library: AnimationLibrary
static var _graph: AnimationNodeBlendTree

# Feet contain stride (forward is -Z), lift and ankle pitch. Arms contain
# shoulder pitch, elbow flexion and outward rotation. Angles are in radians.
var left_foot := Vector3.ZERO
var right_foot := Vector3.ZERO
var left_arm := Vector3.ZERO
var right_arm := Vector3.ZERO
var torso := Vector3.ZERO
var hip_drop := 0.0
var _tree: AnimationTree


func _ready() -> void:
	if _library == null:
		_library = _build_library()
		_graph = _build_graph()
	var player := AnimationPlayer.new()
	player.name = "AnimationPlayer"
	player.add_animation_library(&"", _library)
	add_child(player)
	_tree = AnimationTree.new()
	_tree.name = "AnimationTree"
	_tree.anim_player = NodePath("../AnimationPlayer")
	_tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_tree.tree_root = _graph
	add_child(_tree)


func sample(delta: float, phase: float, moving: float, running: float, airborne: float,
		falling: float, landing_progress: float, landing_weight: float) -> void:
	_tree.set("parameters/Stride/seek_request", phase)
	_tree.set("parameters/Gait/blend_position", running)
	_tree.set("parameters/Ground/blend_amount", moving)
	_tree.set("parameters/AirPose/blend_position", falling)
	_tree.set("parameters/Flight/blend_amount", airborne)
	_tree.set("parameters/LandingTime/seek_request", landing_progress)
	_tree.set("parameters/Impact/add_amount", landing_weight)
	_tree.advance(delta)


func _build_graph() -> AnimationNodeBlendTree:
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
	var stance := 0.34 if run else 0.59
	# Include the exact toe-off times between the regularly spaced keys.
	var phases: Array[float] = [stance, fposmod(stance + 0.5, 1.0)]
	for i in 33:
		var cycle := float(i) / 32.0
		if not phases.has(cycle):
			phases.append(cycle)
	phases.sort()
	for cycle in phases:
		var right_cycle := fposmod(cycle + 0.5, 1.0)
		var swing := sin(cycle * TAU)
		var bounce := cos(cycle * TAU * 2.0)
		var lean := -0.194 if run else -0.022
		keys.append([cycle, [
			_foot(fposmod(cycle, 1.0), stance, run), _foot(right_cycle, stance, run),
			_arm(cycle, run), _arm(right_cycle, run),
			Vector3(lean + 0.025 * bounce, swing * (0.084 if run else 0.045), swing * 0.028),
			0.023 + 0.013 * bounce if run else 0.013 + 0.006 * bounce,
		]])
	return keys


func _foot(cycle: float, stance: float, run: bool) -> Vector3:
	var stride := RUN_STRIDE if run else WALK_STRIDE
	var reach := stance * stride * 0.5
	var strike := 0.13 if run else 0.22
	var toe_off := 0.34 if run else 0.30
	if cycle < stance:
		var support := cycle / stance
		var pitch := strike * (1.0 - smoothstep(0.0, 0.27, support)) - toe_off * smoothstep(0.68, 1.0, support)
		return Vector3(cycle * stride - reach, 0.0, pitch)
	var swing := (cycle - stance) / (1.0 - stance)
	var lift := sin(PI * pow(swing, 0.78 if run else 0.90))
	var pitch := lerpf(-toe_off, strike, smoothstep(0.10, 0.78, swing))
	return Vector3(lerpf(reach, -reach, smoothstep(0.0, 1.0, swing)),
			lift * (0.145 if run else 0.081), pitch)


func _arm(cycle: float, run: bool) -> Vector3:
	var swing := cos(cycle * TAU + 0.15)
	return Vector3(-swing * (0.54 if run else 0.30),
			(0.78 if run else 0.17) - swing * (0.12 if run else 0.05), 0.08 if run else 0.055)
