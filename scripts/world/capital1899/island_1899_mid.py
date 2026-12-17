"""Playable 12th–15th Lines and the Alexandrinsky shelter in the compressed survey."""
from shapely.geometry import Polygon

from island_extension import GRID, EAST, NORTH, WEST, MIDDLE, SMALL, NORTH_CORNER, SOUTH_CORNER


QUAY_V = 32
KAMA_V = -166
TWELVE = GRID.line((-94, QUAY_V), (-94, KAMA_V))
FOURTEEN = GRID.line((-141, QUAY_V), (-141, KAMA_V))
BOLSHOY = GRID.line((-47, 0), (-141, 0))
SREDNY = GRID.line((-47, MIDDLE), (-141, MIDDLE))
MALY = GRID.line((-47, SMALL), (-141, SMALL))
NIKOLAEVSKAYA = GRID.line((-47, QUAY_V), (-141, QUAY_V))
KAMSKAYA = GRID.line((-47, KAMA_V), (-141, KAMA_V))
ROADS = [(11, BOLSHOY), (9, SREDNY), (7, MALY), (7, NIKOLAEVSKAYA),
         (6.3, KAMSKAYA), (7.5, TWELVE), (7.5, FOURTEEN)]

# Share the exact edge with the first tessellation. This remains one island,
# with a gap to the opposite banks and to the Matisov horizon.
NORTH_END, SOUTH_END = GRID.point(-162, -177), GRID.point(-160, 42)
PATCH = Polygon([NORTH_CORNER, NORTH_END, GRID.point(-160, -168), SOUTH_END, SOUTH_CORNER])
HORIZON = GRID.line((-186, -177), (-162, -177), (-160, -168), (-160, 42), (-186, 42))

AXIS_EXTENSIONS = {"Большой проспект В.О.": BOLSHOY[1],
                   "Средний проспект В.О.": SREDNY[1],
                   "Малый проспект В.О.": MALY[1]}
NAMES = [
    ["13-я линия В.О.", 5.55, TWELVE, "12-я линия В.О."],
    ["15-я линия В.О.", 5.55, FOURTEEN, "14-я линия В.О."],
    ["Николаевская набережная", 5.35, NIKOLAEVSKAYA],
    ["Камская улица", 4.95, GRID.line((-94, KAMA_V), (-141, KAMA_V))],
]


def names(rows):
    # One uninterrupted name per prospect. Preserve the old distances and
    # per-side priority; the Small Prospect was stored west last.
    return [[*row[:2], row[2] + [MALY[1]]] if row[0] == "Малый проспект В.О." else
            [*row[:2], [AXIS_EXTENSIONS[row[0]], *row[2]]] if row[0] in AXIS_EXTENSIONS else row
            for row in rows] + NAMES


def plot(u, v, w, d, floors, yaw=0, shop=""):
    lot = GRID.lot(u, v, w, d, floors, yaw)
    return (*lot, "", shop) if shop else lot


# Period-appropriate infill, not surveyed copies of today's buildings.
# Road frontage, granitic walk, shorter wing, and genuinely open courtyards.
LOTS = [
    plot(-75.7, 13.2, 20.7, 10.4, 3, NORTH, "ЧАЙНАЯ"),
    plot(-76.4, 22.7, 20.4, 7.4, 2),
    plot(-104.55, 13.25, 9.5, 10.35, 3, NORTH),
    plot(-120.2, 13.6, 21.1, 11.1, 4, NORTH, "БАКАЛЕЯ"),
    plot(-104.7, 23.2, 10, 6.3, 3),
    plot(-121.3, 23.1, 21.25, 6.55, 3),
    plot(-83, -19.2, 13.6, 9.6, 3, WEST),
    plot(-82.5, -33.2, 12.65, 10.9, 4, WEST),
    plot(-75.4, -58.6, 22.7, 11.25, 3, NORTH),
    plot(-110.5, -59.2, 15.1, 10.4, 3, NORTH),
    plot(-127.2, -59.15, 15.3, 10.6, 3, NORTH, "БУЛОЧНАЯ"),
    plot(-76.45, -123.85, 20.25, 10.85, 3, NORTH),
    plot(-105.05, -125.0, 10.1, 8.95, 2, NORTH),
    plot(-121.9, -124.9, 21.3, 9.05, 3, NORTH),
    # Between the Small Prospect and Smolenka: shorter, lower frontages.
    plot(-80, -146.41, 12.7, 11.6, 2),
    plot(-110, -147.2, 17.9, 13.6, 3),
    plot(-128.8, -146.7, 12.3, 12.65, 2),
    plot(-109.1, -158.25, 17, 4.9, 2, NORTH),
    plot(-128.9, -158.3, 12.5, 4.65, 2, NORTH),
    # Western side of 15th Line, leaving the western continuation free.
    *[plot(-152, v, w, 10.1, floors, EAST) for v, w, floors in (
        (18.2, 13.2, 3), (-16.4, 17.4, 3), (-37.9, 23.4, 2),
        (-58.1, 15.4, 3), (-87.2, 18, 3), (-108.8, 23.8, 2),
        (-124.8, 7.1, 2), (-149.4, 17.8, 2))],
]
COURTS = [
    (*plot(-79, -46.25, 12.0, 17.6, 3, WEST), 0),
    (*plot(-77.35, -98.8, 35.1, 21.3, 3, WEST), 0),
    (*plot(-117.3, -95.89, 29.8, 33.1, 3), 1),
]
# Ordered spine, long south wing, short north wing. Front of the spine
# faces 14th Line; the wings meet it without capping the public court.
# The hidden north-wing joint leaves 12 mm for rounded rotations in JSON.
SHELTER = [
    plot(-107.5, -30, 37, 8.5, 3, WEST),
    plot(-122.0, -17, 20.5, 11, 3),
    plot(-119.012, -43, 14.5, 11, 3, NORTH),
]
GARDEN = Polygon(GRID.line((-134.9, -11.1), (-102.8, -11.1), (-102.8, -7.55), (-134.9, -7.55)))
COURT_COBBLES = Polygon(GRID.line((-135.1, -36.66), (-111.77, -36.66),
                                   (-111.77, -23.34), (-135.1, -23.34)))

WALKS = [[*GRID.point(*a), *GRID.point(*b)] for a, b in (
    ((-56, 6.48), (-87, 6.48)), ((-102, 6.48), (-135, 6.48)),
    ((-98.62, -17), (-98.62, -56)), ((-136.38, -57), (-136.38, -19)),
    ((-132.6, -30), (-115.4, -30)), ((-132, MIDDLE-5.45), (-101, MIDDLE-5.45)),
    ((-89.36, -79), (-89.36, -125)), ((-102, SMALL-4.46), (-132, SMALL-4.46)),
    ((-133, KAMA_V+4.08), (-101, KAMA_V+4.08)),
    ((-133, QUAY_V-4.47), (-101, QUAY_V-4.47)),
)]
LAMPS = GRID.line((-63, -6.68), (-108, -6.68), (-145.79, -21), (-145.79, -47),
                  (-98.53, -8.34), (-89.16, -58), (-125, MIDDLE+5.69),
                  (-65, MIDDLE-5.55), (-98.71, -97), (-112, SMALL+4.56),
                  (-102.5, KAMA_V-4.17), (-69.4, QUAY_V+4.51))
