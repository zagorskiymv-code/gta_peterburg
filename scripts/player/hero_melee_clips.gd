extends RefCounted

const NAMES: Array[StringName] = [&"LeftJab", &"RightCross", &"LeftHook", &"KnifeSlash", &"KnifeThrust", &"Extension", &"Arc", &"Cover"]
const CHANNELS := ["melee_left_arm", "melee_right_arm", "melee_torso", "melee_yaw"]
const REST := [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector2.ZERO]
const GUARD := [
	Vector3(0.82, 1.36, 0.12), Vector3(0.66, 1.48, 0.12),
	Vector3(-0.035, -0.13, -0.035), Vector2(-0.15, 0.20),
]

const READY := [
	Vector3(0.28, 1.05, 0.42), Vector3(0.72, 0.98, 0.08),
	Vector3(-0.04, 0.16, 0.04), Vector2(-0.36, 0.14),
]
const COVER := [
	Vector3(1.11, 1.43, 0.04), Vector3(1.04, 1.51, 0.05),
	Vector3(-0.13, -0.07, 0.0), Vector2(-0.25, 0.28),
]

# Upper arm pitch, elbow flexion and outward roll, then torso rotation and
# the two shoulder yaws. Attack definitions map their windows to these keys.
const STRIKES := [
	[
		[0.24, [Vector3(0.58, 1.42, 0.13), GUARD[1], Vector3(0.02, 0.04, 0.03), Vector2(-0.10, 0.21)]],
		[0.42, [Vector3(1.43, 0.23, 0.045), GUARD[1], Vector3(-0.12, -0.27, -0.05), Vector2(-0.11, 0.30)]],
		[0.50, [Vector3(1.55, 0.12, 0.05), GUARD[1], Vector3(-0.15, -0.35, -0.055), Vector2(-0.09, 0.35)]],
		[0.58, [Vector3(1.27, 0.48, 0.08), GUARD[1], Vector3(-0.08, -0.22, -0.04), Vector2(-0.14, 0.26)]],
	],
	[
		[0.24, [GUARD[0], Vector3(0.43, 1.47, 0.22), Vector3(0.02, -0.48, -0.10), Vector2(-0.33, 0.22)]],
		[0.42, [GUARD[0], Vector3(1.38, 0.27, 0.12), Vector3(-0.16, 0.33, 0.07), Vector2(-0.27, 0.22)]],
		[0.50, [GUARD[0], Vector3(1.52, 0.12, 0.09), Vector3(-0.20, 0.44, 0.12), Vector2(-0.32, 0.12)]],
		[0.58, [GUARD[0], Vector3(1.28, 0.51, 0.10), Vector3(-0.12, 0.33, 0.08), Vector2(-0.26, 0.16)]],
	],
	[
		[0.24, [Vector3(0.93, 1.04, 0.37), GUARD[1], Vector3(0.04, 0.42, 0.12), Vector2(0.86, 0.13)]],
		[0.42, [Vector3(1.08, 0.61, 0.26), GUARD[1], Vector3(-0.12, 0.06, 0.03), Vector2(0.29, 0.23)]],
		[0.50, [Vector3(1.23, 0.75, 0.075), GUARD[1], Vector3(-0.17, -0.37, -0.095), Vector2(-0.28, 0.29)]],
		[0.58, [Vector3(1.31, 1.00, -0.035), GUARD[1], Vector3(-0.13, -0.54, -0.12), Vector2(-0.53, 0.36)]],
	],
	[
		[0.24, [GUARD[0], Vector3(1.13, 0.85, 0.40), Vector3(0, -0.37, 0), Vector2(-0.15, -0.58)]],
		[0.42, [GUARD[0], Vector3(1.48, 0.22, 0.17), Vector3(-0.10, -0.10, 0.03), Vector2(-0.15, -0.22)]],
		[0.50, [GUARD[0], Vector3(1.54, 0.17, 0.10), Vector3(-0.14, 0.20, 0.04), Vector2(-0.15, 0.12)]],
		[0.58, [GUARD[0], Vector3(1.44, 0.48, 0.05), Vector3(-0.10, 0.37, 0.04), Vector2(-0.15, 0.37)]],
	],
	[
		[0.24, [GUARD[0], Vector3(0.39, 1.11, 0.17), Vector3(0, -0.28, 0), Vector2(-0.16, -0.20)]],
		[0.42, [GUARD[0], Vector3(1.30, 0.25, 0.05), Vector3(-0.11, 0.16, 0.02), Vector2(-0.16, 0.12)]],
		[0.50, [GUARD[0], Vector3(1.47, 0.07, 0.04), Vector3(-0.17, 0.28, 0.05), Vector2(-0.16, 0.15)]],
		[0.58, [GUARD[0], Vector3(1.32, 0.33, 0.06), Vector3(-0.10, 0.20, 0.04), Vector2(-0.16, 0.17)]],
	],
	[
		[0.24, [READY[0], Vector3(0.39, 1.24, 0.15), Vector3(0.05, -0.14, 0.08), Vector2(-0.22, 0.09)]],
		[0.42, [Vector3(-0.25, 0.84, 0.56), Vector3(1.29, 0.31, 0.05), Vector3(-0.13, 0.23, 0.04), Vector2(-0.38, 0.16)]],
		[0.53, [Vector3(-0.6, 0.58, 0.66), Vector3(1.51, 0.08, 0.04), Vector3(-0.22, 0.34, 0.06), Vector2(-0.48, 0.11)]],
		[0.69, [READY[0], Vector3(1.17, 0.68, 0.13), Vector3(-0.12, 0.27, 0.04), READY[3]]],
	],
	[
		[0.24, [READY[0], Vector3(1.36, 0.96, 0.69), Vector3(0.04, -0.46, -0.11), Vector2(-0.29, -0.62)]],
		[0.42, [GUARD[0], Vector3(1.5, 0.31, 0.32), Vector3(-0.06, -0.16, 0.01), Vector2(-0.4, -0.25)]],
		[0.50, [GUARD[0], Vector3(1.47, 0.15, 0.12), Vector3(-0.17, 0.24, 0.08), Vector2(-0.44, 0.17)]],
		[0.62, [READY[0], Vector3(1.12, 0.49, 0.13), Vector3(-0.13, 0.52, 0.16), Vector2(-0.45, 0.6)]],
	],
	[[0.32, COVER], [0.68, COVER]],
]


static func add_to(library: AnimationLibrary) -> void:
	_add_tracks(library.get_animation(&"RESET"), [[0.0, REST]])
	for i in NAMES.size():
		var clip := Animation.new()
		var start := READY if i in [5, 6] else GUARD
		var keys: Array = [[0.0, start]]
		keys.append_array(STRIKES[i])
		keys.append([1.0, start])
		_add_tracks(clip, keys)
		library.add_animation(NAMES[i], clip)


static func _add_tracks(clip: Animation, keys: Array) -> void:
	for i in CHANNELS.size():
		var track := clip.add_track(Animation.TYPE_VALUE)
		clip.track_set_path(track, NodePath(".:" + CHANNELS[i]))
		for key: Array in keys:
			clip.track_insert_key(track, key[0], key[1][i], -1.35)
