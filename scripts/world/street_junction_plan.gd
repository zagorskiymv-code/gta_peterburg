@tool
extends RefCounted

# World X/Z footprints of public roads that meet the avenue.
const MAIN_CROSS := Rect2(-78.5, -32, 126.5, 10)
const ISAAC_CROSS := Rect2(-21.5, -99.5, 17.5, 7) # terminates at the garden entrance
const WEST_STREET_MOUTH := Rect2(-60.5, -98.45, 6.5, 2.1) # south side of Isaac bypass
const BYPASS_MOUTH := Rect2(-54, -107.55, 54, 9.10)
const ADMIRALTY_CROSS := Rect2(4, -124.5, 34, 7)
const PALACE_WEST := Rect2(-63, -188.5, 54.5, 5)
const PALACE_EAST := Rect2(-8.5, -188.75, 55, 5.5)
const MARKET_STREET := Rect2(-58,-202,5,13.5)
const PALACE_WEST_STREET := Rect2(-40,-265,4,63)
const MOUTHS: Array[Rect2] = [MAIN_CROSS, ISAAC_CROSS, BYPASS_MOUTH, ADMIRALTY_CROSS,
		PALACE_WEST, PALACE_EAST, MARKET_STREET, PALACE_WEST_STREET]


# Return disjoint positive-area slabs; use the same cuts for mesh and collider.
static func subtract(bounds: Rect2, cuts: Array[Rect2]) -> Array[Rect2]:
	var result: Array[Rect2] = [bounds]
	for cut in cuts:
		var next: Array[Rect2] = []
		for part in result:
			var hit := part.intersection(cut)
			if not hit.has_area():
				next.append(part)
				continue
			for r: Rect2 in [
				Rect2(part.position, Vector2(part.size.x, hit.position.y - part.position.y)),
				Rect2(part.position.x, hit.end.y, part.size.x, part.end.y - hit.end.y),
				Rect2(part.position.x, hit.position.y, hit.position.x - part.position.x, hit.size.y),
				Rect2(hit.end.x, hit.position.y, part.end.x - hit.end.x, hit.size.y)]:
				if r.has_area():
					next.append(r)
		result = next
	return result
