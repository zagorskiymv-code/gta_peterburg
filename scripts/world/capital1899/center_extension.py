"""Kolomna extension on the main, compressed survey; see docs/petersburg1899/center-expansion.md."""
from math import dist, pi
from shapely.geometry import LineString, Point, Polygon, box
from shapely.ops import unary_union

from historic_sites import outline

# Matisov Island: Moika side, narrow Pryazhka, then back up the Neva.
# This *replaces* the unplayable western horizon, not the river surface.
LAND = Polygon([(-501,-365),(-460,-373),(-420,-370),(-410,-363),
                (-410,-320),(-427,-296),(-476,-293),(-507,-303),
                (-510,-340),(-505,-360)])
HORIZON = [(-696,-290),(-696,-355),(-565,-404),(-540,-397),(-536,-365),(-535,-325),(-539,-290)]
APPROACH = box(-418,-333,-387,-320)

# Officer Street reached a timber crossing. Matisov Lane bends into
# Zavodskaya, not directly onto the factory floor. Keep the towpath continuous.
AXIS = [(-371.32,-326.2),(-418,-326.2),(-426,-326.2),(-437,-346)]
ZAVOD = [(-418,-346),(-437,-346),(-467,-346),(-497,-346)]
FERRY = [(-467,-364),(-467,-346),(-467,-302)]
QUAY = [(-418,-358),(-418,-346),(-418,-326.2),(-418,-321),(-436,-303),(-467,-302)]
ROADS = [(5.8,AXIS),(6.4,ZAVOD),(5.6,FERRY),(5.4,QUAY)]
NAMES = [
    ["Банный мост",4.8,[(-394,-326.2),(-410,-326.2)]],
    ["Матисов переулок",4.2,AXIS[1:]],
    ["Заводская улица",4.35,ZAVOD],
    ["Перевозная улица",4.1,FERRY],
    ["набережная реки Пряжки",3.9,QUAY],
]
WALKS = [
    (-426,-349.98,-448,-349.98),
    (-470.65,-324,-470.65,-339),
    (-414.4,-351,-414.4,-332),
    (-451,-367.5,-430,-366),
]
LAMPS = [(-387,-322.15),(-414.3,-322.1),(-442,-341.75),(-463.3,-333),
         (-462.7,-305.95),(-471,-352),(-488,-342)]
LOTS = [
    # North frontage of Zavodskaya; granite service apron to the Moika.
    [-426.6,-356.9,7.2,10.4,0,3,"ochre"],
    [-436.3,-357.5,11.1,11.6,0,4,"pearl"],
    [-447.45,-357,10.4,10.6,0,2,"brick"],
    [-457.45,-357.5,8.8,11.6,0,3,"cream"],
    # Accommodation between the works, ferry street and the turning quay.
    [-479.4,-311,13,12,pi*.5,3,"burnt"],
    [-478.7,-322.7,8.9,11.3,pi*.5,2,"cream"],
    [-481.8,-333.5,10,10,pi,2,"brick"],
    [-493.4,-333.5,12.9,10,pi,2,"ochre"],
    [-502.8,-318.2,12.1,5.7,-pi*.5,3,"brick"],
    [-492.2,-303.8,10.4,6.6,-.311,2,"rose"],
]
COURTS = [[-452,-318.5,19,19,-pi*.5,3,2]]
# First property is Gurdin's two-storey baths; the remaining two are
# factory halls, not street tenements. Their renderer reuses the brick bays.
HALLS = [
    [-435.4,-321.6,12.9,7.7,2.078],
    [-485.4,-357.7,25.3,11.6,0],
    [-492.3,-319,10.6,10.6,pi],
]


def span(land):
    """Use actual waterline intersections, including the oblique far bank."""
    channel = LineString(AXIS[:2]).difference(land)
    a, b = channel.coords
    return ["Банный мост",*a,*b,9.4]


def survey(roads, lots, courts, plazas, greens, paving, strip):
    # Move the one generic quay house in the opening. Preserve lot order,
    # dimensions, height and both legacy RNG predicates; no campaign edits.
    house, = [l for l in lots if dist(l[:2],(-383.194,-322.373)) < .002]
    house[0], house[1], house[4] = -451.8, -334.85, pi
    roads.extend(ROADS)
    lots.extend(LOTS)
    courts.extend(COURTS)
    # Pave the freight yard, not the water, walls or bridgehead.
    apron = LAND.buffer(-3.55).intersection(box(-505,-364,-470,-301))
    frontage = unary_union([strip(line,w+3.9) for w,line in ROADS])
    avoid = unary_union([outline(lot) for lot in LOTS+HALLS])
    paving.append(apron.difference(frontage.union(avoid)))
    greens.append(box(-456,-369,-434,-365))


def audit(plan, land, streets, walks, occupied, barriers):
    """Exercise serialized sheets rather than merely the drawing constants."""
    timber = unary_union([Polygon(r) for r in plan["timber_streets"]])
    _,x,z,u,v,width = span(land)
    axis = LineString([(x,z),(u,v)])
    assert 13 < axis.length < 20
    # The Kolomna abutment meets the deck obliquely; its dry triangle
    # remains paved with setts. Every wet cross section must be timber.
    assert timber.buffer(.002).covers(axis.buffer(2.85,cap_style=2).difference(land))
    assert streets.union(walks).buffer(.002).covers(axis.buffer(width/2-.01,cap_style=2))
    assert axis.distance(barriers) > 4.5
    assert all(not Polygon(ring).intersects(LAND) for ring in plan['horizon'])
    assert land.buffer(.002).covers(LAND)
    for x,z,u,v in WALKS:
        path = LineString([(x,z),(u,v)])
        assert land.contains(path) and min(path.distance(barriers),path.distance(occupied)) > .85
        assert all(path.distance(Point(p)) > .85 for p in LAMPS)
    for p in LAMPS:
        assert land.covers(Point(p).buffer(.45))
        assert min(Point(p).distance(s) for s in (streets,occupied,barriers)) > .55, p
