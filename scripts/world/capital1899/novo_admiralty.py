"""Playable Galernaya approach and New Admiralty, on the compressed 1899 map."""
from math import cos, sin, pi, floor
from shapely.geometry import LineString, Point, Polygon
from shapely.ops import unary_union

from historic_sites import outline

# u continues Galernaya into the yard; v faces the Bolshaya Neva. The
# asymmetric bank leaves the earlier game estuary and island quays untouched.
ANGLE = .32
C, S = cos(ANGLE), sin(ANGLE)


def xy(u, v):
    return (-353 - u*C + v*S, -429 - u*S - v*C)


def road(points):
    return [xy(u, v) for u, v in points]


LAND = Polygon(road([(13, -9), (15, -20), (22, -23.2), (36, -18.2),
                     (49, -13.1), (58, -10.6), (64, -8.7), (69, -6.1), (71, -.7),
                     (71, 5), (65, 10.1), (58, 14.8), (51, 19.8), (46, 23.8),
                     (38, 23.1), (29, 21.7), (20, 20.25), (14.5, 18.5), (13, 9)]))
# Preserve the old Galernaya endpoint and the surviving house outside its
# cap. The slight turn is the compression seam, not a second bridge.
JOIN = [(-343,-420),(-347.0,-425.75),xy(0,0)]
DRIVE = JOIN + road([(18,0),(44,0),(53,0),(57,-.8)])
SERVICE = road([(44,0),(44,15.2),(49,15.2),(53.1,8.0),(53,0)])
ROADS = [(5.9, DRIVE), (4.4, SERVICE)]
APPROACH = LineString([xy(1,0),xy(16,0)]).buffer(6.7)
NAME = "Адмиралтейский мост"
NAMES = [
    [NAME, 4.65, road([(5.55,0),(13,0)])],
    ["Галерная улица", 4.2, [(-334,-420),*JOIN,xy(4.3,0)]],
    ["Главная аллея Нового Адмиралтейства", 4.6, road([(14,0),(57,-.8)])],
    ["Проезд между эллингами", 3.7, SERVICE],
]
# Facade orientation: +Z of a hall faces the river, not the approach.
YAW = pi - ANGLE
HALLS = [
    [*xy(21.3,11.95),7.05,13.78,YAW,"1838"],
    [*xy(34.15,13.07),9.35,16.26,YAW,"1893"],
    [*xy(31,-9.6),24.8,8.6,YAW,"office"],
    [*xy(23,-18.35),10.0,3.8,YAW,"store"],
    [*xy(63,-3.),3.3,6.45,YAW-pi/2,"store"],
]
PINS = [
    [NAME, xy(9.4,0)],
    ["Новое Адмиралтейство", xy(18.5,-1.7)],
    ["Главная аллея Нового Адмиралтейства", xy(25,0)],
    ["Проезд между эллингами", xy(44,11)],
    ["Старый каменный эллинг · 1838", xy(21.3,3.8)],
    ["Большой каменный эллинг · 1893", xy(34.15,3.8)],
    ["Контора Нового Адмиралтейства", xy(31,-3.85)],
]
# Stations for daylight-yard pedestrians. Add these after the R1 walkers.
WALKS = [(*xy(19.2,3.72),*xy(26.5,3.72)),
         (*xy(29.5,-3.73),*xy(40,-3.73)),
         (*xy(42.85,5.65),*xy(42.85,13.0)),
         (*xy(55.7,4.4),*xy(61.5,1.3))]
LAMPS = road([(17.8,4.03),(26.5,-4.04),(36.55,4.05),(45.85,-4.05),
              (47.05,11.1),(59,1.4)])
GATE = [*xy(16.85,0),YAW]


def span(land):
    """Return the wet crossing of the actual survey, not a fixed cutout."""
    wet = LineString([xy(0,0),xy(17.5,0)]).difference(land)
    a, b = wet.coords
    return [NAME,*a,*b,9.8]


def extend(roads, paving, strip):
    roads.extend(ROADS)
    # Paving between the hall blocks and at the loading apron; no curb overlay.
    occupied = unary_union([outline(lot) for lot in HALLS])
    lanes = unary_union([strip(path, width+3.9) for width,path in ROADS])
    paving.append(LAND.buffer(-1.6).difference(occupied.union(lanes)))


def audit(plan, land, streets, walks, occupied, barriers):
    """Check the rendered survey (including the millimetre-rounded deck)."""
    island = Point(xy(24,0))
    here, = [part for part in land.geoms if part.contains(island)]
    assert here.symmetric_difference(LAND).area < .12
    assert min(here.distance(part) for part in land.geoms if part is not here and not part.equals(here)) > 6.
    _,x,z,a,b,w = span(land)
    span_line = LineString([(x,z),(a,b)])
    assert 6 < span_line.length < 9
    sheet = streets.union(walks).buffer(.002)
    assert sheet.covers(span_line.buffer(4.48, cap_style=2))
    assert span_line.distance(barriers) > 4.55
    timber = unary_union([Polygon(r) for r in plan["timber_streets"]])
    assert timber.buffer(.002).covers(span_line.buffer(2.84,cap_style=2).difference(land))
    for walk in WALKS:
        line = LineString([walk[:2],walk[2:]])
        assert land.contains(line)
        assert min(line.distance(occupied),line.distance(barriers)) > .76, walk
        assert min(line.distance(Point(p)) for p in LAMPS) > .84, walk
    for p in LAMPS:
        pole = Point(p)
        assert land.covers(pole.buffer(.45)) and min(pole.distance(sh) for sh in (occupied,streets,barriers)) > .54, p
    # The protected western passage can still be sailed, apart from the
    # intentional separate bridge that joins Galernaya to the island.
    preserved = LineString([(-434,-425),(-389,-390),(-345,-353)]).buffer(22)
    assert preserved.disjoint(here)

    # The stores face the rear passage. In addition to non-overlapping
    # polygons, a player needs space out of the doorway and to turn.
    for x,z,w,d,yaw,_ in HALLS[2:]:
        bays = max(2,floor(w/2.85+.5))
        u = 0 if bays%2 else w/(2*bays)
        def door(r):
            return (x+u*cos(yaw)+(d/2+r)*sin(yaw),
                    z-u*sin(yaw)+(d/2+r)*cos(yaw))
        clear = LineString([door(.36),door(2.16)]).buffer(.29,cap_style=2)
        assert land.covers(clear) and occupied.disjoint(clear) and barriers.disjoint(clear), (x,z)
