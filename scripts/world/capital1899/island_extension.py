"""Westward continuation of the three V.O. prospects on the story map.

The prospect order and contiguous paired street sides follow the Strunsky
plan (1897). Fit the older eastern endpoints, not GIS metres; see docs.
"""
from math import atan, dist, hypot, pi
from shapely.geometry import Polygon
from shapely.ops import unary_union
from historic_sites import Site

# Rotate the entire survey once. Local u follows Bolshoy towards the Strelka;
# v runs along the Lines towards Bolshaya Neva. Each pair is ONE carriageway.
GRID = Site(-550, -501, atan(.4))
NORTH, EAST, WEST = pi, pi/2, -pi/2
MIDDLE = (-95 + 46*.4)/hypot(1, .4)
SMALL = -135
EIGHT = GRID.line((0, 32), (0, -166))
TEN = GRID.line((-47, 32), (-47, -166))
BIG = [(-505, -519), GRID.point(-47, 0)]
MID = [(-504, -596), GRID.point(-47, MIDDLE)]
LITTLE = [(-527, GRID.point(23*hypot(1,.4)-.4*SMALL, SMALL)[1]), GRID.point(-47, SMALL)]
# A narrow service street replaces the former playable boundary. This preserves
# its three walks, house entrances and gateway instead of leaving a false quay.
SERVICE = [(-527, -699), (-527, -462)]
QUAY = [TEN[0], EIGHT[0], (-527, -466)]
REAR = [TEN[-1], EIGHT[-1], (-527, -695)]
ROADS = [(11, BIG), (9, MID), (7, LITTLE), (7.5, EIGHT), (7.5, TEN),
         (6.2, SERVICE), (7, QUAY), (6.3, REAR)]
NAMES = [
    ["9-я линия В.О.", 5.55, EIGHT, "8-я линия В.О."],
    ["11-я линия В.О.", 5.55, TEN, "10-я линия В.О."],
    ["Большой проспект В.О.", 7.3, [BIG[1], BIG[0], (-321, -596)]],
    ["Средний проспект В.О.", 6.3, [MID[1], MID[0], (-370, -646)]],
    ["Малый проспект В.О.", 5.3, LITTLE],
]
# West side shared with background scenery; do not extend walkable land
# beneath that strip. Preserve both real water channels around the island.
NORTH_CORNER, SOUTH_CORNER = GRID.point(-66, -177), GRID.point(-66, 42)
EXTRA = Polygon([(-525,-711), GRID.point(0,-178), NORTH_CORNER, SOUTH_CORNER,
                 (-545,-451), (-525,-451)])
HORIZON = [(-696, -625), NORTH_CORNER, SOUTH_CORNER, (-696, -399)]

# Four small perimeter houses and one court originally stood across the
# planned axes. Turn them onto new frontages without resampling widths, floor
# counts, gate types, or the palette stream of any other neighbourhood.
REFIT = [
    (216, (-512.712, -582.886), 11.6, -16.7),
    (218, (-515.852, -597.105), 9.05, -31.4),
    (223, (-511.767, -515.884), 11.6, -43.7),
    (225, (-515.220, -527.012), 11.6, -54.0),
]
PRESS = (*GRID.lot(-22, -15.1, 31.4, 10, 2), "academy_press")
LOTS = [
    PRESS,
    # Service court on 9th Line behind the former Lopez house.
    GRID.lot(-12.2, -30, 18, 11.6, 3, EAST),
    GRID.lot(-12.2, -49.5, 20, 11.6, 3, EAST),
    GRID.lot(-36.0, -30, 18, 9.2, 3, WEST),
    GRID.lot(-36.0, -46.6, 14.2, 9.2, 2, WEST),
    GRID.lot(-30, -59, 21, 9.6, 3, NORTH),
    GRID.lot(26, -59, 17, 9.6, 3, NORTH),
    (-537.2, -535, 10.1, 9.5, EAST, 2),
    # North of Sredny: modest street walls and open court yards.
    GRID.lot(-34.2, -89, 11.7, 21.3, 3),
    GRID.lot(-35.2, -115, 27, 11.1, 2, WEST),
    GRID.lot(-13, -124, 13, 9.5, 3, NORTH),
    GRID.lot(12, -115.1, 27, 11.5, 3, WEST),
    GRID.lot(38.6, -85.8, 21.5, 14, 3),
    GRID.lot(54, -122.3, 19.8, 13, 2, NORTH),
    # Low workshops back onto the near branch of Malaya Neva.
    GRID.lot(-13.5, -150.8, 14, 18, 2),
    GRID.lot(-30.8, -150.8, 19, 18, 2),
    GRID.lot(15, -150.8, 17, 18, 2),
    GRID.lot(35, -150.8, 21.5, 18, 3),
    GRID.lot(58, -150.8, 22.8, 18, 2),
    # The north-west edge of the next block already faces 11th Line.
    *[GRID.lot(-57.8, v, w, 9.1, floors, EAST) for v, w, floors in (
        (-150, 18, 2), (-119, 18, 2), (-100, 19, 3), (-84.3, 11.5, 2),
        (-53.5, 20, 3), (-35, 16, 3), (-17.6, 17, 3), (16.5, 16.9, 3))],
    GRID.lot(-35.9, 16.5, 10, 17, 3, NORTH),
]
COURTS = [
    (*GRID.lot(-16.9,-89.4,21.1,21.7,3), 1),
    (*GRID.lot(-15.9,-110.1,17.2,18.3,3,EAST), 0),
    (*GRID.lot(16.55,-89.6,20.2,21.7,3), 2),
    (*GRID.lot(31,-117,23,23.5,3,NORTH), 3),
]
WALKS = [[*GRID.point(*a), *GRID.point(*b)] for a,b in (
    ((-8,-6.32),(-39,-6.32)), ((-42.37,-57),(-42.37,-12)),
    ((4.6,-14),(4.6,-60)), ((-4.6,-120),(-4.6,-80)),
    ((8,-76.05),(44,-76.05)), ((-10,-139.3),(-38,-139.3)),
    ((-39,27.7),(-8,27.7)), ((55,-130.72),(12,-130.72)),
)]
LAMPS = GRID.line((-33,6.65),(15,6.65),(-51.9,-39),(-4.88,-42),
                  (-23,MIDDLE+5.73),(32,MIDDLE+5.73),(-51.9,-109),
                  (4.9,-116),(-26,-130.35),(34,-139.7),(-41.98,-143))


def extend(roads, lots, courts, greens, paving, strip):
    """Run after street_links.survey so the original seeded parcels stay stable."""
    for index, before, u, v in REFIT:
        old = lots[index]
        assert dist(before,old[:2]) < .001
        lots[index] = list(GRID.lot(u, v, old[2], old[3], old[5], WEST))
    old = courts[57]
    assert dist((-511.82,-498.626),old[:2]) < .001
    courts[57] = [*GRID.lot(-20,16.7,old[2],old[3],old[5],NORTH),old[6]]
    roads.extend(ROADS)
    lots.extend(LOTS)
    courts.extend(COURTS)
    # Trim only the old street ends; no lawns or dark patches on new paving.
    cut = unary_union([strip(path,w+4.) for w,path in ROADS])
    for layer in (greens,paving):
        layer[:] = [p.difference(cut) if p.intersects(cut) else p for p in layer]
