"""Fit selected OpenStreetMap buildings to the compressed campaign blocks."""
import base64
import gzip
import math
import json
from pathlib import Path

from central_survey import FRONTS
import palace_survey as palace

import shapely as geo
from northern_islands import OBOLENSKY_ID, front_angles, quay_sites
from shapely.affinity import rotate, scale, translate
from shapely.geometry.polygon import orient

# OSM id, display name, playable envelope, finish, storeys (0 uses OSM).
# Several adjoining buildings share a single compressed street block.
SITES = [
    ("28966446","Спас на Крови (строится)",(13.4,-544,21.5,-531),"ae6445",3),
    ('1374229','Сенат',(-329,-431,-308,-426),'e2bd82',3),
    ('1604296','Синод',(-325,-414,-308,-409),'e2bd82',3),
    ('11284410','Конногвардейский манеж',(-320,-397,-308,-392),'e6cd98',1),
    ('1101405','Дом Мятлевых',(-316,-357,-300,-351),'caa98c',3),
    ('69741370','Дом Зубова',(-312,-380,-307.5,-373),'c59779',4),
    ('284113','Дом Миллера',(-317,-380,-312.5,-373),'caba9c',5),
    ('3077276','Дом Лобанова-Ростовского',(-233,-428,-225,-401),'e6c593',3),
    ('1026243','Дом Шиля',(-233,-400,-223,-391),'c9b394',4),
    ('49861780','Гостиница «Англия»',(-233,-390,-222,-372),'daba94',0),
    ('3107676','Дом князя Львова',(-242,-355,-228,-347),'cfb693',4),
    ('1067948','Малый Эрмитаж',(-77,-623.4,-71,-603.4),'d6c6a9',3),
    ('270634','Большой Эрмитаж',(-68.8,-626.8,-49.4,-619.7),'d7c59f',3),
    ('1084724','Эрмитажный театр',(-41.3,-630.1,-26.5,-624.9),'b4c9bd',3),
    ('1502547','Михайловский дворец (Русский музей)',(14.1,-510.4,23.7,-502.4),'ebce92',3),
    ('3798383','Аничков дворец',(61.2,-407.9,67.5,-399.8),'e5c594',3),
    ('16774540','Городская дума',(-1.9,-424.2,2.7,-417.5),'bf856e',3),
    ('2001070','Мариинский дворец',(-286,-318,-252,-306),'ae8c76',3),
]


# Building rows follow the north bank, facing across the Bolshaya Neva.
# Reference point is the street intersection, u runs towards the Exchange.
QUAY = [
    ("3296328","Кунсткамера",-332,-547,36,-27,27,12,10,9,"80b6ac",3),
    ("28566714","Академия наук",-332,-547,36,-27,16,10,10,5,"dfc485",2),
    ("3170387","Двенадцать коллегий",-367,-522,35,-25,29,17,5,20,"b3624c",3),
    ("216655164","Дворец Меншикова",-390,-506,23,-16,16,11,8,7,"e6bf75",3),
]


def quay_plots(*, seed=False):
    for key,name,x,z,dx,dz,u,v,w,h,color,levels in QUAY + quay_sites:
        angle = math.atan2(dz,dx)
        cx = x+u*math.cos(angle)+v*math.sin(angle)
        cz = z+u*math.sin(angle)-v*math.cos(angle)
        if key == "30352025" and not seed:
            from river_scale import NORTH
            cz -= NORTH
        yield (key,name,(cx-w/2,cz-h/2,cx+w/2,cz+h/2),color,levels,angle)


def quay_reserve():
    return geo.union_all([rotate(geo.box(*bounds),angle,use_radians=True)
                          for _,_,bounds,_,_,angle in quay_plots(seed=True)]).buffer(1)


def read_lots():
    source = Path(__file__).parent.parent / 'isaac1899'
    def read(i):
        return json.loads((source / f'centre_{i}.json').read_text())
    chunks = [read(i)['gzip'] for i in range(read(0)['count'])]
    data = json.loads(gzip.decompress(base64.b64decode(''.join(chunks))))
    return {lot[0]:lot for lot in data['lots']}


def _hipped_roof(poly):
    # A two-part sheet: watertight sloping eaves around every ring, and
    # a continuous raised crown. Narrow wings don't receive a floating cap.
    crown = geo.set_precision(poly.buffer(-.63, join_style=2), .001)
    if crown.is_empty:
        return []
    triangles = []
    for shape in (poly.difference(crown), crown):
        for tri in geo.constrained_delaunay_triangles(shape).geoms:
            for x,z in orient(tri).exterior.coords[:-1]:
                triangles.extend((round(x,3), int(crown.distance(geo.Point(x,z)) < .0008), round(z,3)))
    return triangles


def fit_shape(shape,key,bounds,angle):
    x,z,r,b = bounds
    # Align the long embankment facades before fitting their block.
    correction = {"3296328":6,"28566714":-5,"3170387":-9,"216655164":-9,"2001070":-13,
                  "1067948":-3,"270634":-3,"1084724":-3,
                  "1502547":-52,"3798383":-52,"16774540":-69}
    shape = rotate(shape,correction.get(key,front_angles.get(key,0)))
    x0,z0,x1,z1 = shape.bounds
    p = translate(scale(shape,(r-x)/(x1-x0),(b-z)/(z1-z0),origin=(x0,z0)),x-x0,z-z0)
    return rotate(p,angle,use_radians=True)


def compile_sites(lots, land, streets, walks, built, income_house):
    result = {}
    occupied = built
    island_plots = list(quay_plots())
    cx,cz,width,depth,yaw,_ = income_house
    island_plots.append((OBOLENSKY_ID, "Доходный дом князя П. С. Оболенского",
                         (cx-width/2+.24, cz-depth/2+.28, cx+width/2-.24, cz+depth/2-.28),
                         "dec9a0",4,-yaw))
    island_ids = {row[0] for row in island_plots}
    for key, name, (x,z,r,b), color, levels, angle in [(*s,0.) for s in SITES]+island_plots:
        _, title, address, floors, height, rings, _ = lots[key]
        paths = [list(zip(raw[::2],raw[1::2])) for raw in rings]
        shape = geo.Polygon(paths[0], paths[1:])
        if key in palace.SOURCE:
            shape = palace.metric(key)
        p = fit_shape(shape,key,(x,z,r,b),angle)
        island = key in island_ids
        # The coarse first-pass outline erased gateway recesses and rounded
        # academic courts. Preserve them on the already reserved plots.
        tolerance = .006 if key in palace.SOURCE else (.04 if island else .075)
        p = orient(geo.set_precision(p.simplify(tolerance),.001))
        assert not p.is_empty and p.is_valid and address, key
        for kind,other in [('street',streets),('walk',walks),('overlap',occupied)]:
            if p.distance(other)<.3:
                raise ValueError((key,kind,p.intersection(other).bounds))
        assert land.covers(p), ('water',key,p.difference(land).bounds)
        occupied = occupied.union(p)
        def flat(points):
            return [round(v,3) for pair in points for v in pair]
        result[key] = dict(title=name or title,address=address,levels=levels or floors,
                           color=color,center=[(x+r)/2,(z+b)/2],
                           walls=[flat(ring.coords[:-1]) for ring in [p.exterior,*p.interiors]],
                           roof=flat(pt for t in geo.constrained_delaunay_triangles(p).geoms
                                     for pt in orient(t).exterior.coords[:-1]))
        if island:
            data = result[key]
            data["quay_yaw"] = round(-angle, 6)
            data["quay_span"] = [round(r-x,3),round(b-z,3)]
            data["hipped"] = _hipped_roof(p)
    return result


def nevsky_frontages(source, houses):
    # Anchors on the compressed Nevsky, ordered from the Admiralty.
    # Preserve drive-through arches and the geometry of the campaign courtyards.
    result = {}
    for x,z,key,title,floors in FRONTS:
        # The two Sadovaya corners have been cut back, keeping their outer walls.
        radius = 3 if key in ('60203061','16655507') else .1
        lot, = [l for l in houses if math.dist(l[:2],(x,z))<radius]
        address = source[key][2]
        number = int(address.split()[-1].split('/')[0])
        assert (z > -487+(x+208)*3/13) == (number%2 == 1)
        lot[5] = floors
        result[key] = dict(title=title,address=address,center=lot[:2],levels=floors,
                           width=lot[2],depth=lot[3],yaw=lot[4])
    return result
