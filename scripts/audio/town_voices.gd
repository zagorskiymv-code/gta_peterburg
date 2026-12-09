extends RefCounted

const VoiceProfile = preload("res://scripts/audio/voice_profile.gd")
const CLERK = preload("res://resources/audio/voices/clerk.tres")
const VENDOR = preload("res://resources/audio/voices/vendor.tres")
const TOWNSWOMAN = preload("res://resources/audio/voices/townswoman.tres")
const TRAFFIC = preload("res://resources/audio/voices/traffic.tres")


static func cast(role: StringName, seed_value: int) -> VoiceProfile:
	# Leave most of the crowd silent when only a few recordings are available.
	if posmod(seed_value, 3) != 0:
		return null
	match role:
		&"townswoman":
			return TOWNSWOMAN
		&"vendor":
			return VENDOR
		&"clerk":
			return CLERK
		_:
			return TRAFFIC
