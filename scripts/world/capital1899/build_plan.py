"""Offline-only. Run with Shapely 2.x to rebuild the bundled Godot street plan."""
import json, math, random
from pathlib import Path
from shapely.geometry import Polygon, LineString, Point, box
from shapely.ops import unary_union, triangulate
from shapely.affinity import rotate

rng = random.Random(1899)
main = Polygon([(-405,-290),(-383,-381),(-343,-459),(-292,-520),(-227,-585),(-159,-615),(-68,-644),(49,-663),(147,-660),(203,-623),(203,-290)])
spit = Polygon([(-525,-711),(-404,-686),(-335,-661),(-263,-624),(-253,-605),(-265,-589),(-331,-534),(-405,-482),(-525,-451)])
hare = Polygon([(-246,-698),(-212,-739),(-110,-765),(-65,-745),(-85,-718),(-190,-683)])
side = Polygon([(-498,-837),(127,-837),(168,-758),(107,-726),(-30,-716),(-99,-785),(-228,-755),(-284,-705),(-412,-738),(-498,-773)])
islands = unary_union([main,spit,hare,side])
channels = [
 (12,[(-10,-673),(-15,-601),(-35,-560),(-39,-517),(-54,-478),(-95,-456),(-135,-407),(-201,-360),(-259,-336),(-330,-341),(-410,-363)]),
 (10,[(-22,-587),(3,-549),(7,-497),(-12,-446),(-12,-415),(-24,-376),(-88,-345),(-123,-315),(-193,-310),(-226,-346)]),
 (22,[(63,-681),(59,-609),(75,-562),(99,-516),(110,-459),(104,-415),(84,-366),(45,-335),(-10,-329),(-100,-321),(-142,-290),(-150,-272)])]
def strip(line,w):
    return LineString(line).buffer(w/2,join_style=2,cap_style=2)
water = unary_union([strip(line,w) for w,line in channels])
land = islands.difference(water)
# The streets and the canal banks are clipped before generating any individual lot.
rays = [[(-208,-487),(104,-415),(160,-402),(197,-365),(197,-290)],
        [(-208,-487),(-39,-300),(-39,-290)], [(-208,-487),(-163,-299)]]
roads=[(15,rays[0]),(11,rays[1]),(10,rays[2])]
def street(w,*pts): roads.append((w,list(pts)))
street(11,(-319,-436),(-230,-475),(-208,-487),(-164,-480),(-119,-466),(-32,-457),(86,-483),(194,-481))
street(10,(-352,-367),(-313,-365),(-229,-363),(-163,-359),(-80,-337),(-39,-300))
street(9,(-332,-437),(-313,-365),(-280,-303),(-163,-299),(-39,-299))
street(9,(-228,-476),(-222,-393),(-216,-300))
street(8,(-272,-527),(-238,-478))
street(9,(-176,-490),(-179,-537),(-194,-588))
street(9,(-102,-461),(-102,-486))
street(10,(-50,-575),(-53,-512),(-72,-456),(-96,-383),(-118,-311))
street(9,(-47,-554),(58,-559),(191,-559))
street(8,(-35,-601),(58,-610),(190,-600))
street(8,(-33,-516),(69,-518),(135,-522),(191,-518))
street(9,(31,-638),(31,-488),(20,-435))
street(10,(136,-638),(136,-521),(148,-406),(130,-316))
street(8,(190,-603),(191,-518),(194,-481),(189,-374))
street(9,(104,-415),(78,-366),(20,-349),(20,-290))
street(9,(-39,-290),(-39,-304),(15,-359),(32,-375),(146,-379),(197,-390),(197,-365))

street(8,(-154,-423),(-96,-383),(-45,-359),(43,-359))
street(8,(-114,-441),(-73,-393),(-29,-369))
street(9,(-361,-404),(-321,-414))

# Floating crossings of the Neva and the lines on Vasilyevsky.
street(11,(-179,-537),(-188,-560),(-263,-602),(-268,-624),(-314,-620),(-321,-596),(-505,-519))
street(10,(-304,-443),(-402,-496),(-494,-622))
street(10,(-483,-667),(-355,-564),(-321,-540))
street(9,(-504,-596),(-370,-646),(-323,-607),(-296,-566))
street(8,(-456,-471),(-478,-589),(-496,-685))
street(9,(-427,-537),(-460,-615),(-480,-684))
street(9,(-407,-531),(-342,-593),(-300,-644),(-308,-718),(-320,-794))
street(8,(-448,-798),(-320,-794),(-204,-807),(-67,-804),(98,-792))
street(9,(-433,-756),(-410,-828))
street(8,(-367,-737),(-364,-826))
street(8,(-244,-760),(-257,-831))
street(8,(-153,-780),(-168,-832))
street(8,(-56,-795),(-34,-729),(-3,-626),(-16,-602))
street(9,(-39,-744),(102,-755),(98,-792))
street(7,(44,-738),(35,-830))
street(6,(-82,-730),(-43,-757))
# Clip island street ends to the bank, leaving only deliberate bridges over open water.

streets=unary_union([strip(l,w).buffer(.15) for w,l in roads])
plazas=[box(-173,-601,-54,-491),box(-241,-546,-177,-500),box(-310,-445,-232,-352),
        box(-324,-478,-277,-439),box(-65,-443,-21,-386),box(8,-420,65,-378),box(-82,-335,-31,-302),
        box(-308,-628,-265,-578),box(153,-389,189,-344)]
reserved=unary_union(plazas+[hare,box(-186,-607,-39,-482),box(-70,-617,-47,-584),box(-242,-555,-169,-482),box(-357,-447,-305,-424),box(-317,-634,-261,-570),box(-17,-637,53,-562),box(-148,-510,-61,-474)])
# Keep the entire footprint of each street wall on its plot, even at acute corners.
blocks=land.buffer(-7,join_style=2).difference(streets.buffer(2.5)).difference(reserved.buffer(2))
def parts(g):
    if g.is_empty: return
    if g.geom_type in ('Polygon','LineString'): yield g
    elif hasattr(g,'geoms'):
        for p in g.geoms: yield from parts(p)
lots=[]
for block in parts(blocks):
    if block.area<125: continue
    room=block.buffer(.01)
    ring=list(block.simplify(.9).exterior.coords)
    edges=sorted(zip(ring,ring[1:]),key=lambda ab:-math.dist(*ab))
    for a,b in edges:
        length=math.dist(a,b)
        if length<12:continue
        angle=math.atan2(b[1]-a[1],b[0]-a[0])
        u,v=math.cos(angle),math.sin(angle)
        n=1 if block.contains(Point((a[0]+b[0])/2-v,(a[1]+b[1])/2+u)) else -1
        count=max(1,round(length/24))
        for i in range(count):
            for d in [11,8,6]:
                span=length/count
                x=a[0]+span*(i+.5)*u-v*n*(d/2+.5)
                z=a[1]+span*(i+.5)*v+u*n*(d/2+.5)
                if not room.contains(Point(x,z)):continue
                for width in [span-.6,span-5,span-10,10]:
                    if width<9:continue
                    outer=rotate(box(x-width/2,z-d/2,x+width/2,z+d/2),angle,use_radians=True)
                    if room.contains(outer):
                        lots.append([x,z,width,d,-angle+(math.pi if n>0 else 0),rng.choice([2,3,3,4])])
                        room=room.difference(outer.buffer(.1));break
                else: continue
                break
def coords(p):return list(p.exterior.coords)[:-1]
def polygons(shape):
    for p in parts(shape):
        if p.geom_type!='Polygon' or p.area<.001:continue
        if not p.interiors:yield coords(p)
        else:
            for t in triangulate(p):
                yield from polygons(t.intersection(p))
def lines(shape):
    for l in parts(shape):
        if l.geom_type=='LineString':yield list(l.coords)
def rounded(x):
    if isinstance(x,(list,tuple)):return [rounded(i) for i in x]
    return round(x,3)
banks=land.boundary.difference(streets.buffer(.55)).difference(box(-92,-290.2,204,-288))
# Short abutments meet the quay. Never cut the old town at the southern seam.
decks=streets.difference(land).difference(box(-92,-290,205,-250))
walks=streets.buffer(1.95,join_style=2).difference(streets).intersection(land)
# Lamps are allowed on dry sidewalks only, outside junctions.
lights=[]
for i,(width,path) in enumerate(roads):
    axis=LineString(path)
    for j in range(13,int(axis.length)-6,24 if i<3 else 52):
        a,b=axis.interpolate(j),axis.interpolate(j+1)
        offset=(width/2+1.25)*(-1 if j%3==0 else 1)
        pole=Point(a.x+(b.y-a.y)*offset,a.y-(b.x-a.x)*offset)
        if land.contains(pole) and streets.distance(pole)>.75 and all(pole.distance(p)>8 for p in lights):
            lights.append(pole)
# A raised granite apron follows the water even between the radial streets.
quays=land.difference(land.buffer(-3.4,join_style=2)).difference(streets.buffer(2.1))
assert streets.geom_type == "Polygon", "Detached street"
data=dict(quays=list(polygons(quays)),lights=[(p.x,p.y) for p in lights],walks=list(polygons(walks)),land=list(polygons(land)),streets=list(polygons(streets)),plazas=list(polygons(unary_union(plazas).intersection(land))),
          banks=list(lines(banks)),rails=list(lines(streets.boundary.difference(land.buffer(.4)))),lots=lots,rays=rays,
          paths=[l for w,l in roads],area=land.area)
Path(__file__).with_name('plan.json').write_text(json.dumps({k:rounded(v) for k,v in data.items()},separators=(',',':')))
print('area',land.area,'lots',len(lots),'decks',decks.area,'roads',len(roads))
