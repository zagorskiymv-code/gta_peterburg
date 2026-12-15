"""Offline compiler. Python 3, Shapely 2.1.2. See docs/isaac-1899.md."""
import json
import math
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

import shapely as geo
from shapely.geometry.polygon import orient

# Local east/south tangent plane, rotated to keep the cathedral square upright.
ANGLE = 0.679
C, S = math.cos(ANGLE), math.sin(ANGLE)


def project(node):
    x = (float(node.get("lon")) - 30.3061) * 55910
    z = (59.9341 - float(node.get("lat"))) * 111411
    return (C*x - S*z, S*x + C*z)


def flat(coords):
    return [round(v, 2) for point in coords for v in point]


def surface(poly):
    # The same triangles are used by the game and by both paper maps.
    return flat(p for tri in geo.constrained_delaunay_triangles(poly).geoms
                for p in orient(tri).exterior.coords[:-1])


def main(source, admiralty, university):
    root = ET.parse(source)
    for extra in (admiralty, university):
        root.getroot().extend(ET.parse(extra).getroot())
    points = {n.get("id"): project(n) for n in root.findall("node")}
    ways = {int(w.get("id")): [points[n.get("ref")] for n in w.findall("nd")]
            for w in root.findall("way")}
    relations = {int(r.get("id")): r for r in root.findall("relation")}

    def footprint(key):
        if key in ways:
            return geo.Polygon(ways[key])
        lines = [geo.LineString(ways[int(m.get("ref"))])
                 for m in relations[key].findall("member")
                 if m.get("role") in ("inner", "outer")]
        return geo.build_area(geo.MultiLineString(lines))

    lots = {}
    for key in (1374229, 1604296, 11284410, 3077276, 69741370, 69741401,
                284113, 1101408, 1101405, 1026243, 171470722, 94946484, 1374228,
                2612859, 216655164, 28567241, 28567239, 2870005, 3170387, 28566714):
        poly = footprint(key).simplify(.65 if key in (2612859, 2870005, 3170387) else .24)
        assert poly.is_valid and poly.geom_type == "Polygon" and poly.area > 100, key
        poly = orient(poly)
        lots[key] = dict(roof=surface(poly), walls=[flat(r.coords[:-1])
                          for r in [poly.exterior, *poly.interiors]])

    # Merge modern divided carriageways into a continuous unmarked paving.
    streets = {
        7: [770670032, 1468438925, 148613729, 688307368, 202350524,
            357241747, 357241748, 1468553438, 770670034, 1468465013],
        12: [147284241, 1011080294, 325790781, 325790782, 325885853,
             147284258, 202350522, 325624098, 325624099, 148617408, 148617410,
             148613754, 218513826, 770670029, 218513820, 655104072, 411125826,
             147284267, 147284268, 235088125, 235089124, 235089125, 237288762,
             325624105, 237288753, 237288887, 1011075614, 346406516],
        16: [218513823, 1011080293, 147284261, 147284237, 202348674, 148617406],
    }
    extent = geo.box(-210, -423, 210, 135)
    paving = geo.union_all([geo.LineString(ways[key]).buffer(width / 2, quad_segs=3)
                            for width, ids in streets.items() for key in ids])
    # Close narrow residual gaps between present-day one-way lanes.
    paving = paving.buffer(2.5, quad_segs=3).buffer(-2.5, quad_segs=3).intersection(extent)
    walks = paving.buffer(3.2, quad_segs=3).difference(paving)
    # In 1899 the square north of the Galernaya axis was open.
    beds = [footprint(i).intersection(geo.box(-66, -274, 190, -86)).simplify(.35)
            for i in range(1252216095, 1252216123) if i in ways and ways[i][0] == ways[i][-1]]
    beds = [p for p in beds if p.area > 10 and p.geom_type == "Polygon"]
    data = dict(attribution="© OpenStreetMap contributors, ODbL 1.0",
                buildings=lots, cathedral=surface(footprint(3229838)),
                peter=flat([points["249082841"]]),
                paving=surface(paving.simplify(.12)), walks=surface(walks.simplify(.12)),
                grass=[flat(p.exterior.coords[:-1]) for p in beds])
    target = Path(__file__).parents[1] / "world/isaac1899/plan.json"
    target.write_text(json.dumps(data, ensure_ascii=False, separators=(",", ":")) + "\n")


if __name__ == "__main__":
    main(*sys.argv[1:])
