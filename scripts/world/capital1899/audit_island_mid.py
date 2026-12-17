"""Audit the middle-island release against the shipped plan, not Python-only geometry."""
from math import cos, sin
from shapely.geometry import LineString, Point, Polygon
from shapely.ops import unary_union

from historic_sites import outline
from island_1899_mid import GRID, KAMA_V, PATCH, QUAY_V, ROADS, WALKS


def audit(plan, land, streets, walks, occupied, barriers):
    """Check two pairs of Lines, the dry shoreline, and the open U-shaped court."""
    origin_x, origin_z, yaw = GRID.pose

    def local(point):
        x, z = point[0]-origin_x, point[1]-origin_z
        return (x*cos(yaw)-z*sin(yaw), x*sin(yaw)+z*cos(yaw))

    named = {row[0]:row for row in plan["street_names"]}
    prospects = [LineString(named[n+" проспект В.О."][2]) for n in ("Большой","Средний","Малый")]
    for number, u in ((13,-94),(15,-141)):
        row = named[f"{number}-я линия В.О."]
        assert row[3] == f"{number-1}-я линия В.О."
        assert all(abs(local(p)[0]-u) < .002 for p in row[2])
        line = LineString(row[2])
        assert all(line.distance(axis) < .002 for axis in prospects)
        for i, name in enumerate(("Николаевская набережная","Камская улица")):
            assert line.distance(LineString(named[name][2])) < .002, (number, name)
    # Roads (not just center-lines) at both banks are dry and maintain the
    # crossing between the 1st and 2nd releases. The adjacent basin stays wet.
    for width, coordinates in ROADS:
        swept = LineString(coordinates).buffer(width*.5-.25, cap_style=2)
        assert streets.buffer(.002).covers(swept) and land.covers(swept), coordinates
    assert LineString(GRID.line((-71,0),(-60,0))).distance(barriers) > 5.2
    assert land.buffer(.002).covers(PATCH)
    assert all(Polygon(r).intersection(PATCH).area < .015 for r in plan["horizon"])
    for u in (-105,-118,-132):
        assert not land.covers(Point(GRID.point(u,QUAY_V+16)))
        assert not land.covers(Point(GRID.point(u,KAMA_V-17)))

    spine, south, north = plan["alexandrinsky"]
    assert [part[5] for part in (spine,south,north)] == [3,3,3]
    assert south[2] > north[2] and local(south[:2])[1] > local(north[:2])[1]
    front_court = LineString(GRID.line((-137,-30),(-113.75,-30)))
    assert front_court.distance(occupied) > 1.98 and front_court.distance(barriers) > 2
    # The wings skirt the carriage entrance, while the central body closes
    # its far end. The address bodes a real courtyard rather than a solid box.
    assert outline(spine).contains(Point(GRID.point(-109,-30)))
    for part in (south,north):
        assert outline(part).distance(outline(spine)) < .018
    for v in (-17,-43):
        assert occupied.contains(Point(GRID.point(-123,v)))
    paving = unary_union([Polygon(r) for r in plan["yardstone"]])
    assert paving.buffer(.002).covers(LineString(GRID.line((-134,-30),(-112.5,-30))))
    lawns = unary_union([Polygon(r) for r in plan["lawns"]])
    assert lawns.contains(Point(GRID.point(-118,-9.6))) and lawns.disjoint(front_court)
    for i, (x,z,u,v) in enumerate(WALKS):
        assert any(max(abs(a-b) for a,b in zip((x,z,u,v),row))<.001 for row in plan["expanded_walks"])
        if i != 4: # This one is the cobbled approach between the wings.
            assert walks.buffer(.002).covers(LineString([(x,z),(u,v)]))
    print("V.O. 12–15: 4 named sides, 7 dry axes, 6 wet probes; open shelter, 10 itineraries")
