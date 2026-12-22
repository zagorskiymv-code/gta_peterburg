"""Northern delta of the compressed campaign map, not the 1:1 Isaac walk.

The bank cuts, island order and links follow the 1897 plan; footprints use the
bundled OSM survey. For references and scale caveats see docs/petersburg1899/islands.md.
"""
import math

from shapely.geometry import LineString, Polygon
from shapely.ops import unary_union

from historic_sites import Site, fort


# Keep the axis of the 19th-century wooden Birzhevoy, not the broad modern
# bridge and reclaimed embankment. The two buyans were still separate here.
tuchkov = Site(-404, -719, -.265)
vatny = Site(-346, -705, -.158)
buyan = Polygon(tuchkov.line((-27,-9), (24,-9), (27,-6), (27,7),
                             (24,9), (-24,9), (-27,6)))
vatny_shore = Polygon(vatny.line((-21,-4), (-17,-9), (18,-9), (21,-4),
                                 (21,5), (17,9), (-16,9), (-21,6)))
# The two nursery plots lie on either side of the access to the hemp stores.
nursery = [Polygon(tuchkov.line((u,-25), (u+21,-25), (u+20,-19),
                              (u+17,-16), (u+3,-16), (u,-19)))
           for u in (-26, 5)]
islets = [buyan, vatny_shore, *nursery]
zhdanovka = [(-550,-876), (-475,-799), (-441,-761), (-437,-747)]
nevka = [(17,-880), (18,-831), (33,-780), (55,-736), (60,-700)]
channels = [(12, zhdanovka), (30, nevka)]


def clip_horizon(side, strip):
    """Clip the horizon too, so both waterways stay open at the map edge."""
    return side.difference(unary_union([strip(path,w) for w,path in channels]))


# Roads keep the existing indices; new axes append to the network. The
# south-bank abutment of Liteiny continues the actual Liteiny prospect.
birzhevoy = [(-342,-587), (-302,-639), (-308,-718), (-320,-794)]
sampson = [(-448,-798), (-320,-794), (-230,-807), (-155,-817),
           (-96,-816), (-67,-804), (98,-792)]
ioannovsky = [fort.point(81,0), (-48,-771)]
tuchkov_road = [(-466.7,-661), (-428,-771)]
LITEINY = "Александровский мост"
liteiny = [(136,-638), (122,-741), (102,-755)]
added_roads = [
    (10, tuchkov_road),
    (10, liteiny),
    (8, [(66,-752), (102,-755), (98,-792), (92,-828)]),
    (7, [(-428,-771), (-477,-783)]),
]

# The two old Krepostnye crossings were upstream of the 1938 bridge; stop
# clear of both ravelins. Ioannovsky remains the only street at the fortress.
west = fort.line((-87,0), (-85,-8), (-79,-15), (-85,-49))
east = fort.line((80,-6), (80,-13), (76,-21), (72,-55))
stores = tuchkov.line((0,-6.5), (0,-39))
distillery = vatny.line((14,-5), (14,-39))
nursery_walk = tuchkov.line((-14,-20), (14,-20))
lanes = [west, east, stores, distillery, nursery_walk]
# The existing population uses straight open itineraries. In particular,
# start at the outer bend of each ravelin rather than cutting across it.
rounds = [west[-2:], east[-2:], stores, distillery, nursery_walk,
          tuchkov.line((-20,7.5),(21,7.5)), vatny.line((-12,7.5),(13,7.5))]

# Marfeld's late-century works on Vatny: the footprint is a reconstruction,
# not the modern courthouse project. Keep the east landing clear.
vatny_works = [vatny.lot(-4, 3, 26, 5, 2), vatny.lot(-8,-4,18,4,2)]


# The parish and Peter's cabin predate the modern buildings on Trinity
# Square. Model the protective brick gallery over the house, not a bare hut.
trinity = [(-12, -761, 13, 7.2, .08, 1), (6,-733, 10, 5, .08, 1)]
trinity_square = Polygon([(-43,-775), (-5,-777), (3,-753), (-36,-748)])
cabin_garden = Polygon([(-6,-740), (14,-741), (17,-723), (-6,-722)])

def paths(strip):
    return unary_union([strip(path, 4.2) for path in lanes])


# The original programme retains road and pavement collisions. Wet portions
# only get a named location and supports; nothing spans the movable lift.
def crossings(land,relief):
    records = []
    for name, line, width in [
        ("Тучков мост", tuchkov_road, 10),
        ("Биржевой мост", birzhevoy, 10),
        ("Сампсониевский мост", sampson, 8),
        ("1-й Ждановский мост", added_roads[-1][1], 7),
        ("Иоанновский мост", ioannovsky, 6),
        ("2-й Крепостной мост", west, 0),
        ("1-й Крепостной мост", east, 0),
        ("Мост на Тучков буян", stores, 0),
        ("Мост на Ватный остров", distillery, 0),
        (LITEINY, liteiny, 10),
    ]:
        wet = LineString(relief.line(line)).difference(land)
        assert wet.geom_type == "LineString" and not wet.is_empty, (name, wet)
        assert len(wet.coords) == 2, (name, wet)
        a,b = wet.coords
        records.append([name, *a, *b, width+3.6 if width else 4.2])
    return records


def deck_geometry(links, land, floating):
    """Separate wet timber spans from the existing stone surfaces. Reuse
    their union for chart, railings, collision and checks (no coplanar deck).
    """
    deck_mask = []
    supports = []

    def section(a, b, width, pontoon):
        deck_mask.append(LineString([a,b]).buffer(width * .65))
        supports.append([*a, *b, width, pontoon])

    for name, x0, z0, x1, z1, width in links:
        if name != LITEINY:
            section((x0,z0), (x1,z1), width, 0)
    for line in floating:
        wet = LineString(line).difference(land)
        for a,b in zip(wet.coords, list(wet.coords)[1:]):
            section(a,b,12.6,1)
    from river_scale import north_line
    section(*north_line(nursery_walk), 4.2, 0)
    mask = unary_union(deck_mask).difference(land.buffer(-.25))
    return supports, mask


# key, historical title, street origin and tangent, u,v, width,depth, finish,
# floors. u runs along the front and +v inland (see modern_sites.quay_plots).
quay_sites = [
    ("165182", "Императорская Академия художеств",
     -394,-537,23,-16,0,0,18,16,"d2b37e",3),
    ("28567241", "Манеж Первого кадетского корпуса",
     -367,-522,35,-25,12.7,13,3.8,9,"e0c495",2),
    ("2870005", "Дворец Петра II",
     -367,-522,35,-25,19,13,7.3,9,"d5ad78",3),
    ("28567239", "Ректорский флигель",
     -367,-522,35,-25,24.6,12,2.4,8,"c79563",3),
    ("19826133", "Южный пакгауз Биржи",
     -287,-579,1,0,0,0,12,5,"e4c185",2),
    ("97552311", "Северный пакгауз Биржи",
     -287,-615,1,0,0,0,12,5,"d8b576",2),
    ("28566721", "Портовая таможня",
     -322,-639,33,16,0,0,14,6,"e2ba80",3),
    ("30352025", "Тучков буян",
     -404,-719,math.cos(.265),math.sin(.265),0,-1.6,45,9.3,"c6a575",4),
]
# Original OSM coordinates are rotated into the Isaac reference frame.
# Align each main facade there before turning it to follow its game street.
# Modern OSM outline of the 1899 income house; the living world keeps its
# original generic plot and routes, but not the fictional building shell.
OBOLENSKY = (-267.208,-717.933)
OBOLENSKY_ID = "6152164"

front_angles = {
    OBOLENSKY_ID: 11.332,
    "165182": -8.6, "28567241": -10.3, "2870005": -6.8,
    "28567239": -7.2, "19826133": -2.8, "30352025": -69.7,
    "97552311": -67.9, "28566721": -56.9,
}
