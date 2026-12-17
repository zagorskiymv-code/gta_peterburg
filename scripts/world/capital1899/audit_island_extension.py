"""Check the shipped west V.O. survey against the grid and bundled OSM controls."""
import json
from math import cos, sin, dist
from pathlib import Path
from shapely.geometry import LineString, Point, Polygon
from shapely.ops import nearest_points, unary_union
from modern_sites import read_lots
from historic_sites import outline
import island_extension as vo

plan = json.loads(Path(__file__).with_name("plan.json").read_text())
source = read_lots()


def control(key, label):
    record = source[key]
    assert record[2] == label, (key, record[2])
    raw = record[5][0]
    c = Polygon(list(zip(raw[::2], raw[1::2]))).centroid
    ca, sa = cos(.679), sin(.679)
    return Point(c.x*ca+c.y*sa, -c.x*sa+c.y*ca)


# The bundled OSM data reaches the east of the island, not the press.
# East -> west across the historical Lines; increasing house numbers NW.
starts = [control("1257272","1-я линия В.О. 4"),
          control("84045947","2-я линия В.О. 1/3"),
          control("82802117","4-я линия В.О. 1-3"),
          control("82802130","5-я линия В.О. 2/19")]
assert all(a.x > b.x for a,b in zip(starts,starts[1:]))
upper = control("84046220","2-я линия В.О. 17")
assert upper.x < starts[1].x and upper.y < starts[1].y
streets = {r[0]:r for r in plan["street_names"]}
prospects = [LineString(streets[n+" проспект В.О."][2]) for n in ("Большой","Средний","Малый")]
western = []
for number in (9,11):
    side = streets[f"{number}-я линия В.О."]
    assert side[3] == f"{number-1}-я линия В.О."
    axis = LineString(side[2])
    assert axis.coords[0][0] > axis.coords[-1][0] and axis.coords[0][1] > axis.coords[-1][1]
    # Ends of both axes are independently rounded to millimetres.
    assert all(axis.distance(path)<.002 for path in prospects)
    crossings = [nearest_points(axis,path)[0] for path in prospects]
    assert all(axis.project(a) < axis.project(b) for a,b in zip(crossings,crossings[1:]))
    western.append(crossings[0].x)
assert western[0] > western[1] and max(western)<-525
press, = [lot for lot in plan["lots"] if lot[6:]==["academy_press"]]
assert press[5]==2 and dist(press[:2],vo.PRESS[:2]) < .001
assert western[1]<press[0]<western[0] and press[1]<prospects[0].interpolate(
    prospects[0].project(Point(press[:2]))).y
ground = unary_union([Polygon(r).buffer(0) for r in plan["land"]])
footway = unary_union([Polygon(r).buffer(0) for r in plan["walks"]])
buildings = unary_union([outline(lot) for lot in plan["lots"]+plan["courts"]])
for w,path in vo.ROADS:
    assert any(line==[[round(v,3) for v in point] for point in path] and width==w
               for line,width in zip(plan["paths"],plan["widths"])), path
    assert ground.covers(LineString(path).buffer(w/2+1.79,cap_style=2)), path
for lamp in vo.LAMPS:
    assert any(dist(lamp,row)<.001 for row in plan["expanded_lights"])
    assert footway.contains(Point(lamp)), lamp
for route in vo.WALKS:
    assert any(dist(route,row)<.001 for row in plan["expanded_walks"])
    walk = LineString([route[:2],route[2:]])
    assert footway.buffer(.002).covers(walk) and walk.distance(buildings)>.75, route
    assert all(walk.distance(Point(pt))>.75 for pt in vo.LAMPS)
print(f"V.O.: {len(vo.ROADS)} streets, {len(vo.WALKS)} clear itineraries, "
      f"{len(vo.LAMPS)} lamps on footways, 5 OSM direction controls")
