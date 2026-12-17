"""Westward continuation to the 21st Line and late-Imperial Smolensk Field."""
from shapely.geometry import Polygon

from island_extension import GRID, EAST, NORTH, WEST, MIDDLE, SMALL
from island_1899_mid import KAMA_V, QUAY_V, NORTH_END, SOUTH_END, plot


SIXTEEN = GRID.line((-188, QUAY_V), (-188, KAMA_V))
EIGHTEEN = GRID.line((-235, QUAY_V), (-235, SMALL))
TWENTY = GRID.line((-282, QUAY_V), (-282, MIDDLE))
BOLSHOY = GRID.line((-141, 0), (-329, 0))
SREDNY = GRID.line((-141, MIDDLE), (-318, MIDDLE))
MALY = GRID.line((-141, SMALL), (-235, SMALL))
KAMSKAYA = GRID.line((-141, KAMA_V), (-188, KAMA_V), (-207,-163.6), (-217,-154))
NIKOLAEVSKAYA = GRID.line((-141, QUAY_V), (-329, QUAY_V))
# A short narrow segment fits past the unchanged 15th Line frontage.
SREDNY_EAST = GRID.line((-141,MIDDLE),(-160.5,MIDDLE))
SREDNY_WEST = [SREDNY_EAST[-1], SREDNY[-1]]
ROADS = [(11,BOLSHOY),(6.45,SREDNY_EAST),(9,SREDNY_WEST),(7,MALY),(6.3,KAMSKAYA),(7,NIKOLAEVSKAYA),
         (7.5,SIXTEEN),(7.5,EIGHTEEN),(7.5,TWENTY)]

# This fulfills the historical network without drawing streets through the
# field or replacing any earlier land. Smolenka continues outside the grid.
WEST_EDGE = [(-190,-177),(-214,-169.4),(-247,-156),(-283,-151),(-313,-142),
             (-336,-123),(-343,-91),(-345,-56),(-345,42)]
PATCH = Polygon([NORTH_END, *GRID.line(*WEST_EDGE), SOUTH_END, GRID.point(-160,-168)])
HORIZON = GRID.line(*WEST_EDGE[-3:], (-373,42), (-373,-107), (-345,-130), (-336,-123))
NAMES = [
    ["17-я линия В.О.",5.55,SIXTEEN,"16-я линия В.О."],
    ["19-я линия В.О.",5.55,EIGHTEEN,"18-я линия В.О."],
    ["21-я линия В.О.",5.55,TWENTY,"20-я линия В.О."],
]
CONTINUATIONS = {"Большой проспект В.О.": (BOLSHOY, True),
                 "Средний проспект В.О.": (SREDNY, True),
                 "Малый проспект В.О.": (MALY, False),
                 "Камская улица": (KAMSKAYA, False),
                 "Николаевская набережная": (NIKOLAEVSKAYA, False)}


def names(rows):
    result = []
    for row in rows:
        path, prepend = CONTINUATIONS.get(row[0], ([],False))
        ext = path[1:]
        axis = [*reversed(ext),*row[2]] if prepend else [*row[2],*ext]
        result.append([*row[:2],axis,*row[3:]])
    return result+NAMES


# Leave Smolenskoe Field largely open west of 19th Line. The Middle
# Prospect crosses its southern edge; it is not replaced by a formal park.
FIELD = Polygon(GRID.line((-242,-78.8),(-321,-78.8),(-333,-93),(-324,-119),
                          (-306,-135),(-281,-144),(-250,-147),(-242,-139)))
FIRE_COURT = Polygon(GRID.line((-298.9,-7.25),(-336.7,-7.25),(-336.7,-40.7),
                               (-325.94,-40.7),(-325.94,-24.15),(-298.9,-11.68)))
# Street range, rear stroke of the T, and the separate former stable.
# Leave a visual expansion joint under the roof for survey millimetres.
FIRE_BUILDINGS = [
    plot(-313,-17.85,27.8,12.4,2),
    plot(-313,-30.062,12.3,12.,2,NORTH),
    plot(-332.15,-45.1,13.4,9.1,1,EAST),
]
PINS = [
    ["Васильевская пожарная часть · Большой проспект В.О. 73", GRID.point(-313,-10.4)],
    ["Смоленское поле",GRID.point(-284,-110)],
]
LOTS = [
    # Quiet east side of 16th Line in the old island direction.
    *[plot(-177, v, w, 10.1, floors, WEST) for v,w,floors in (
        (17.,13.3,3),(-17.15,17.4,4),(-39,23.1,3),
        (-58.2,12.5,3),(-117.9,19.55,2),(-149.7,15.2,2))],
    # Merchant frontage, street walls and port warehouses.
    plot(-200.2,13.2,12.0,10.2,3,NORTH,"ЛАВКА"),
    plot(-217.4,13.3,20.9,10.35,3,NORTH),
    plot(-200.3,22.7,11.8,7.6,3),
    plot(-218.6,22.9,20.8,7.35,3),
    plot(-247.5,13.4,12.75,10.65,3,NORTH,"САПОЖНИКЪ"),
    plot(-264.85,13.3,19.65,10.35,4,NORTH),
    plot(-248.2,22.8,13.8,7.42,3),
    plot(-265.9,22.7,18.55,7.52,2),
    plot(-296.4,12.65,14.4,9.25,2,NORTH,"ДРОВА"),
    plot(-315.7,12.55,20.9,9.1,3,NORTH),
    plot(-296.5,22.6,14.5,7.8,2),
    plot(-316,22.4,21.0,8.05,2),
    # Between Bolshoy and Sredny: modest tenements and one open yard.
    plot(-200,-13.1,11.3,10.15,3),
    plot(-217.75,-13.15,19.2,10.35,4,0,"СУКНА"),
    plot(-247,-12.95,12.4,10.05,3),
    plot(-265.8,-13.05,20.5,10.25,3,0,"БАКАЛЕЯ"),
    plot(-247.25,-58.72,11.9,11.3,3,NORTH),
    plot(-265.65,-58.8,20.1,11.15,3,NORTH),
    plot(-246.6,-40.15,17.4,10.1,3,EAST),
    plot(-270.95,-39.2,16.3,10.4,3,WEST),
    # Companion civic building on the corner of 21st, set apart from depot A.
    plot(-293.8,-14.45,9.75,12.95,3),
    plot(-294.15,-42.7,16.4,12.4,2,EAST),
    # North of Sredny, regular building lines thin out before the field.
    plot(-223.9,-97.8,27.6,10.48,2,WEST),
    plot(-223.9,-121,16.55,10.4,3,WEST),
    plot(-202.5,-146.5,14.9,11.55,2),
    plot(-226,-145.9,13.55,10.45,2),
    plot(-165.7,-155.9,10.4,8.2,2,NORTH),
]
COURTS = [
    (*plot(-171.73,-92.65,27.3,21.15,3,WEST),1),
    (*plot(-211.6,-49.7,31.0,29.9,3,NORTH),0),
    (*plot(-205.7,-100.7,29.2,23.0,3,EAST),3),
]

WALKS = [[*GRID.point(*a), *GRID.point(*b)] for a,b in (
    ((-151,6.52),(-179,6.52)), ((-197,-6.54),(-228,-6.54)),
    ((-246,6.5),(-272,6.5)), ((-183.39,-12),(-183.39,-62)),
    ((-239.67,-12),(-239.67,-61)), ((-245,MIDDLE+5.47),(-273,MIDDLE+5.47)),
    ((-197,SMALL-4.48),(-225,SMALL-4.48)), ((-179,KAMA_V+4.15),(-151,KAMA_V+4.15)),
    ((-196,QUAY_V-4.45),(-224,QUAY_V-4.45)),
    ((-323,-8.59),(-302,-8.59)), ((-332.8,-14),(-332.8,-34.5)),
)]
LAMPS = GRID.line((-165,MIDDLE+5.65),(-209,6.65),(-272,-6.57),
                  (-192.8,-24),(-230.18,-46),(-277.14,-28),(-286.82,-53),
                  (-220,MIDDLE-5.62),(-301,MIDDLE+5.63),(-205,SMALL+4.63),
                  (-165,KAMA_V-4.14),(-173,QUAY_V+4.46),(-268,QUAY_V-4.48),(-318,6.7))
