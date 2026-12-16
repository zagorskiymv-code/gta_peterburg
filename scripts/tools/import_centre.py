"""Compile OSM API extracts and OpenFreeMap water tiles. See docs/centre.md."""
import base64
import gzip
import json
import math
import sys
import xml.etree.ElementTree as ET
from pathlib import Path
import mapbox_vector_tile
import shapely as g
from shapely.affinity import affine_transform, rotate
from shapely.geometry.polygon import orient
from import_isaac import project, ANGLE

target = Path(__file__).parents[1]/'world/isaac1899'

nodes, ways, relations = {}, {}, {}
for file in sorted(Path(sys.argv[1]).glob('*.osm')):
    root = ET.parse(file)
    for n in root.findall('node'):
        nodes[n.get('id')] = project(n)
    for tag, dest in [('way', ways), ('relation', relations)]:
        for obj in root.findall(tag):
            refs = [(m.get('ref'),m.get('role')) for m in obj.findall('member')
                    if m.get('type')=='way'] if tag=='relation' else [n.get('ref') for n in obj.findall('nd')]
            dest[obj.get('id')] = (refs,{t.get('k'):t.get('v') for t in obj.findall('tag')})

def flat(coords):
    return [round(c,1) for p in coords for c in p]

def triangles(shape):
    return flat(p for tri in g.constrained_delaunay_triangles(shape).geoms
                for p in orient(tri).exterior.coords[:-1])

def polygons(shape):
    if shape.geom_type=='Polygon':
        if shape.area>1:
            yield orient(shape)
    elif hasattr(shape,'geoms'):
        for part in shape.geoms:
            yield from polygons(part)

def combine(parts):
    return g.union_all(parts).buffer(0).simplify(.35)

# Northern extension covers both bridgeheads on Hare Island.
area = g.box(-1000,-1740,3440,1220).union(g.box(-205,-2170,1300,-1740))
extent = rotate(area,ANGLE,origin=(0,0),use_radians=True)
water = []
for tile in sorted(Path(sys.argv[2]).glob('*.pbf')):
    x,y = map(int,tile.stem.split('-'))
    layer = mapbox_vector_tile.decode(tile.read_bytes(),default_options={'y_coord_down':True}).get('water',dict(extent=4096,features=[]))
    def lat(v):
        return math.degrees(math.atan(math.sinh(math.pi*(1-v/8192))))
    scale = layer['extent']
    matrix = [360*55910/(16384*scale),0,0,(lat(y)-lat(y+1))*111411/scale,
              (x*360/16384-180-30.3061)*55910,(59.9341-lat(y))*111411]
    for f in layer['features']:
        poly = g.geometry.shape(f['geometry']).buffer(0).intersection(g.box(0,0,scale,scale))
        water.append(rotate(affine_transform(poly,matrix),ANGLE,origin=(0,0),use_radians=True))
wet = combine(water).intersection(extent)
land = extent.difference(wet)
roads, parks, bridges, lots = [], [], [], []
widths = dict(primary=12,secondary=10,tertiary=9,residential=7,unclassified=6,
              pedestrian=6,living_street=5,service=4,trunk=13,footway=2.2)
lines = {k:g.LineString([nodes[r] for r in refs]) for k,(refs,_) in ways.items() if len(refs)>1}
members = set()
def collect(k, tags, poly):
    if tags.get('leisure') in ('park','garden') or tags.get('landuse')=='grass':
        parks.append(poly)
    if tags.get('building','no') in ('no','roof','construction') or k=='3229838':
        return
    street = tags.get('addr:street') or tags.get('addr:place','')
    address = (street+' '+tags.get('addr:housenumber','')).strip()
    if not street or 'addr:housenumber' not in tags:
        address = ''
    name = tags.get('name','')
    try:
        floors = max(1,min(15,int(float(tags['building:levels']))))
    except (ValueError,KeyError):
        floors = 4 if poly.area>450 else 2
    try:
        h = float(tags['height'].split()[0])
    except (ValueError,KeyError,IndexError):
        h = floors*3.65+1
    for p in polygons(poly.simplify(.55)):
        if not extent.intersects(p) or p.area<22:
            continue
        if p.area>2000 or any(a in name for a in ('собор','Зимний дворец','Гостиный','Зингер')):
            print(k,name,address,round(p.area),flat([p.centroid.coords[0]]))
        lots.append([k,name,address,floors,round(h,1),[flat(r.coords[:-1]) for r in [p.exterior,*p.interiors]],triangles(p)])

for k,(refs,tags) in relations.items():
    if tags.get('type')!='multipolygon' or not ('building' in tags or 'leisure' in tags):
        continue
    ids = [r for r,role in refs if role in ('outer','inner','')]
    if ids and all(i in lines for i in ids):
        poly = g.build_area(g.MultiLineString([lines[i] for i in ids]))
        if not poly.is_empty:
            collect(k,tags,poly)
            if 'building' in tags:
                members.update(ids)
for k,line in lines.items():
    tags=ways[k][1]
    road=tags.get('highway','').removesuffix('_link')
    if road in widths and tags.get('tunnel','no')=='no' and tags.get('indoor')!='yes':
        width=widths[road]
        if tags.get('oneway')=='yes':
            width=min(width,7)
        path=line.buffer(width/2,quad_segs=2)
        roads.append(path)
        if tags.get('bridge','no')!='no':
            bridges.append(path.buffer(3))
    if k not in members and line.is_closed and len(line.coords)>=4:
        collect(k,tags,g.Polygon(line).buffer(0))

deck=combine(bridges).intersection(extent)
ground=land.union(deck)
road=combine(roads).intersection(ground).simplify(.35)
walk=road.buffer(2.1,quad_segs=2).difference(road).intersection(ground).simplify(.4)
green=combine(parks).intersection(land).difference(road).simplify(.6)
data=dict(lots=lots,land=triangles(ground),roads=triangles(road),walks=triangles(walk),
          green=triangles(green),edge=flat(extent.exterior.coords[:-1]))
print(data['edge'])
print(len(lots),sum(bool(l[2]) for l in lots),len(data['roads']))
packed=gzip.compress(json.dumps(data,ensure_ascii=False,separators=(',',':')).encode(),mtime=0)
encoded=base64.b64encode(packed).decode()
for i in range(0,len(encoded),500000):
    (target/f'centre_{i//500000}.json').write_text(json.dumps({'credit':'© OpenStreetMap contributors, ODbL 1.0; OpenFreeMap','gzip':encoded[i:i+500000],'count':math.ceil(len(encoded)/500000)}))

# Use the midpoint of the longest visible segment as a street label anchor.
streets = {}
raised = {}
for k,line in lines.items():
    tags = ways[k][1]
    if 'building' in tags and ('building:min_level' in tags or 'min_height' in tags):
        try:
            raised[k] = float(tags.get('min_height',float(tags.get('building:min_level',0))*3.65))
        except ValueError:
            pass
    if tags.get('highway') not in widths or 'name' not in tags:
        continue
    segment = line.intersection(extent)
    name = tags['name']
    if segment.length > 25 and (name not in streets or streets[name].length < segment.length):
        streets[name] = segment
anchors = {name:flat(line.interpolate(.5, normalized=True).coords) for name,line in streets.items()}
(target/'streets.json').write_text(json.dumps(dict(labels=anchors,raised=raised),ensure_ascii=False,indent=2))

curbs = [flat(line.coords) for k,line in lines.items()
         if ways[k][1].get('barrier')=='kerb' and extent.covers(line)]
(target/'curbs.json').write_text(json.dumps(curbs))

# Cut mapped passages through the lower walls, retaining the roofs above them.
paths = [line.buffer(2.55, cap_style='square') for k,line in lines.items()
         if ways[k][1].get('tunnel')=='building_passage']
openings = g.union_all(paths)
g.prepare(openings)
passages = {}
for k,_,_,_,_,rings,_ in lots:
    for ring in rings:
        pts = list(zip(ring[::2],ring[1::2]))
        for i,b in enumerate(pts):
            a = pts[i-1]
            segment = g.LineString([a,b])
            if not openings.intersects(segment):
                continue
            parts = []
            for cut in (False,True):
                shape = segment.intersection(openings) if cut else segment.difference(openings)
                for part in g.get_parts(shape):
                    if part.length>.05:
                        parts.append([*flat([part.coords[0],part.coords[-1]]),int(cut)])
            passages[f'{k}/{ring[0]:.1f}/{ring[1]:.1f}/{i}'] = parts
packed = gzip.compress(json.dumps(passages,separators=(',',':')).encode(),mtime=0)
(target/'passages.json').write_text(json.dumps({'gzip':base64.b64encode(packed).decode()}))
