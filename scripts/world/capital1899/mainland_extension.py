"""Playable eastern continuation of the compressed 1899 map, not the Isaac walk.

Orient the street walls from the carriageway, not the world grid.  The
station, Znamenskaya approaches and the southern scenario stay in place.
See docs/capital-mainland.md for the historical limits of the reconstruction.
"""
from math import atan2, cos, sin, pi
from shapely.geometry import Polygon

# Only the area east of the old edge is new land. Overlap the dry strip on
# the inside of that edge: no millimetre cracks along the old sloping quay.
PATCH = Polygon([(223,-426),(336,-389),(322,-303),(259,-305),(221,-311)])
BEND = (267,-355)
NEVSKY = [(223,-361),BEND,(315,-344)]
GONCHARNAYA = [(222,-327),(308,-316)]
# Separate junctions: Poltavskaya does NOT run into 2nd
# Rozhdestvenskaya. It ends on Kalashnikovsky before that junction.
KALASHNIKOV = [(302,-355+35*11/48),(318.5,-368),(324,-375)]
POLTAVA = [KALASHNIKOV[1],NEVSKY[-1],GONCHARNAYA[-1]]
FIRST = [(224-5*11/43,-391),BEND]
SECOND = [(219+5*12/43,-411),KALASHNIKOV[-1]]
ROADS = [(10,NEVSKY),(6.4,GONCHARNAYA),(7,POLTAVA),(6,FIRST),(7,SECOND),(7,KALASHNIKOV)]
# Extend the street name over the existing connector, not over the station.
NAMES = [["Невский проспект · за Знаменской площадью",6.4,[(196,-361),*NEVSKY]],
         ["Гончарная улица",4.9,GONCHARNAYA],
         ["Полтавская улица",5.2,POLTAVA],
         ["1-я Рождественская улица",4.6,FIRST],
         ["2-я Рождественская улица",5.2,SECOND],
         ["Калашниковский проспект",5.2,KALASHNIKOV]]


def offset(line, along, lateral):
    (x,z),(x1,z1) = line
    a = atan2(z1-z,x1-x)
    return (x + cos(a)*along - sin(a)*lateral,
            z + sin(a)*along + cos(a)*lateral)


def parcel(line, along, frontage, width, depth, floors, *profile):
    """Signed street-normal distance to *face*, +Z pointing into street."""
    (x,z),(x1,z1) = line
    yaw = -atan2(z1-z,x1-x)
    if frontage > 0:
        yaw += pi
    return [*offset(line,along,frontage+(depth/2 if frontage>0 else -depth/2)),
            width,depth,yaw,floors,*profile]


def route(line, start, end, lateral):
    return (*offset(line,start,lateral),*offset(line,end,lateral))


WEST, EAST = NEVSKY[:2], NEVSKY[1:]
LOTS = [
    parcel(WEST,13.7,7.4,9.2,10.4,4,"cream","ЧАЙ И КОФЕ"),
    parcel(WEST,24.5,7.4,11.1,10.4,4,"celadon",""),
    parcel(EAST,24,7.4,16.9,9,4,"rose",""),
    parcel(EAST,37.1,7.4,8,8.7,3,"chalk",""),
    parcel(GONCHARNAYA,12,-5.5,10,8.3,3,"brick",""),
    parcel(GONCHARNAYA,22.4,-5.5,9.2,8.3,4,"rose",""),
    parcel(GONCHARNAYA,63,-5.5,11,7,3,"burnt",""),
    parcel(GONCHARNAYA,74.9,-5.5,11.5,6.6,4,"cream",""),
    parcel(GONCHARNAYA,13.7,5.5,10,8.5,3,"ochre",""),
    parcel(GONCHARNAYA,27,5.5,14,8.3,4,"pearl",""),
    parcel(GONCHARNAYA,42,5.5,14,7.9,3,"brick",""),
    parcel(GONCHARNAYA,56,5.5,12,6.4,4,"rose",""),
    parcel(FIRST,13,-5.3,12,8.4,3,"chalk",""),
    parcel(FIRST,26.5,-5.3,13.8,8.9,4,"celadon",""),
    parcel(FIRST,40.5,-5.3,12.6,8,4,"cream",""),
    parcel(SECOND,18,-5.7,13,6.6,4,"pearl",""),
    parcel(SECOND,35,-5.7,14,7,3,"ochre",""),
    parcel(SECOND,73,-5.7,13,8.4,4,"cream",""),
    parcel(SECOND,87.6,-5.7,14,8.4,4,"brick",""),
    parcel(SECOND,39,5.7,10,6,3,"celadon",""),
    parcel(SECOND,51,5.7,12.5,6.6,4,"ochre",""),
    parcel(SECOND,67,5.7,18,5.5,3,"brick",""),
    parcel(SECOND,91,5.7,13,7.7,4,"pearl",""),
    parcel(EAST,28.8,-7.3,8,6.5,4,"cream","СУКНА"),
]
# Five-storey Nevsky front, six-storey side wings and lower rear wing
# on Goncharnaya, as opposed to a modern six-storey block on all sides.
COURTS = [
    parcel(WEST,43,8.3,23.5,18.3,5,3,23.5,6,4,"ratkov"),
    parcel(EAST,14,-7.3,20,16.9,4,0),
]
LAMPS = [offset(line,s,d) for line,s,d in [
    (WEST,19,6.4),(EAST,9,6.4),(EAST,26.5,-6.4),
    (GONCHARNAYA,20,-4.55),(GONCHARNAYA,56,4.55),
    (FIRST,22,-4.3),(SECOND,42,4.8),(SECOND,77,4.8)]]
WALKS = [route(WEST,12,27,-5.92),route(EAST,31,12,5.93),
         route(GONCHARNAYA,14,38,4.14),route(GONCHARNAYA,73,53,-4.14),
         route(FIRST,31,12,3.98),route(SECOND,51,80,-4.44)]


def audit(plan,land,streets,walks,control,crossing=None):
    """Test shipped geometry; don't infer navigability from painted labels."""
    from math import dist
    from shapely.geometry import LineString, Point
    # Select the original segment even where a later district uses the same name.
    names = {title:next(LineString(row[2]) for row in plan["street_names"]
                        if row[0]==title and LineString(row[2]).hausdorff_distance(LineString(axis))<.002)
             for title,_,axis,*_ in NAMES}
    nevsky,gonchar,poltava,first,second,kalash = [names[row[0]] for row in NAMES[:6]]
    for _,axis in ROADS:
        shipped, = [LineString(s) for s in plan["paths"]
                    if LineString(axis).hausdorff_distance(LineString(s))<.002]
        assert land.covers(shipped)
    for title,*_ in NAMES:
        lane = names[title]
        assert streets.buffer(.003).covers(lane.buffer(2.5,cap_style=2)), lane
        assert land.covers(lane), lane
    old_approach = LineString(plan["paths"][20])
    assert old_approach.distance(first)<.002 and old_approach.distance(second)<.002
    assert LineString(plan["paths"][21]).distance(nevsky)<.002
    assert first.distance(nevsky)<.002 and first.disjoint(second)
    assert gonchar.intersects(poltava) and poltava.intersects(nevsky)
    assert max(line.distance(kalash) for line in (nevsky,poltava,second))<.002
    assert poltava.distance(second)>7, "Distinct junctions collapsed"
    for row in WALKS:
        rounded = [round(x,3) for x in row]
        assert rounded in plan["expanded_walks"]
        path = LineString([rounded[:2],rounded[2:]])
        if crossing is not None and row == WALKS[-1]:
            assert path.intersection(crossing).length > 3, "Missing crossing of Slonovaya"
            assert walks.union(crossing).buffer(.002).covers(path), row
        else:
            assert walks.covers(path), row
    for pole in LAMPS:
        rounded = [round(x,3) for x in pole]
        assert rounded in plan["expanded_lights"] and walks.covers(Point(rounded)), pole

    # These are orientation controls, not evidence for the 1899 floor count.
    north = control("1598169","1-я Советская улица 12")
    west = control("21041557","Невский проспект 87/2")
    bend = control("1598166","Невский проспект 95")
    east = control("1598165","Невский проспект 103")
    south = control("9817530","Гончарная улица 15")
    assert west.x < bend.x < east.x and north.y < bend.y < south.y
    house, = [c for c in plan["courts"] if c[-1]=="ratkov"]
    assert (house[5],house[8],house[9])==(5,6,4)
    assert dist(house[:2],COURTS[0][:2])<.001
    assert LOTS[0][0] < house[0] < LOTS[2][0] and LOTS[14][1] < house[1] < LOTS[10][1]
    x,z,_,depth,yaw = house[:5]
    gate = Point(x+sin(yaw)*depth*.5,z+cos(yaw)*depth*.5)
    rear = Point(x-sin(yaw)*depth*.5,z-cos(yaw)*depth*.5)
    assert gate.distance(nevsky)<9 and rear.distance(gonchar)<7
    print(f"Eastern mainland: {len(ROADS)} axes; {len(WALKS)} uninterrupted promenades; "
          "Ratkov-Rozhnov: 5/6/4, two street walls checked")
