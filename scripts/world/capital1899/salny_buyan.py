"""Kolomna: Salny Buyan after the 1897 plan; separate from the story map."""
from math import pi, sin, cos
from shapely.geometry import LineString, Point, Polygon, box
from shapely.ops import unary_union

from historic_sites import outline

ISLAND = "Сальный буян"
BRIDGE = "Сальнобуяновский мост"
QUAY = "Корабельная набережная"
WAREHOUSES = "Амбары Сального буяна"
SERVICE = "Складской проезд Сального буяна"

# Do not cross the old west backdrop's southern seam (z = -290). The
# shallow southern side of the island is compressed towards the west.
LAND = Polygon([(-579,-357),(-550,-359),(-529,-355),(-526,-350),
                (-525.5,-337),(-528,-320),(-535,-305),(-558,-303),
                (-578,-307),(-589,-319),(-590,-340),(-586,-351)])
# Recover open river surrounding the new island from the non-playable
# horizon sheet. Neither Matisov's existing land nor its roads are cut.
WATER_APERTURE = LAND.buffer(13.5)
ENTER = [(-495,-346),(-534.3,-346),(-538,-351.8),(-575,-351.8)]
YARD_LANE = [(-534.3,-346),(-532,-336),(-533.1,-321),(-537.5,-311),(-543,-309.5),(-569,-309.5)]
ROADS = [(5.8,ENTER),(5.2,YARD_LANE)]
APPROACH = box(-534,-354,-504,-338)
NAMES = [
    [BRIDGE,4.7,[(-509,-346),(-526,-346)]],
    [QUAY,4.2,ENTER[1:]],
    [SERVICE,3.8,YARD_LANE],
]
# Unwindowed exterior ranges around the real loading court. The two
# front wings join the vault in the GDScript builder, across 4 cm joints.
WINGS = [
    [-573.05,-340.85,15.92,4.9,pi,"portico"],
    [-544.75,-340.85,12.12,4.9,pi,"portico"],
    [-578.5,-328.45,19.5,4.35,pi*.5,"back"],
    [-542.4,-328.45,19.5,4.2,-pi*.5,"back"],
    [-560.8,-316.25,33.2,4.0,0,"back"],
]
PORTAL = [-558,-340.85,14.0,4.9,pi]
PIERS = [[-558 - x,-340.85,w,4.9,pi] for x,w in
         [(-6.465,1.07),(-3.48,1.72),(3.48,1.72),(6.465,1.07)]]
# Two modest work buildings, not undocumented residential palaces.
ANNEXES = [
    [-583.3,-327.1,6.1,3.6,-pi*.5,"watch"],
    [-547.35,-320.85,4.6,3.32,-pi*.5,"scale"],
]
PINS = [
    [ISLAND,[-558,-332]],
    [WAREHOUSES,[-558,-344]],
    [BRIDGE,[-517.5,-346]],
    [QUAY,[-568,-351.8]],
    [SERVICE,[-549,-309.5]],
]
LAMPS = [(-551,-355.6),(-574.5,-347.82),(-553.8,-347.8),(-528.8,-339),
         (-545.45,-313.26),(-570.8,-332),(-546,-326.4)]
WALKS = [
    (-572,-355.65,-557,-355.65),
    (-569,-347.72,-555.4,-347.72),
    # Keep one worker using the vault but put their initial position and
    # walk along the side, not across the middle of the carriage passage.
    (-559.52,-343.9,-559.52,-322.55),
    (-567,-332.8,-550,-332.8),
    (-549,-312.62,-565,-312.62),
]


def crossing(land):
    channel = LineString(ENTER[:2]).difference(land)
    a, b = channel.coords
    return [BRIDGE, *a, *b, 9.37]


def extend(roads, paving, strip):
    roads.extend(ROADS)
    # Continuous one-level setts under the three real openings and on the
    # apron. No pavement colliders are stacked over the carriage route.
    apron = LAND.buffer(-2.2).intersection(box(-584,-348,-531,-314))
    carriage = unary_union([strip(path,w+3.75) for w,path in ROADS])
    walls = unary_union([outline(lot) for lot in WINGS+ANNEXES+PIERS])
    paving.append(apron.difference(carriage.union(walls)))


def audit(plan, land, streets, walks, occupied, barriers, horizon):
    close, = [part for part in land.geoms if part.contains(Point(-558,-331))]
    assert close.symmetric_difference(LAND).area < .1
    assert min(close.distance(part) for part in land.geoms if not part.equals(close)) > 12.
    assert close.distance(horizon) > 13.
    name,x,z,a,b,w = plan["salny_bridge"]
    assert name == BRIDGE and z == b == -346
    axis = LineString([(x,z),(a,b)])
    assert 15 < axis.length < 20 and axis.intersection(land.buffer(-.002)).is_empty
    assert axis.distance(barriers) > 4.5
    assert streets.union(walks).buffer(.002).covers(axis.buffer(w/2-.02,cap_style=2))
    for sign in (-1,1):
        p = Point((a+x)*.5,z+sign*7.0)
        assert not land.union(horizon).union(streets).union(walks).covers(p)
    # All three portals stay contiguous at street level. The roofing and
    # curved soffit that close only the top are audited separately in Godot.
    for center,clearance in [(-558,2.38),(-552.865,.77),(-563.135,.77)]:
        path = LineString([(center,-345),(center,-337)])
        assert land.contains(path.buffer(clearance)) and path.distance(occupied) > clearance
    for route in WALKS:
        path = LineString([route[:2],route[2:]])
        assert min(path.distance(occupied),path.distance(barriers),
                   min(path.distance(Point(p)) for p in LAMPS)) > .65, route
    for label,x0,z0,x1,z1,w in plan["north_links"]:
        assert close.disjoint(LineString([(x0,z0),(x1,z1)]).buffer(w/2)), label
    # Facade markers are real walking approaches, not just footprints.
    for x,z,w,d,yaw,_ in ANNEXES:
        path = LineString([(x+(d/2+r)*sin(yaw),z+(d/2+r)*cos(yaw)) for r in (.37,2.16)])
        clear = path.buffer(.28,cap_style=2)
        assert land.contains(clear) and occupied.disjoint(clear) and barriers.disjoint(clear), (x,z)
