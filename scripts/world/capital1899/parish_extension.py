"""North of the R2 Peski survey: the 1899 Nativity parish and nearby blocks."""
from math import atan2, cos, sin, dist
from shapely.geometry import LineString, Point, Polygon
from shapely.ops import unary_union
from mainland_extension import parcel, offset, route
from peski_extension import point, GREEK, ELEPHANT, FOURTH

REGION = "Рождественские слободы"
V5, V6, V7 = 90., 114., 140.
PATCH = Polygon([point(u,v) for u,v in [
    (-14,73),(15,76),(53,76),(88,72),(96,48),(124,47),(135,63),(138,110),(136,152),(93,162),(29,159),(-17,154)
]])
GREEK_NORTH = [GREEK[-1],point(4,148)]
SLON_NORTH = [ELEPHANT[-1],point(53,150)]
FIFTH = [point(-4,V5),point(129,V5)]
SIXTH = [point(-3,V6),point(64.4,V6)]
SIXTH_EAST = [point(105.6,V6),point(129,V6)]
SEVENTH = [point(4,V7),point(127,V7)]
# Through 6th is split by the church. The 1897 plan and the surviving
# street pattern show the lane rejoining it outside the church grounds.
RING_UV = [(64.4,V6),(64.4,104),(69,99.2),(85.2,99.2),(100.9,99.2),
           (105.6,104),(105.6,V6),(105.6,124.2),(100.9,128.8),(85.2,128.8),
           (69,128.8),(64.4,124.2),(64.4,V6)]
RING = [point(u,v) for u,v in RING_UV]
LANE_S = [point(85.2,V5),point(85.2,99.2)]
LANE_N = [point(85.2,128.8),point(85.2,V7)]
FOURTH_EAST = [FOURTH[-1],point(117.5,52)]
DEGTYARNAYA = [point(117.5,52),point(117.5,148.5)]
ROADS = [(7,GREEK_NORTH),(8,SLON_NORTH),(6.6,FIFTH),(6.4,SIXTH),
         (6.4,SIXTH_EAST),(6.4,SEVENTH),(5.9,RING),(5,LANE_S),(5,LANE_N),
         (7,FOURTH_EAST),(6.5,DEGTYARNAYA)]
NAMES = [[title,w*.5+1.5,axis] for title,(w,axis) in zip([
    "Греческий проспект","Слоновая улица","5-я Рождественская улица",
    "6-я Рождественская улица","6-я Рождественская улица","7-я Рождественская улица",
    "Рождественский переулок","Рождественский переулок","Рождественский переулок",
    "4-я Рождественская улица","Дегтярная улица"],ROADS)]

CHURCH = (*point(85.2,V6),atan2(SIXTH[0][0]-SIXTH[-1][0],SIXTH[0][1]-SIXTH[-1][1]))
TITLE = "Храм Рождества Христова на Песках"
RING_WALK = [point(64.4,104),point(64.4,124.2)]
# Clip the four garden corners so the real sidewalk remains passable
# outside the iron fence where the carriageway turns around the church.
GARDEN_UV = [(69.6,106.25),(71.4,104.45),(98.7,104.45),(100.5,106.25),
             (100.5,121.75),(98.7,123.55),(71.4,123.55),(69.6,121.75)]
GARDEN = Polygon([point(*p) for p in GARDEN_UV])
# Each line ends before a gateway, not across the period paths.
FENCE = [[point(*a),point(*b)] for a,b in [
    (GARDEN_UV[0],GARDEN_UV[1]),(GARDEN_UV[1],(88.85,104.45)),
    ((91.15,104.45),GARDEN_UV[2]),(GARDEN_UV[2],GARDEN_UV[3]),
    (GARDEN_UV[3],GARDEN_UV[4]),(GARDEN_UV[4],GARDEN_UV[5]),
    (GARDEN_UV[5],(89.24,123.55)),((86.94,123.55),GARDEN_UV[6]),
    (GARDEN_UV[6],GARDEN_UV[7]),(GARDEN_UV[7],(69.6,115.45)),
    ((69.6,112.55),GARDEN_UV[0])
]]


def church_point(x,z):
    a,b,yaw = CHURCH
    return (a+cos(yaw)*x+sin(yaw)*z, b-sin(yaw)*x+cos(yaw)*z)


# Reach the same public sidewalk from each main entrance. The two
# lateral gaps face the original north/south doors instead of leaving
# an inaccessible strip between a door sill and solid railings.
APRONS = [LineString([point(67.4,V6),point(72.0,V6)]).buffer(1.0,cap_style=2)]
APRONS.extend(LineString([church_point(side*8.46,-3.84),church_point(side*11.25,-3.84)])
              .buffer(.91,cap_style=2) for side in (-1,1))
PARKS = [GARDEN.difference(unary_union(APRONS))]
# The exact orthogonal envelope of the cruciform shell plus portico and
# half-round sacristy; the curve itself is built with seventeen pieces.
CHURCH_BOUNDS = unary_union([
    Polygon([church_point(x,z) for x,z in [(a,b),(c,b),(c,d),(a,d)]])
    for a,b,c,d in [(-5.4,-10.65,5.4,10.72),(-8.5,-7.2,8.5,-.35),
                    (-8.,6.35,8.,10.65),(-4.83,10.,4.83,15.0),(-3.65,-13.6,3.65,-10.3)]
])
COURTS = [
    parcel(FIFTH,31.00,-5.45,24.30,12.25,4,0),
    parcel(SEVENTH,24.00,5.25,23.40,13.20,4,2),
]
LOTS = [
    parcel(FIFTH,18.00,5.45,9.50,5.80,3,"chalk",""),
    parcel(FIFTH,32.00,5.45,16.90,6.10,4,"brick",""),
    parcel(FIFTH,45.50,5.45,8.20,5.50,3,"cream",""),
    parcel(FIFTH,47.10,-5.45,6.10,6.60,3,"brick",""),
    parcel(FIFTH,99.00,5.45,12.00,7.60,3,"cream",""),
    parcel(SIXTH,45.40,5.5,6.60,5.80,4,"cream",""),
    parcel(SIXTH,17.50,-5.5,7.40,6.50,3,"celadon",""),
    parcel(SEVENTH,15.80,-5.25,13.90,7.30,3,"chalk",""),
    parcel(SEVENTH,32.20,-5.25,17.40,7.60,4,"brick",""),
    parcel(SEVENTH,64.50,-5.25,14.00,7.40,3,"cream",""),
    parcel(SEVENTH,80.00,-5.25,15.80,7.25,4,"pearl",""),
    parcel(SEVENTH,98.00,-5.25,17.10,6.90,4,"celadon",""),
    parcel(GREEK_NORTH,24.40,-5.55,12.80,7.20,3,"rose",""),
    parcel(GREEK_NORTH,49.90,-5.55,12.60,7.35,3,"pearl",""),
    parcel(DEGTYARNAYA,13.20,5.52,10.60,8.20,3,"brick",""),
    parcel(DEGTYARNAYA,26.30,5.52,12.10,7.40,4,"cream",""),
    parcel(DEGTYARNAYA,51.30,5.52,12.60,7.20,4,"pearl","МАНУФАКТУРА"),
    parcel(DEGTYARNAYA,76.80,5.52,12.60,7.20,3,"celadon",""),
    parcel(DEGTYARNAYA,19.50,-5.52,13.40,7.30,3,"ochre",""),
    parcel(GREEK_NORTH,54.50,5.55,7.30,5.30,3,"ochre",""),
    parcel(SLON_NORTH,48.00,-6.15,11.60,4.50,4,"cream",""),
]
LAMPS = [offset(line,s,d) for line,s,d in [
    (GREEK_NORTH,21.4,-4.65),(GREEK_NORTH,50,4.62),(SLON_NORTH,24.5,-5.08),
    (SLON_NORTH,49,5.04),(FIFTH,19.5,4.30),(FIFTH,35.9,-4.34),
    (FIFTH,68,4.35),(FIFTH,107.8,4.31),(SIXTH,29,-4.29),(SIXTH,44.3,4.25),
    (SEVENTH,13.3,-4.24),(SEVENTH,57.4,-4.24),(SEVENTH,99.7,4.25),
    (DEGTYARNAYA,17,4.45),(DEGTYARNAYA,49,-4.40),(DEGTYARNAYA,69.2,4.42),(RING_WALK,18.3,4.19),
]]
WALKS = [
    route(GREEK_NORTH,21.5,31.5,4.29),route(GREEK_NORTH,48,57,-4.27),
    route(SLON_NORTH,21,30.5,4.87),route(SLON_NORTH,47,57,-4.85),
    route(FIFTH,21,43,4.04),route(FIFTH,94.5,112,-4.07),
    route(SIXTH,17.5,43,4.04),route(SEVENTH,21,41,-3.96),
    route(SEVENTH,60.5,78,-3.96),route(SEVENTH,90,110,-3.96),
    route(DEGTYARNAYA,20.2,31.0,-4.06),route(DEGTYARNAYA,73.2,84.6,4.03),
    route(RING_WALK,5.1,16.0,3.98),
]
PINS = [
    [TITLE,CHURCH[:2]],["Храм Рождества Христова на Песках · 6-я Советская, 19А",CHURCH[:2]],
    ["5-я Рождественская улица",point(27,V5)],["6-я Рождественская улица",point(28,V6)],
    ["7-я Рождественская улица",point(29,V7)],["Рождественский переулок",point(94,128.8)],
    ["5-я Советская улица",point(27,V5)],["6-я Советская улица",point(28,V6)],
    ["7-я Советская улица",point(29,V7)],["Красноборский переулок",point(94,128.8)],
    ["Дегтярная улица",point(117.5,74)],
]


def audit(plan,land,streets,walks,barriers,control):
    for (width,route_points),(title,_,_) in zip(ROADS,NAMES):
        axis = LineString(route_points)
        original = [row for row in plan["street_names"] if row[0]==title and
                    axis.hausdorff_distance(LineString(row[2]))<.002]
        assert len(original)==1,(title,"historical axis absent")
        assert any(axis.hausdorff_distance(LineString(row))<.002 for row in plan["paths"]),title
        assert streets.buffer(.003).covers(axis.buffer(2.15,cap_style=2)),axis
        assert land.covers(axis) and axis.distance(barriers)>3,axis
    for side in [GREEK_NORTH,SLON_NORTH]:
        axis = LineString(side)
        assert max(axis.distance(LineString(lane)) for lane in [FIFTH,SIXTH,SEVENTH])<.002
    ring = Polygon(RING)
    assert ring.is_valid and ring.contains(GARDEN) and GARDEN.covers(CHURCH_BOUNDS)
    assert not CHURCH_BOUNDS.intersects(streets.union(walks))
    # The forward steps remain beyond the full 1.65m public sidewalk.
    assert CHURCH_BOUNDS.distance(streets)>2.05 and land.covers(GARDEN)
    assert all(LineString(lane).distance(LineString(RING))<.002 for lane in [SIXTH,SIXTH_EAST,LANE_S,LANE_N])
    assert LineString(SIXTH).disjoint(LineString(SIXTH_EAST))
    assert all(LineString(DEGTYARNAYA).distance(LineString(line))<.002 for line in
               [FOURTH_EAST,FIFTH,SIXTH_EAST,SEVENTH])
    assert LineString(FIFTH).distance(LineString(LANE_S))<.002
    assert LineString(SEVENTH).distance(LineString(LANE_N))<.002
    fences = unary_union([LineString(span) for span in FENCE])
    assert fences.distance(streets)>1.65
    for apron in APRONS:
        assert apron.disjoint(fences) and apron.intersects(walks) and land.covers(apron)
    for row in WALKS:
        rounded = [round(x,3) for x in row]
        assert rounded in plan["expanded_walks"] and walks.covers(LineString([rounded[:2],rounded[2:]])),row
    for pole in LAMPS:
        rounded = [round(x,3) for x in pole]
        assert rounded in plan["expanded_lights"] and walks.covers(Point(rounded)),pole
    south = control("1446277","4-я Советская улица 8")
    fifth_west = control("1446279","5-я Советская улица 3/13")
    fifth_east = control("1446276","5-я Советская улица 7-9")
    assert south.y>fifth_east.y and fifth_west.x<fifth_east.x
    assert dist(plan["peski_church"][:2],CHURCH[:2])<.001
    assert land.covers(Point(point(118,V6))) and point(118,V6)[0]>353
    print(f"Nativity parish: {len(ROADS)} road sections, {len(WALKS)} promenades, west porch and eastern sacristy")
