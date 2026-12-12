@tool
extends RefCounted

const CadastralInventory := preload("res://scripts/world/cadastral_inventory.gd")
const Geometry := preload("res://scripts/world/district_geometry.gd")
const Record := preload("res://scripts/world/city_building_record.gd")
const Frontages := preload("res://scripts/world/residential_frontages.gd")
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
	["WestBoundaryCourt", Vector2(-82.4, -272), Vector2(10.55, 18.6), &"rectangle", 2, 4, "#baaa90", 2.15, false],
	["AdmiraltyCrossCourt", Vector2(-72.3, -186.5), Vector2(11.2, 13.4), &"rhombus", 3, 3, "#d0bd99", 1.65, false],
	["IsaacGardenLaneCourt", Vector2(-18.2, -85.7), Vector2(11.3, 11.3), &"square", 1, 4, "#bdb196", 2.0, false],
	["PalaceServiceCourt", Vector2(-53, -284.8), Vector2(14, 10), &"rectangle", 2, 3, "#bda78c", 2.0, false],
]

# Stable building keys are also used by the architecture catalogue. A remodelled
# house belongs to one real wing, never a second placeholder building. Its
# entrance follows that wing's actual courtyard-facing front door; stores and
# mission addresses are not remapped.
const PREDECESSORS := {
	"NorthMerchantCourt": {"Range3": &"Buildings/NorthernMerchantHouse@-1655,-6210"},
	"SouthernCornerCourt": {"Range1": &"Buildings/SouthCornerHouse@1400,5490"},
	"CustodiansQuayCourt": {"Range0": &"Buildings/OuterBankCustodian@7940,-4075"},
	"NorthernQuayCourt": {"Range1": &"Infill/AdditionalFrontages/NorthernCornerTenement@4940,-13740"},
	"MillionnayaLaneCourt": {"Range1": &"Infill/AdditionalFrontages/MillionnayaCorner@4965,-17140"},
	"OuterRowCourt": {
		"GateWingB": &"Infill/AdditionalFrontages/OuterBankRow@8045,1355",
		"Range1": &"Infill/UrbanBlocks/OuterCanalCourts/NorthernCourtEastWing@8710,1160",
		"Range0": &"Infill/UrbanBlocks/OuterCanalCourts/NorthernCourtNorthWing@8080,475",
	},
	"SouthQuayCourt": {
		"GateWingB": &"Infill/AdditionalFrontages/OuterBankSouthHouse@8045,5750",
		"Range1": &"Infill/UrbanBlocks/OuterCanalCourts/SouthernCourtEastWing@8695,5750",
		"Range2": &"Infill/UrbanBlocks/OuterCanalCourts/SouthernCourtSouthWing@8495,6590",
	},
	"WestBoundaryCourt": {"Range1": &"Infill/UrbanBlocks/WestBoundaryFrontage@-8100,-27200"},
	"LindenFountainCourt": {
		"Range0": &"EastBankQuarter/LindenCourt/LindenHouse@0,-1700",
		"Range3": &"EastBankQuarter/LindenCourt/LindenWing@-1700,0",
	},
	"OrangeryLodgings": {"Range2": &"EastBankQuarter/GardenCourt/GardenerLodging@0,2500"},
	"AdmiraltyCrossCourt": {"Range1": &"Infill/AdditionalFrontages/AdmiraltyWestRow@-7400,-18715"},
	"IsaacGardenLaneCourt": {"Range3": &"Infill/UrbanBlocks/IsaacWestFrontage@-1700,-8500"},
	"PalaceServiceCourt": {"Range0": &"Infill/UrbanBlocks/PalaceServiceHouse@-5300,-28500"},
}

const MERCHANT_HOUSES := ["NorthernMerchantHouse", "OuterBankCustodian", "GardenerLodging",
		"OuterBankSouthHouse", "MillionnayaCorner", "AdmiraltyWestRow", "PalaceServiceHouse"]


func build(district: Node3D, paving: Material, flagstone: Material) -> void:
	var plots := Geometry.group(district, "ResidentialCourts")
	var builder := Court.new()
	var frontages := Frontages.new()
	for parcel in PARCELS:
		var block := builder.build(plots, parcel[0], parcel[1], parcel[2], parcel[3], parcel[4],
				parcel[5], Color(parcel[6]), null if parcel[8] else paving, 0.0, parcel[7], 0.0,
				Frontages.outward_offsets(parcel[0]))
		frontages.add_pavement(block, flagstone)
		var predecessors: Dictionary = PREDECESSORS.get(parcel[0], {})
		for wing_name: String in predecessors:
			var wing := block.get_node(NodePath(wing_name))
			var record := wing.get_meta(&"city_building") as Record
			record.id = predecessors[wing_name]
			record.title = String(record.id).get_file().get_slice("@", 0)
			record.district = String(record.id).get_slice("/", 0)
			if record.title in MERCHANT_HOUSES:
				record.purpose = &"merchant_house"

		match block.name:
			&"LindenFountainCourt":
				_threshold(block, Vector2(122, -43), Vector2(122, -35), 2.0, 0.025, 0.045, paving)
			# The orangery already meets GardenLane. An overlay here would cross
			# EastBankResident10's walking circuit at x = 142.
			&"SouthernCornerCourt":
				_threshold(block, Vector2(7.825, 54.9), Vector2(7, 54.9), 2.0, Court.PAVING_Y, 0.065, paving)
			&"NorthernQuayCourt":
				_threshold(block, Vector2(44.825, -137.4), Vector2(44, -137.4), 2.0, Court.PAVING_Y, 0.0, paving)
			&"WestBoundaryCourt":
				# The iron quay parapet is to the west: meet the historic
				# Admiralty walk on the landward side, not across the railing.
				_threshold(block, Vector2(-82.4,-262.7), Vector2(-82.4,-259.9), 2.0, Court.PAVING_Y, 0.025, paving)
				_threshold(block, Vector2(-81.4,-260.9), Vector2(-68.5,-260.9), 2.0, 0.025, 0.025, paving)

	CadastralInventory.finalize(district)


# A real threshold: its ends meet the old public paving and inside floor
# at their respective grades. Do not blanket-pave the road or the garden.
func _threshold(block: Node3D, world_a: Vector2, world_b: Vector2, width: float,
		y_a: float, y_b: float, paving: Material) -> void:
	var center := Vector2(block.position.x, block.position.z)
	var a := world_a - center
	var b := world_b - center
	var delta := b - a
	var cross := delta.normalized().orthogonal().abs() * width * 0.5
	var rect := Rect2(a.min(b) - cross, delta.abs() + cross * 2.0)
	Geometry.graded_surface(block, "Threshold", rect, Vector2i.ONE,
			func(point: Vector2) -> float: return lerpf(y_a, y_b, (point - a).dot(delta) / delta.length_squared()),
			paving)
