"""Fit selected OpenStreetMap buildings to the compressed campaign blocks."""
import base64
import gzip
import math
import json
from pathlib import Path

import shapely as geo
from shapely.affinity import rotate, scale, translate
from shapely.geometry.polygon import orient

# OSM id, display name, playable envelope, finish, storeys (0 uses OSM).
# Several adjoining buildings share a single compressed street block.
SITES = [
    ("28966446","Спас на Крови",(13.4,-544,21.5,-531),"ae6445",3),
    ('1374229','Сенат',(-329,-431,-308,-426),'e2bd82',3),
    ('1604296','Синод',(-325,-414,-308,-409),'e2bd82',3),
    ('11284410','Конногвардейский манеж',(-320,-397,-308,-392),'e6cd98',1),
    ('1101405','Дом Мятлевых',(-316,-357,-300,-351),'caa98c',3),
    ('69741370','Дом Зубова',(-312,-380,-307.5,-373),'c59779',4),
    ('284113','Дом Миллера',(-317,-380,-312.5,-373),'caba9c',5),
    ('3077276','Дом Лобанова-Ростовского',(-233,-428,-225,-401),'e6c593',3),
    ('1026243','',(-233,-400,-223,-391),'c9b394',4),
    ('49861780','Англетер',(-233,-390,-222,-372),'daba94',0),
    ('3107676','Астория',(-242,-355,-228,-347),'b77e72',0),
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


def quay_plots():
    for key,name,x,z,dx,dz,u,v,w,h,color,levels in QUAY:
        angle = math.atan2(dz,dx)
        cx = x+u*math.cos(angle)+v*math.sin(angle)
        cz = z+u*math.sin(angle)-v*math.cos(angle)
        yield (key,name,(cx-w/2,cz-h/2,cx+w/2,cz+h/2),color,levels,angle)


def quay_reserve():
    return geo.union_all([rotate(geo.box(*bounds),angle,use_radians=True)
                          for _,_,bounds,_,_,angle in quay_plots()]).buffer(1)


def read_lots():
    source = Path(__file__).parent.parent / 'isaac1899'
    def read(i):
        return json.loads((source / f'centre_{i}.json').read_text())
    chunks = [read(i)['gzip'] for i in range(read(0)['count'])]
    data = json.loads(gzip.decompress(base64.b64decode(''.join(chunks))))
    return {lot[0]:lot for lot in data['lots']}


def compile_sites(lots, land, streets, walks, built):
    result = {}
    occupied = built
    for key, name, (x,z,r,b), color, levels, angle in [(*s,0.) for s in SITES]+list(quay_plots()):
        _, title, address, floors, height, rings, _ = lots[key]
        paths = [list(zip(raw[::2],raw[1::2])) for raw in rings]
        shape = geo.Polygon(paths[0], paths[1:])
        # Align the long embankment facades before fitting their block.
        correction = {"3296328":6,"28566714":-5,"3170387":-9,"216655164":-9,"2001070":-13}
        shape = rotate(shape,correction.get(key,0))
        x0,z0,x1,z1 = shape.bounds
        p = translate(scale(shape,(r-x)/(x1-x0),(b-z)/(z1-z0),origin=(x0,z0)),x-x0,z-z0)
        p = rotate(p,angle,use_radians=True)
        p = orient(geo.set_precision(p.simplify(.21),.001))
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
    return result


def nevsky_frontages(source, houses):
    # Anchors on the compressed Nevsky, ordered from the Admiralty.
    # Preserve drive-through arches and the geometry of the campaign courtyards.
    anchors = [
        (-167.2,-461,'1027334'), (-122.1,-448,'1028087'),
        (-71,-436.2,'1268114'), (-41.1,-467.7,'102305449'),
        (9.5,-454.7,'7034614'), (33.9,-450.3,'2873195'),
        (55.3,-453,'60203061'), (79.3,-447.5,'16655507'),
    ]
    result = {}
    for x,z,key in anchors:
        lot, = [l for l in houses if abs(l[0]-x)<.1 and abs(l[1]-z)<.1]
        _,title,address,floors,*_ = source[key]
        number = int(address.split()[-1])
        assert (z > -487+(x+208)*3/13) == (number%2 == 1)
        lot[5] = floors
        result[key] = dict(title=title,address=address,center=lot[:2],levels=floors,
                           width=lot[2],depth=lot[3],yaw=lot[4])
    return result
