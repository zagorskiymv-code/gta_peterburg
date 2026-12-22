"""Hand-fitted site plans in the compressed 1899 coordinate system.

Local u points along the facade, v into the site. Positive yaw turns towards
the north, as for Godot Basis(Vector3.UP, yaw). See docs/petersburg1899.
"""
from math import atan, sin, cos, pi
from shapely.geometry import LineString, Point, Polygon, box
from shapely.affinity import rotate
from shapely.ops import unary_union


def outline(lot):
    x, z, width, depth, yaw, *_ = lot
    return rotate(box(x-width/2, z-depth/2, x+width/2, z+depth/2),
                  -yaw, use_radians=True)


class Site:
    def __init__(self, x, z, yaw):
        self.pose = (x, z, yaw)

    def point(self, u, v):
        x, z, yaw = self.pose
        return x + u*cos(yaw) + v*sin(yaw), z - u*sin(yaw) + v*cos(yaw)

    def line(self, *points):
        return [self.point(*p) for p in points]

    def lot(self, u, v, w, d, floors, angle=0):
        return (*self.point(u, v), w, d, self.pose[2]+angle, floors)


# Long axis of the cathedral is oblique to geographic east. The square
# faces Nevsky. The western arm is longer than the apse on the canal side.
kazan = Site(-49, -408, -atan(3/13))
kazan_square = Polygon(kazan.line((-22,-29), (21,-29), (19,-9),
                                  (14,14), (-22,14)))
kaz_parts = [
    kazan.lot(-4, 0, 25, 10.6, 0),
    kazan.lot(0, -7.05, 10, 3.5, 0),
    kazan.lot(0, 7.9, 10, 5.2, 0),
]
# Two curved wings, twelve stations of four shafts each. Keep an open
# central portico and straight passage through each end pavilion.
angles = [.338 + i*.092 for i in range(12)]
columns = [kazan.point(sign*r*sin(a), r*cos(a)-27.4)
           for sign in (-1, 1) for a in angles for r in (15.05,16.15,18.35,19.45)]
# Keep the middle path, the arcade entrances and the approaches to the
# monuments free. The present-day fountain is not used as a period cue.
parterres = [Polygon(kazan.line(*[(side*u,v) for u,v in
             [(2,-27.5),(8.8,-27.5),(8.8,-23),(2,-23)]]))
             for side in (-1,1)]
west_garden = Polygon(kazan.line((-22,-7),(-28,-7),(-31,-3),(-31,4),
                                (-28,8),(-22,8)))
assert len(columns) == 96
assert all(kazan_square.contains(Point(p)) for p in columns)

# Hare Island. The Neva front faces south, the curving Kronverk Strait
# follows the long northern bank. Keep the two outworks on the island.
fort = Site(-154, -714, .345)
hare = Polygon(fort.line(
    (-98,3), (-90,-10), (-68,-26), (-40,-36), (-12,-43), (10,-44),
    (34,-40), (58,-34), (79,-22), (87,-11), (88,3), (83,13), (74,20),
    (70,31), (35,32), (32,27), (9,35), (8,42), (-5,49), (-30,48),
    (-51,43), (-83,30), (-96,21), (-100,12)))
# Five-sided bastion salients joined by curtains. Break the line for
# Vasilyevsky, Petrovsky and Nevsky gates and the two ravelin passages.
walls = [
    fort.line((-48,-3.6),(-48,-8),(-54,-10),(-58,-22),(-35,-24),(-38,-17),
              (-9,-29),(-10,-34),(8,-40),(19,-32),(16,-26),
              (40,-15),(41,-23),(61,-20),(57,-9),(48,-8),(48,-3.6)),
    fort.line((48,3.6),(48,14),(55,16),(55,28),(38,28),(34,21),(19.6,25.8)),
    fort.line((12.4,28.2),(1,32),(4,39),(-5,44),(-15,39),(-14,33),
              (-43,23),(-44,30),(-58,28),(-54,15),(-48,13),(-48,3.6)),
    fort.line((61,-19),(74,-15),(74,-3.6)),
    fort.line((74,3.6),(74,12),(62,23)),
    fort.line((-62,-18),(-78,-10),(-78,-3.6)),
    fort.line((-78,3.6),(-78,15),(-61,24)),
]
gates = [(*fort.point(u,0),fort.pose[2]+pi/2) for u in (48,74,-48,-78)]
gates.append((*fort.point(16,27), fort.pose[2]+atan(1/3)))
# Cathedral, mint ranges, Boat House, Commandant's House, engineers'
# and artillery buildings and the barracks along the northern curtain.
fort_houses = [
    fort.lot(-3,-8,22,7.6,0),
    fort.lot(-38,-7,13,5.5,2), fort.lot(-38,7,13,5.5,2,pi),
    fort.lot(-38,15,12,5,2,pi), fort.lot(-20,-8,6,6,1),
    fort.lot(3,11,14,11,2), fort.lot(29,11,18,12,1),
    fort.lot(29,-7,22,3.8,1), fort.lot(-4,-18,24,5,2),
    fort.lot(18,-16,13,4,2), fort.lot(-21,17,9,6,2,pi),
]
# Fitted polygons on the local fort grid. The envelope remains the
# clearance reservation for trees and other ranges, not a solid block.
# index, OSM relation, name, exterior, courtyard, edge with the open gate.
# Both rings run in the same order so their eaves can share a ridge.
fort_buildings = [
    [4,8857004,"Ботный дом",fort.line(
        (-23,-9.49),(-22.50,-9.49),(-21.8,-10.24),(-21.8,-11),
        (-18.15,-11),(-18.15,-10.14),(-17.59,-9.48),(-17,-9.48),
        (-17,-6.64),(-17.61,-6.64),(-18.16,-6.05),(-18.16,-5),
        (-21.8,-5),(-21.8,-5.87),(-22.47,-6.64),(-23,-6.64)),[],-1],
    [5,227970,"Комендантский дом",fort.line((-4,5.5),(10,5.5),(10,16.5),(-4,16.5)),
     fort.line((-1.4,8.1),(6.6,8.1),(6.6,13.9),(-1.4,13.9)),0],
    [6,227971,"Инженерный дом",fort.line((20,5),(38,5),(36.64,12.93),(20,17)),
     fort.line((23.76,6.97),(34.79,7.07),(34.12,11.55),(23.65,14.111)),2],
]
fort_lanes = [
    fort.line((-89,0),(84,0)), fort.line((16,-11),(16,30)),
    fort.line((-28,-15),(-28,17)), fort.line((3,0),(3,11)),
    fort.line((16,18.6),(29.21,18.6),(27.45,11.4)),
]
fort_paving = unary_union([LineString(line).buffer(1.76) for line in fort_lanes] +
                          [Polygon(inner) for *_,inner,gate in fort_buildings if inner] +
                          [Polygon(fort.line((-27,-4),(14,-4),(14,4),(-27,4)))])
wall_blocks = unary_union([LineString(w).buffer(1.7) for w in walls])
assert hare.covers(wall_blocks) and hare.covers(fort_paving)
assert not wall_blocks.intersects(fort_paving)
fort_lawns = hare.buffer(-3.6).difference(unary_union(
    [wall_blocks.buffer(1),fort_paving.buffer(.6)] +
    [outline(lot).buffer(1) for lot in fort_houses]))
fort_trees = [fort.point(u,v) for u in range(-88,85,6) for v in range(-36,38,6)
              if (abs(u)>60 or v < -18 or v>23)
              and fort_lawns.contains(Point(fort.point(u,v)).buffer(1.5))]

# The nineteenth-century arsenal stands on the opposite side of the
# Kronverk Strait. Both entrances cross the narrower zigzag moat.
kronverk = Site(-151,-787,.246)
moat = kronverk.line((-32,20),(-32,-8),(-25,-5),(-15,-9),(-12,-14),
                     (0,-11),(13,-14),(16,-9),(23,-5),(32,-8),(32,20))
arsenal = [kronverk.lot(0,-2,31,5,2),
           kronverk.lot(-13,3.8,6.6,5,2,-pi/2),
           kronverk.lot(13,3.8,6.6,5,2,pi/2)]
moat_walks = [kronverk.line((side*17,2),(side*42,2)) for side in (-1,1)]
