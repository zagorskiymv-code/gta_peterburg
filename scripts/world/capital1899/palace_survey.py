"""OSM outlines for the main map. Keep the two interactive models independent."""
import json
from pathlib import Path
import shapely as geo
from shapely.affinity import rotate, scale
from shapely.geometry.polygon import orient

SOURCE = json.loads(Path(__file__).with_name("palace_source.json").read_text())
ATLAS = {"69424":(-176,-596.5,-74,-571.5), "3229838":(-289.5,-426,-250.5,-384)}


def metric(key):
    rings = SOURCE[key]
    return rotate(scale(geo.Polygon(rings[0],rings[1:]),55750,-111400),.679,use_radians=True)


def chart(fit):
    result = {}
    for key,bounds in ATLAS.items():
        p = orient(geo.set_precision(fit(metric(key),key,bounds,0),.001))
        result[key] = [list(orient(t).exterior.coords[:-1])
                       for t in geo.constrained_delaunay_triangles(p).geoms]
    return result
