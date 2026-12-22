"""East Peski. One similarity transform for the whole OSM extract."""
import json
from pathlib import Path
import shapely as g
from shapely.geometry.polygon import orient
from mytninskaya import MYTNINSKAYA
from peski_extension import point

FILE = Path(__file__).with_name("peski_source.json")
PATCH = g.Polygon([(358,-355),(378,-409),(429,-515),(417,-551),(407,-598),
                   (484,-611),(570,-610),(526,-386),(362,-343)])
# One representative carriageway on divided avenues. Concatenate adjacent ways.
AXES = [
    ("3-я Рождественская улица",[420569829]),
    ("8-я Рождественская улица",[1112689761,1327802253]),
    ("10-я Рождественская улица",[190457146,471603591]),
    ("Мытнинская улица",[774614847,707051937,1547454442]),
    ("Мытнинская улица",[707051940]),
    ("Старорусская улица",[1123564316,1518561189,1518561188,130849409,72030384,938469082]),
    ("Евгеньевская улица",[1518561192,35567515]),
    ("Кирилловская улица",[1518561193,31368694,471971314,1518561195,1518561194]),
    ("Калашниковский проспект",[96853856,511338802,125671188,1123568297]),
    ("Новгородская улица",[1315983356,1315936662,1327801331]),
    ("Новгородская улица",[1315936660]),
]


def metric(x,y):
    return (x-30.374235)*55750-(y-59.930683)*111400j


ORIGIN = complex(*MYTNINSKAYA[0])
FACTOR = (complex(*point(159,167))-ORIGIN)/metric(30.378838,59.93484)


def project(x,y):
    p = ORIGIN+metric(x,y)*FACTOR
    return p.real,p.imag


def axes(source):
    for title,ids in AXES:
        path = []
        for key in ids:
            pts = [project(*p) for p in source['r'+str(key)][1]]
            if path:
                if path[-1] == pts[-1]:
                    pts.reverse()
                assert path[-1] == pts[0],key
                pts = pts[1:]
            path.extend(pts)
        yield title,g.LineString(path)


def shapes(source):
    for key,(tags,geom) in source.items():
        if key.startswith("r"):
            continue
        shape = g.geometry.shape(geom)
        for i,p in enumerate(shape.geoms):
            rings = [[project(*xy) for xy in r.coords] for r in [p.exterior,*p.interiors]]
            poly = g.Polygon(rings[0],rings[1:])
            if PATCH.contains(poly):
                yield f"{key}_{i}",tags,poly


def extract(raw):
    keys = {'r'+str(i) for _,ids in AXES for i in ids}
    keys.update(k.split('_')[0] for k,_,_ in shapes(raw))
    result = {}
    for key in sorted(keys):
        tags,geom = raw[key]
        if not key.startswith('r'):
            tags = {k:v for k,v in tags.items() if k in
                    ('building','building:levels','addr:street','addr:housenumber','start_date')}
        result[key] = [tags,geom]
    return result


SOURCE = json.loads(FILE.read_text())
ROADS = []
NAMES = []
PINS = []
for title,line in axes(SOURCE):
    path = list(line.simplify(.15).coords)
    width = 4.4 if title in ("Новгородская улица","Калашниковский проспект") else 3.4
    ROADS.append((width,path))
    NAMES.append([title,width/2+1.5,path])
    if title not in ("Мытнинская улица","Калашниковский проспект","3-я Рождественская улица",
                     "8-я Рождественская улица") and title not in dict(PINS):
        fraction = .32 if title=="Старорусская улица" else .5
        anchor = g.LineString(path).interpolate(fraction,normalized=True).coords[0]
        PINS.append([title,anchor])
        if title=="10-я Рождественская улица":
            PINS.append(["10-я Советская улица",anchor])


def buildings(streets,occupied):
    result = {}
    setback = streets.intersection(PATCH.buffer(2)).buffer(.21,join_style=2)
    palette = ["e3bc87","c99b82","dbcea2","b9c9b8","e4d8c0","ceb6a1"]
    def flat(points):
        return [round(v,3) for pair in points for v in pair]
    for key,tags,poly in shapes(SOURCE):
        year = tags.get("start_date","")[:4]
        if year.isdigit() and int(year)>1899:
            continue
        if tags['building'] in ('construction','garages') or poly.area<6:
            continue
        if poly.distance(occupied)<.35 or poly.distance(PATCH.boundary)<2:
            continue
        # Only trim a corner if the full courtyard and >97% of the footprint survive.
        cut = poly.difference(setback)
        if (cut.geom_type!="Polygon" or cut.area<.971*poly.area
                or len(cut.interiors)!=len(poly.interiors)):
            continue
        p = orient(g.set_precision(cut,.001))
        levels = tags.get('building:levels','')
        floors = int(levels) if levels.isdigit() else (1 if p.area<22 else 3)
        address = ' '.join(tags.get(n,'') for n in ('addr:street','addr:housenumber')).strip()
        result[key] = dict(address=address,title="",center=flat([p.representative_point().coords[0]]),levels=max(1,floors),
            color=palette[int(key[1:].split('_')[0])%len(palette)],
            walls=[flat(r.coords[:-1]) for r in [p.exterior,*p.interiors]],
            roof=flat(pt for t in g.constrained_delaunay_triangles(p).geoms
                      for pt in orient(t).exterior.coords[:-1]))
        result[key]["polygon"] = g.set_precision(p,0)
    return result
