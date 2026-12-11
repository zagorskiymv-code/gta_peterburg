@tool
extends RefCounted

const Geometry := preload("res://scripts/world/district_geometry.gd")
const Court := preload("res://scripts/world/perimeter_court.gd")

# Surveyed parcels in world metres. Do not scatter randomly: the same playable
# scene is used by story/continue, with fixed route, shop and interior anchors.
# [name, centre XZ, outside size/diagonals, profile, entrance side, floors, tint,
#  wing depth, existing landscaped courtyard kept instead of duplicate paving]
const PARCELS := [
	["LindenFountainCourt", Vector2(122, -57), Vector2(36, 36), &"square", 2, 4, "#b9a489", 2.4, true],
	["OrangeryLodgings", Vector2(122, 17.4), Vector2(38, 50.2), &"rectangle", 1, 3, "#c5ac90", 1.8, true],
	["EastGardenStreetCourt", Vector2(125, 63.75), Vector2(22, 10.5), &"rectangle", 0, 3, "#bdad94", 2.2, false],
	["CompositorsCourt", Vector2(172, 63.75), Vector2(24, 10.5), &"rhombus", 3, 3, "#bb9e86", 1.65, false],
	["CustodiansQuayCourt", Vector2(79.4, -42.6), Vector2(17.6, 16.0), &"rhombus", 2, 3, "#d5bc9b", 2.2, false],
	["OuterRowCourt", Vector2(82.65, 11.55), Vector2(12.4, 17), &"rectangle", 3, 4, "#c5a191", 2.6, false],
	["SouthQuayCourt", Vector2(82.65, 59.3), Vector2(12.4, 16.4), &"rectangle", 3, 3, "#b4ac90", 2.5, false],
	["SouthernCornerCourt", Vector2(13.45, 54.9), Vector2(11.25, 17.3), &"rectangle", 3, 4, "#c5ad93", 2.35, false],
	["NorthMerchantCourt", Vector2(-17.7, -65.8), Vector2(10.3, 25.9), &"rectangle", 1, 3, "#cbac9a", 2.15, false],
	["NorthernQuayCourt", Vector2(49.95, -137.4), Vector2(10.25, 25.3), &"rectangle", 3, 4, "#c8b397", 2.35, false],
	["MillionnayaLaneCourt", Vector2(49.95, -171.4), Vector2(10.25, 22), &"rectangle", 3, 3, "#c0aa98", 2.2, false],
	["WestBoundaryCourt", Vector2(-82.4, -272), Vector2(10.55, 18.6), &"rectangle", 3, 4, "#baaa90", 2.15, false],
]

func build(district: Node3D, paving: Material) -> void:
	var plots := Geometry.group(district, "ResidentialCourts")
	var builder := Court.new()
	for parcel in PARCELS:
		builder.build(plots, parcel[0], parcel[1], parcel[2], parcel[3], parcel[4],
				parcel[5], Color(parcel[6]), null if parcel[8] else paving, 0.0, parcel[7])
