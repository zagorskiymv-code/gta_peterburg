@tool
extends RefCounted

# X/Z bounds of the authored southern basin and its dry island. Both the
# visible planes and the swim/death volumes meet at these exact limits.
const BASIN := Rect2(5.0, 90.0, 57.0, 59.0)
const ISLAND := Rect2(13.0, 96.0, 35.0, 38.0)
const LOWER_CANAL_END_Z := 268.0


static func island_channels() -> Array[Rect2]:
	var west := BASIN.position.x
	var north := BASIN.position.y
	var east := BASIN.end.x
	var south := BASIN.end.y
	# A disjoint partition of the basin minus the island; no coplanar water.
	return [
		Rect2(west, north, ISLAND.end.x - west, ISLAND.position.y - north),
		Rect2(west, ISLAND.position.y, ISLAND.position.x - west, south - ISLAND.position.y),
		Rect2(ISLAND.end.x, north, east - ISLAND.end.x, south - north),
		Rect2(ISLAND.position.x, ISLAND.end.y, ISLAND.size.x, south - ISLAND.end.y),
	]


static func lower_canal() -> Rect2:
	return Rect2(ISLAND.end.x, BASIN.end.y,
			BASIN.end.x - ISLAND.end.x, LOWER_CANAL_END_Z - BASIN.end.y)
