"""Offline Shapely 2.x checks of the *shipped*, rounded geometry."""
import json
import math
from pathlib import Path
from shapely.geometry import Polygon, Point, LineString
from shapely.ops import unary_union
from historic_sites import outline

root = Path(__file__).parent
plan = json.loads((root / "plan.json").read_text())


def surface(key):
    return unary_union([Polygon(ring).buffer(0) for ring in plan[key]])


# The raised movable span is intentionally absent from the ground mesh.
land = surface("land")
walks = surface("walks")
streets = surface("streets").union(LineString(plan["bridge"]).buffer(11, cap_style=2))
paths = [LineString(line) for line in plan["paths"]]
assert len(paths) == len(plan["widths"])
houses = plan["lots"] + plan["courts"]

# Additional principal masonry envelopes authored in Godot (x,z,w,d,yaw).
# Auxiliary decoration, stairs and overhanging cornices are not plot boundaries.
fixed = [
    (-125,-584,102,25,0), (-59,-605,20,19,0), (-208,-513,44,9,0),
    (-270,-405,39,42,0), (-289,-597,27,17,math.pi/2),
    (36,-398,43,21,-math.atan(3/13)), (166,-360,28,13,0),
]
plots = [outline(lot) for lot in houses + plan["palaces"] + plan["fort_houses"]
         + plan["arsenal"] + plan["kaz_parts"] + fixed]
occupied = unary_union(plots)
# Allow only sub-centimetre discrepancies where rounded parts of one building meet.
assert abs(sum(p.area for p in plots) - occupied.area) < .02
for i, p in enumerate(plots):
    assert land.covers(p), ("wet plot",i)
    assert p.disjoint(streets) and p.disjoint(walks), ("encroachment",i)
for x,z in plan["trees"] + plan["fort_trees"]:
    assert occupied.disjoint(Point(x,z)), ("tree inside structure",x,z)

# For every ordinary entrance/arch, cast outwards along local +Z, rather
# than using the nearest street (which may be behind a corner building).
fronts = [0]*len(paths)
quay_count = 0
for i, (x,z,w,d,yaw,*_) in enumerate(houses):
    bays = max(2,math.floor(w/2.85+.5))
    u = 0 if i >= len(plan["lots"]) or bays%2 else w/(2*bays)
    def outward(r):
        return (x+u*math.cos(yaw)+(d/2+r)*math.sin(yaw),
                z-u*math.sin(yaw)+(d/2+r)*math.cos(yaw))
    approach = LineString([outward(.04),outward(2)])
    assert approach.disjoint(occupied), ("blocked front", i, x, z)
    ray = LineString([outward(.04),outward(5.5)])
    if not ray.intersects(streets):
        assert ray.intersects(land.boundary), ("no public frontage", i, x, z)
        quay_count += 1
        continue
    # Compare distance to road edges, not centerlines of unequal widths.
    front = Point(outward(.04))
    best = min(range(len(paths)),key=lambda j: front.distance(paths[j])-plan["widths"][j]/2)
    fronts[best] += 1

print(f"{len(plots)} envelopes, {sum(fronts)} street and {quay_count} quay frontages")
assert len(houses) == sum(fronts)+quay_count
for i, path in enumerate(paths):
    assert path.distance(occupied) >= 1.65, ("lane obstruction",i)
    assert path.difference(streets.buffer(.01)).length < .02, ("broken deck",i)
    print(f"{i:02} | {path.length:.1f} | {path.difference(land).length:.1f} | {fronts[i]}")
