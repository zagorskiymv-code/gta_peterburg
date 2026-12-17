"""Playable survey of the west Рождественская часть north of the 2nd street."""
from math import dist
from shapely.geometry import LineString, Point, Polygon
from mainland_extension import FIRST, NEVSKY, SECOND, offset, parcel, route


def point(u, v):
    # The transverse prospects trend a little east of the perpendicular.
    # This is the scale of the main map, not the separate 1:1 Isaac walk.
    return offset(SECOND, u + .10*v, -v)


PATCH = Polygon([point(u,v) for u,v in [
    (-3,1),(102,2),(107,25),(105,70),(76,85),(16,87),(-17,78),(-16,37),(-9,27)
]])
# The old house at the former playable edge keeps its door open onto a
# continuous flagstone approach when the decorative quay becomes inland.
EDGE_DOOR = (224.603,-434.69)
ACCESS = LineString([(227.16,-436.213),(232.34,-436.6)]).buffer(.72,cap_style=2)
# Existing 2nd Street walkers continue across the new T-junction.
# A flush band of setts marks the connection; no extra collision slab.
CROSSING = LineString([offset(SECOND,46,-4.44),offset(SECOND,62,-4.44)]).buffer(.74,cap_style=2)
GREEK = [point(4,0),point(4,77)]
ELEPHANT = [point(53,0),point(53,77)]
THIRD = [point(4,28),point(99,28)]
FOURTH = [point(-3,52),point(99,52)]
ROADS = [(7,GREEK),(8,ELEPHANT),(6.4,THIRD),(7,FOURTH)]
NAMES = [[title,w*.5+1.5,axis] for title,(w,axis) in zip(
    ["Греческий проспект","Слоновая улица","3-я Рождественская улица","4-я Рождественская улица"],ROADS)]
MASLENNIKOV = parcel(ELEPHANT,71.8,6.1,22.4,19.5,3,3,22.4,3,3,"maslennikov")
COURTS = [
    parcel(THIRD,23,-5.35,25.9,12.4,4,0),
    parcel(THIRD,75.2,-5.35,23.2,12.55,3,2),
    MASLENNIKOV,
]
LOTS = [
    parcel(THIRD,21,5.25,12.6,7.5,3,"cream","ЧАЙ И САХАРЪ"),
    parcel(THIRD,9.5,5.25,8.7,7.3,3,"celadon",""),
    parcel(THIRD,64,5.25,12.8,7.8,4,"pearl","МАНУФАКТУРА"),
    parcel(THIRD,77.4,5.25,12.8,7.8,3,"ochre",""),
    parcel(THIRD,89.5,5.25,10.5,8,4,"cream",""),
    parcel(THIRD,91.35,-5.35,8.0,6.1,3,"rose",""),
    parcel(GREEK,73.0,5.5,10.1,7.1,3,"pearl",""),
    parcel(GREEK,39,-5.5,12,7.0,3,"rose",""),
    parcel(GREEK,67.1,-5.5,12,7.4,4,"brick",""),
    parcel(FOURTH,19.0,-5.65,8.85,7.6,4,"celadon",""),
    parcel(FOURTH,30,-5.65,12.2,8.1,3,"cream","ХЛѢБЪ"),
    parcel(FOURTH,40.7,-5.65,8.35,8.1,4,"brick",""),
    parcel(FOURTH,89.6,-5.65,8.2,8.4,4,"pearl",""),
    parcel(FOURTH,98.8,-5.65,8.7,8.1,3,"ochre",""),
    parcel(FOURTH,96.9,5.65,9.2,6.1,3,"pearl",""),
    parcel(ELEPHANT,16.5,-6.15,8.1,7.9,4,"chalk",""),
    parcel(ELEPHANT,40.5,6.15,9.5,6.3,3,"cream",""),
    parcel(ELEPHANT,72.1,-6.15,10.6,7.3,4,"rose",""),
    parcel(ELEPHANT,39.7,-6.15,9.2,6.45,4,"rose",""),
]
LAMPS = [offset(line,s,d) for line,s,d in [
    (GREEK,35,4.6),(GREEK,70,4.6),(ELEPHANT,18,5.1),(ELEPHANT,44,5.1),
    (ELEPHANT,67,-5.1),(THIRD,39,-4.32),(THIRD,58.7,4.32),(THIRD,78,-4.32),
    (FOURTH,43.5,-4.58),(FOURTH,67,4.58),(FOURTH,84,-4.58)]]
WALKS = [
    route(GREEK,8,21,4.26),route(GREEK,64,74,-4.31),
    route(ELEPHANT,10,23,-4.88),route(ELEPHANT,60,74,4.86),
    route(THIRD,13,33,-3.98),route(THIRD,62,88,4.02),
    route(FOURTH,17,40,-4.28),route(FOURTH,71,92,4.27),
    route(GREEK,36,47,-4.31),
]
# The corner of the genuine named house is a useful landmark, unlike an
# arbitrary mid-block centroid. The values come from the same shipped lot.
DESTINATIONS = [
    ["Дом Масленникова-Мерзлоухова · Слоновая / 4-я Рождественская",MASLENNIKOV[:2]],
    ["Дом Масленникова-Мерзлоухова · современный адрес: 4-я Советская, 18/9",MASLENNIKOV[:2]],
    ["Суворовский проспект",point(53,39)],["3-я Советская улица",point(28,28)],
    ["4-я Советская улица",point(80,52)],
] + [[row[0],point(*mid)] for row,mid in zip(NAMES,[(4,39),(53,39),(28,28),(80,52)])]


def audit(plan,land,streets,walks,control):
    assert walks.union(streets).buffer(.002).covers(ACCESS)
    # Later surveys append extensions with the same period names.
    # Check each original section, not the last result of a name lookup.
    axes = []
    for title,_,axis in NAMES:
        shipped, = [LineString(row[2]) for row in plan["street_names"] if row[0]==title and
                    LineString(row[2]).hausdorff_distance(LineString(axis))<.002]
        axes.append(shipped)
    greek, elephant, third, fourth = axes
    assert min(len(axis.coords) for axis in axes)>=2
    for (_,want), actual in zip(ROADS,axes):
        assert actual.hausdorff_distance(LineString(want))<.002
        assert streets.buffer(.003).covers(actual.buffer(2.4,cap_style=2)), actual
        assert land.covers(actual) and land.boundary.distance(actual)>1
    # In 1899 both start at the 2nd. The Suvorovsky breakthrough to
    # Nevsky (1904) is absent and the two avenues are not swapped.
    second = LineString(SECOND)
    for axis,third_u,fourth_u in ((greek,4,4),(elephant,53,53)):
        third_join = Point(point(third_u,28))
        fourth_join = Point(point(fourth_u,52))
        assert Point(axis.coords[0]).distance(second)<.002
        assert axis.disjoint(LineString(NEVSKY)) and axis.disjoint(LineString(FIRST))
        assert axis.distance(third)<.002 and axis.distance(fourth)<.002
        assert max(third_join.distance(third),fourth_join.distance(fourth))<.002
        assert axis.project(third_join)<axis.project(fourth_join)
    assert Point(third.coords[0]).distance(greek)<.002
    assert Point(fourth.coords[0]).distance(greek)>4
    for row in WALKS:
        rounded = [round(x,3) for x in row]
        assert rounded in plan["expanded_walks"]
        assert walks.covers(LineString([rounded[:2],rounded[2:]])),row
    for pole in LAMPS:
        rounded = [round(x,3) for x in pole]
        assert rounded in plan["expanded_lights"] and walks.covers(Point(rounded)),pole

    # Compare topology with modern OSM, not modern buildings to 1899.
    greek_corner = control("101539882","Греческий проспект 7/3")
    east = control("101539871","3-я Советская улица 12")
    fourth_greek = control("101524718","4-я Советская улица 4/9")
    fourth_middle = control("1446277","4-я Советская улица 8")
    slon2 = control("114569457","Суворовский проспект 4")
    assert greek_corner.x < east.x and fourth_greek.x < fourth_middle.x
    assert fourth_greek.y < greek_corner.y and east.y < slon2.y
    house, = [c for c in plan["courts"] if c[-1]=="maslennikov"]
    assert dist(house[:2],MASLENNIKOV[:2])<.001 and (house[5],house[8],house[9])==(3,3,3)
    assert elephant.distance(Point(house[:2])) < 16
    assert fourth.distance(Point(house[:2])) < 19
    print(f"Peski: {len(ROADS)} playable axes; {len(WALKS)} promenade routes; three-storey Maslennikov house")
