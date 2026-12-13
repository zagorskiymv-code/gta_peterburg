@tool
extends RefCounted
## Surveyed returns of the existing box lots. Keyed by full address (not
## style/seed) so a repetition of the same design elsewhere stays untouched.
## Visible spans, in metres along each local wall, run from its meeting with
## the named perpendicular wing to the other jamb or corner. Opposite wings
## can be built later; never depend on scene order or physics at build time.
const SPANS := {
	&"Buildings/SouthTenement@-1300,4115": {2: Vector2(-1.45,8.65)}, # SouthStreetCorner
	&"Buildings/InnerQuayWarehouse@3535,-1210": {2: Vector2(-2.55,6.70)}, # NorthCourtRange
	&"Infill/UrbanBlocks/MainStreetWesternBlock/CrossingCorner@-1595,-1600": {2: Vector2(-2.45,8.95)}, # LaneShop
	&"Infill/SouthernPerimeterBlocks/CompletedStreetBlocks/MainStreetNorthWing@2030,-1725": {
		1: Vector2(-2.60,-0.75)}, # EastNorth
	&"Infill/ConnectedWellCourtyards/SouthWestWing@6000,-14050": {0: Vector2(-5.0,10.3)}, # SouthEnd
	&"Infill/ConnectedWellCourtyards/SouthEastWing@8450,-14450": {0: Vector2(-11.25,9.0)}, # CrossEast / SouthEnd
	&"Infill/ConnectedWellCourtyards/NorthEastWing@8450,-17455": {0: Vector2(-14.95,12.30)}, # NorthEnd / CrossEast
	&"Infill/ConnectedWellCourtyards/SouthEndWing@7185,-13200": {3: Vector2(-3.5,-2.0)}, # SouthEast
	&"Infill/ConnectedWellCourtyards/CrossWingWest@6600,-15900": {3: Vector2(1.80,3.25)}, # NorthWest
	&"Infill/UrbanBlocks/EastPalaceCourt/GardenSouthReturn@8447,-19575": {
		0: Vector2(2.975,4.025), 1: Vector2(-2.25,-0.75)}, # QuayLodging / NorthEnd
}

# At these three T-junctions the neighbour covers the original centre line
# (or the edge of a door leaf). Shift the entire entrance bay and address
# marker together; there is no separate room, gate or collision to relocate.
const PORTALS := {
	&"Infill/AdditionalFrontages/QuayMerchant@3555,5780": -1.75, # LowerCourtSouthRange
	&"Infill/UrbanBlocks/QuayLodging@8500,-20100": 1.95, # GardenEastRange
	&"Infill/AdditionalFrontages/QuayCustoms@3535,705": -0.70, # SouthCourtRange
}

const SLENDER_RETURN := &"Infill/UrbanBlocks/EastPalaceCourt/GardenSouthReturn@8447,-19575"


static func axes(id: StringName, side: int, span: float, bays: int) -> Dictionary:
	var offsets := {}
	if side == 0 and PORTALS.has(id):
		offsets[bays >> 1] = PORTALS[id]
	if not SPANS.has(id) or not SPANS[id].has(side):
		return offsets
	var interval: Vector2 = SPANS[id][side]
	var pitch := span / bays
	# Use the midpoint on short returns. At a longer stop, allow 0.585 m
	# for the stone sill plus the adjoining 0.315 m projecting surround.
	var margin := minf(0.96, (interval.y - interval.x) * 0.5)
	for i in bays:
		var x := (i+0.5)*pitch - span*0.5
		if bays > 1 and (x < interval.x-0.40 or x > interval.y+0.40):
			continue # Behind the joined wall; may emerge above the lower roof.
		var station := clampf(x, interval.x+margin, interval.y-margin)
		if id == SLENDER_RETURN and side == 0:
			station -= 0.04 # reserve the corner drain
		if not is_equal_approx(station,x):
			offsets[i] = station
	return offsets


static func dormer(id: StringName, x: float) -> float:
	# Clear the taller neighbour's adjacent cornice and the exposed top
	# casement of GardenEastRange, not just the wall at the eaves.
	if id == &"Infill/SouthernPerimeterBlocks/CompletedStreetBlocks/OuterQuayFrontLink@8300,2295":
		return minf(x,2.45)
	if id == &"Infill/UrbanBlocks/QuayLodging@8500,-20100" and x < 0.0:
		return -2.50
	return x
