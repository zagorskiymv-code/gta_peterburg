"""Tests for the west reach of the actual serialized 1899 main-map plan."""
from shapely.geometry import LineString, Point, Polygon
from shapely.ops import unary_union

from historic_sites import outline
from island_extension import GRID, MIDDLE, SMALL
from island_1899_mid import KAMA_V
from island_1899_west import PATCH, FIELD, ROADS, WALKS


def audit(plan, land, streets, walks, occupied, barriers):
    named = {row[0]:row for row in plan["street_names"]}
    lines = {k: LineString(v[2]) for k,v in named.items()}
    for n,u,north,reach in [(17,-188,KAMA_V,"Камская улица"),
                            (19,-235,SMALL,"Малый проспект В.О."),
                            (21,-282,MIDDLE,"Средний проспект В.О.")]:
        title = f"{n}-я линия В.О."
        row = named[title]
        assert row[3] == f"{n-1}-я линия В.О."
        assert Point(GRID.point(u,north)).distance(lines[title]) < .002
        assert lines[title].distance(lines[reach]) < .002
        assert lines[title].distance(lines["Николаевская набережная"]) < .002
        assert lines[title].distance(lines["Большой проспект В.О."]) < .002
    # In 1899 the latter line ended at Middle Prospect; do not extend
    # it up a modern street through Smolenskoe Field.
    p = Point(GRID.point(-282,MIDDLE-14))
    assert streets.distance(p)>8 and FIELD.contains(p)
    assert FIELD.distance(occupied) > 8.5 and FIELD.disjoint(streets)
    lawns = unary_union([Polygon(r) for r in plan["lawns"]])
    assert lawns.buffer(.002).covers(FIELD)
    for w,points in ROADS:
        swept = LineString(points).buffer(w*.5-.26,cap_style=2,join_style=2)
        assert streets.buffer(.002).covers(swept) and land.covers(swept), points
    assert LineString(GRID.line((-166,0),(-154,0))).distance(barriers)>5.2
    assert land.buffer(.002).covers(PATCH)
    assert sum(Polygon(r).intersection(PATCH).area for r in plan["horizon"]) < .037
    for u in (-201,-253,-310):
        for v in (-183,47):
            assert not land.covers(Point(GRID.point(u,v)))

    front,rear,stable = plan["fire_station"]
    assert [row[5] for row in (front,rear,stable)] == [2,2,1]
    wall = outline(front)
    throat = outline(rear)
    assert not wall.intersects(throat) and wall.distance(throat) < .022
    assert front[2] > 2*rear[2] and outline(stable).distance(throat) > 7
    # On the original plate the depot sits west of 21st on Bolshoy,
    # recessed behind its own forecourt, with stable separate and behind.
    assert wall.distance(lines["Большой проспект В.О."]) > 11.6
    assert wall.distance(lines["21-я линия В.О."]) > 17
    court = unary_union([Polygon(r) for r in plan["yardstone"]])
    for i, (x,z,u,v) in enumerate(WALKS):
        lane = LineString([(x,z),(u,v)])
        assert any(max(abs(a-b) for a,b in zip((x,z,u,v),row))<.001 for row in plan["expanded_walks"])
        sheet = walks if i < 9 else court
        assert sheet.buffer(.002).covers(lane), lane
    print("V.O. 16–21: 6 historic sides, limits of all 3 paired lines, 9 dry axes, fields and depot")
