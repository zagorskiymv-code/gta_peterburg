extends RefCounted

const CAT_STRIDE := 0.46
const DOG_STRIDE := 0.50
# Left fore, right fore, left hind, right hind. A hind paw lands first
# on each side, followed by its forepaw; the sides are half a cycle apart.
const CAT_OFFSETS := [0.80, 0.30, 0.0, 0.50]
const DOG_OFFSETS := [0.75, 0.25, 0.0, 0.50]


static func foot_at(cat: bool, index: int, phase: float) -> Vector2:
	var offsets := CAT_OFFSETS if cat else DOG_OFFSETS
	var stride := CAT_STRIDE if cat else DOG_STRIDE
	var stance := 0.63 if cat else 0.64
	var cycle := fposmod(phase + offsets[index], 1.0)
	var reach := stance * stride * 0.5
	if cycle < stance:
		# Distance-driven phase gives the paw the opposite velocity to the torso.
		return Vector2(-reach + cycle * stride, 0.0)
	var swing := (cycle - stance) / (1.0 - stance)
	# Flatten the ends of the lift and match stance velocity at toe-off
	# and touchdown, so a planted paw does not abruptly reverse direction.
	var lift := sin(PI * swing) ** 2 * (0.067 if cat else 0.083)
	var follow := stride * (1.0 - stance) * swing * (1.0 - swing) * (1.0 - 2.0 * swing)
	return Vector2(lerpf(reach, -reach, smoothstep(0.0, 1.0, swing)) + follow, lift)
