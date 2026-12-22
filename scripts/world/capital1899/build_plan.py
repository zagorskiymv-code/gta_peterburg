"""Offline-only. Run with Shapely 2.x to rebuild the bundled Godot street plan."""
import json, math, random
from shapely.affinity import translate
from pathlib import Path
from shapely.geometry import Polygon, LineString, Point, box
from shapely.ops import unary_union, triangulate
from shapely.affinity import rotate

from historic_sites import (hare, fort, arsenal, moat, moat_walks, fort_buildings, fort_houses, fort_lanes, fort_paving,
                            fort_lawns, fort_trees, gates, walls, wall_blocks,
                            kazan, kazan_square, kaz_parts, columns, outline,
                            parterres as cathedral_lawns, west_garden)

from central_survey import fit_central_blocks, SADOVAYA
import northern_islands as delta
from river_scale import Delta, NORTH, north, north_line, shifted
import street_links as links
import center_extension as center
import novo_admiralty as admiralty
import salny_buyan as salny
import island_extension as vo
import island_1899_mid as vo_mid
import island_1899_west as vo_west
import mainland_extension as east
import peski_extension as peski
import parish_extension as parish
import mytninskaya as myt
import kirillovskaya as kir
import palace_survey
from modern_sites import compile_sites, fit_shape, nevsky_frontages, quay_reserve, read_lots

rng = random.Random(1899)
main = Polygon([(-90,-290),(-104,-281),(-126,-274),(-148,-274),(-173,-280),(-204,-302),(-223,-302),(-242,-283),(-230,-274),(-213,-258),(-232,-241),(-244,-203),(-315,-218),(-366,-254),(-405,-290),(-383,-381),(-343,-459),(-292,-520),(-227,-585),(-159,-615),(-68,-644),(49,-663),(147,-660),(203,-623),(203,-511),(229,-473),(236,-379),(229,-318),(213,-290)])
spit = Polygon([(-525,-711),(-404,-686),(-335,-661),(-300,-644),(-276,-634),(-263,-630),(-253,-623),(-249,-614),(-248,-606),(-251,-598),(-257,-593),(-265,-589),(-331,-534),(-405,-482),(-525,-451)])
side = Polygon([(-498,-837),(127,-837),(168,-758),(107,-726),(-30,-716),(-48,-741),(-59,-760),(-77,-774),(-105,-782),(-136,-781),(-177,-771),(-208,-758),(-232,-740),(-256,-710),(-284,-705),(-319,-720),(-352,-739),(-399,-754),(-433,-764),(-450,-754),(-498,-773)])
assert not hare.intersects(side) and not hare.intersects(main)
islands = unary_union([main,spit,hare,side,*delta.islets])
channels = [
 (4,moat),
 # The Winter Canal separates the palace quarter from the Marble Palace.
 # Its two nineteenth-century crossings are the quay and Millionnaya.
 (4,[(-45.4,-650),(-45.4,-583.5),(-33,-576.6)]),
 # Fontanka feeds the Moika. The narrow Swan Canal separates the
 # Summer Garden from the parade ground (Strunsky, 1897).
 (7,[(19,-670),(19,-581)]),
 (12,[(72,-574),(19,-581),(-12,-593),(-28,-590),(-35,-560),(-39,-517),(-54,-478),(-95,-456),(-135,-407),(-201,-360),(-230,-337),(-263,-333),(-284,-333),(-318,-341),(-352,-367)]),
 (10,[(-12,-593),(3,-549),(7,-497),(-12,-446),(-12,-415),(-24,-376),(-88,-345),(-119,-338),(-157,-332),(-195,-336),(-223,-354)]),
 (22,[(63,-681),(59,-609),(75,-562),(99,-516),(110,-459),(104,-415),(84,-366),(45,-335),(-10,-329),(-96,-325),(-128,-298),(-154,-268)])]
def strip(line,w):
    return LineString(line).buffer(w/2,join_style=2,cap_style=2)
water = unary_union([strip(line,w) for w,line in channels+delta.channels])
# Continuous downstream channel. The southern landing remains on the west bank.
neva_axis=[(-434,-425),(-389,-390),(-345,-353),(-315,-309),(-296,-297),(-269,-293),(-221,-286),(-185,-270),(-165,-247),(-157,-221)]
estuary=LineString(neva_axis[:3]).buffer(22).union(LineString(neva_axis).buffer(10)).union(LineString(neva_axis[6:]).buffer(22))
water=water.union(estuary)
land = islands.difference(water)
assert not land.intersects(LineString(neva_axis))

# The streets and the canal banks are clipped before generating any individual lot.
rays = [[(-208,-487),(104,-415),(148,-405),(162,-401),(175,-395),(185,-386),(192,-374),(196,-361),(198,-343),(198,-319),(197,-290)],
        [(-208,-487),(-39,-300),(-39,-290)], [(-208,-487),(-163,-299)]]
roads=[(19,rays[0]),(13,rays[1]),(12,rays[2])]
def street(w,*pts): roads.append((w,list(pts)))
street(11,(-304,-443),(-276,-445),(-230,-475),(-208,-487))
street(8,(-32,-446),(-32,-457),(86,-483),(194,-481))
street(10,(-313,-365),(-302,-365),(-237,-365),(-229,-363),(-163,-359),(-80,-337),(-39,-300))
street(9,(-340,-437),(-322,-365),(-313,-365))
street(9,(-217,-362),(-205,-318),(-163,-299),(-39,-299))
street(9,(-223,-478),(-215,-393),(-211,-324))
street(8,(-272,-527),(-238,-469))
street(9,(-176,-490),(-179,-537),(-194,-588))
street(9,(-102,-461),(-102,-486))
street(10,(-50,-575),(-53,-512),(-77,-457),(-97,-383),(-111,-315),(-102,-299))
street(9,(-47,-554),(58,-559),(191,-559))
# Palace and Gagarinskaya embankments, across the two mouths only.
street(8,(-164,-604),(-70,-633),(19,-644),(61,-647),(136,-638))
street(8,(136,-600),(190,-600))
street(8,(-33,-516),(69,-518),(135,-522),(191,-518))
# Mikhailovskaya / Dumskaya and the approach to Sennaya, west of Gostiny Dvor.
street(8,(28,-559),(31,-488),(14,-436),(3,-393),(-8,-369),(-49,-315))
street(10,(136,-638),(136,-521),(148,-406),(130,-316))
street(8,(190,-603),(191,-518),(194,-481),(185,-386))
street(8,(191,-423),(219,-423),(224,-380),(222,-327),(198,-327))
street(7,(196,-361),(223,-361))
# The former carriage route ran down the middle of the Fontanka.
# Keep the approach on the right bank and cross the river once.
street(9,(84,-420),(66,-378),(40,-354),(20,-349),(20,-290))
street(9,(-39,-290),(-39,-304),(15,-359),(32,-375),(146,-379),(185,-386))

street(8,(-154,-423),(-96,-383),(-45,-359),(43,-359))
# Quay to the far abutment and a parallel service court behind it.
street(14,(-214,-260.09),(-245,-271.36),(-280,-278))
street(10,(-245,-271.36),(-264,-230),(-333,-252),(-363,-302),(-374,-334))
street(8,(-333,-252),(-313,-293),(-280,-278))
street(10,(-313,-293),(-363,-302))

street(7,(-72,-299),(-72,-290))
street(9,(20,-307),(68,-314),(130,-316),(197,-323))
street(10,(68,-314),(68,-290))
street(9,(-349,-420),(-334,-420))

# Bolshaya Neva. Reserve a 132 m raised crossing plus abutments.
bridge=[(-304,-443),(-420,-506)]
street(22,*bridge)
street(11,(-420,-506),(-442,-518),(-493,-532))
# Lines on Vasilyevsky run across two longitudinal prospects.
street(11,(-505,-519),(-321,-596),(-314,-625),(-270,-626),(-262,-617),(-261,-604))
street(9,(-504,-596),(-370,-646),(-323,-607),(-300,-571))
for x,z,north_end in [(-458,-481,-627),(-442,-518,-677),(-414,-534,-661),(-367,-522,-638),(-332,-547,-612)]:
    street(8,(x,z),(x+round((north_end-z)*.415,2),north_end))
street(9,(-414,-534),(-390,-506),(-367,-522),(-332,-547),(-296,-574))
street(10,*delta.birzhevoy)
street(8,*delta.sampson)
street(9,(-428,-771),(-410,-828))
street(8,(-367,-751),(-364,-826))
street(8,(-244,-767),(-257,-831))
street(8,(-164,-817),(-168,-832))
street(8,(-56,-795),(-34,-729))
street(9,(-39,-744),(20,-749))
street(7,(24,-738),(-11,-830))
# Ioannovsky bridge is the island's only street link on the 1897/98 plans.
street(6,*delta.ioannovsky)
# Keep the middle of Tsaritsyn Meadow open, with roads along its sides.
# Carry the angled landing south of the portico and its gas lamp.
street(7,(-16,-639),(-16,-603),(-39,-603),(-39,-589.6),(-53.5,-584.2),(-50,-575))
street(7,(7,-642),(7,-595),(28,-559))
# Through streets framing the cathedral, Galernaya under the Senate arch,
# and the wide Blue Bridge over the Moika (south of Nicholas I).
street(6,(-302,-443),(-302,-365))
street(6,(-239,-469),(-239,-365))
street(7,(-331,-403),(-302,-403))
street(6,(-326,-386),(-302,-386))
street(6,(-336,-420),(-302,-420))
street(7,(-302,-434),(-239,-434))
street(22,(-269,-345),(-269,-322))
street(6,(-294,-365),(-294,-344),(-267,-342))
street(6,(-248,-365),(-248,-347),(-271,-342))
street(6,(-291,-324),(-269,-324),(-247,-324))
# Palace and Trinity bridge approaches retain the existing driving routes.
crossings = [[(-261,-604),(-249,-589),(-194,-566),(-182,-547)],
            [(-16,-639),(-39,-744)]]
for path in crossings:
    street(9,*path)
roads.extend(delta.added_roads)

# Join the 19 m prospect to the narrower carriageway beside Dyers Court.
def boulevard(width):
    approach=Polygon([(198-width/2,-320),(198+width/2,-320),(201.5,-290),(194,-290)])
    return strip(rays[0][:-1],width).union(approach)
streets=unary_union([boulevard(19).buffer(.15)]+[strip(l,w).buffer(.15) for w,l in roads[1:]])
plazas=[box(-173,-601,-54,-491),box(-241,-546,-177,-500),box(-297,-431,-242,-340),box(-280,-346,-258,-324),
        box(-305,-479,-266,-439),kazan_square,box(8,-425,65,-378),box(-82,-335,-31,-302),
        box(-308,-628,-265,-578),box(153,-389,189,-344)]
plazas.append(delta.trinity_square)
isaac = box(-341,-487,-219,-295)
reserved=unary_union([isaac,quay_reserve()]+plazas+[hare,box(-186,-607,-39,-482),box(-70,-617,-47,-584),box(-242,-555,-169,-482),box(-357,-447,-305,-424),box(-317,-634,-261,-570),box(-148,-510,-61,-474),box(-240,-280,-210,-242)])
# x,z,width,depth,yaw,storeys. Reserve the grounds as well as the buildings.
palaces = [
    [-31.5,-615.5,19,13,math.pi,3],  # Marble Palace
    [41,-630,11,9,0,2],        # Peter I's Summer Palace
    [49,-540,24,21,0,3],       # Engineers' Castle
]
summer = box(22,-640,64,-578).intersection(land.buffer(-3.5))
meadow = box(-16,-643,10,-586).intersection(land.buffer(-3.5))
reserved = reserved.union(unary_union([summer,meadow,box(-50,-626,-20,-608),box(-180,-645,-53,-598),
                                      box(33,-554,63,-524),box(8,-553,23,-523)]))
# Keep the open arc of Alexander Park opposite the fortress instead of
# running the ordinary apartment-house generator up to the water.
alexander_park = Polygon([(-246,-749),(-222,-775),(-172,-797),
                          (-118,-807),(-82,-797),(-62,-775),(-51,-734),(-230,-716)])
arsenal_green = unary_union([outline(lot) for lot in arsenal]).buffer(2)
moat_paths = unary_union([strip(line,3.2) for line in moat_walks])
petrovsky = next(part for part in land.geoms if part.contains(Point(-483,-790)))
vyborg = next(part for part in land.geoms if part.contains(Point(86,-779)))
north_paths = delta.paths(strip)
reserved=reserved.union(unary_union([petrovsky,*delta.islets,north_paths.buffer(2),delta.cabin_garden]))
reserved=reserved.union(west_garden).union(alexander_park).union(arsenal_green).union(moat_paths)
# Keep the entire footprint of each street wall on its plot, even at acute corners.
parks=[box(-245,-510,-226,-493),box(-298,-478,-262,-448).difference(strip([(-275,-479),(-275,-442)],9)),box(-459,-603,-420,-569),box(148,-549,180,-530)]
reserved=reserved.union(unary_union(parks))
blocks=land.buffer(-4.4,join_style=2).difference(streets.buffer(1.95)).difference(strip(rays[0],26.6)).difference(reserved.buffer(2))
def parts(g):
    if g.is_empty: return
    if g.geom_type in ('Polygon','LineString'): yield g
    elif hasattr(g,'geoms'):
        for p in g.geoms: yield from parts(p)
lots=[]
axis_nevsky=LineString(rays[0])
def away_from_street(edge):
    midpoint=LineString(edge).interpolate(.5, normalized=True)
    return streets.distance(midpoint)>4.8

def frontage(edge):
    # First reserve long street walls along Nevsky, then enclose the side courts.
    a,b=edge
    return (max(axis_nevsky.distance(Point(a)),axis_nevsky.distance(Point(b)))>15,-math.dist(a,b))
courts=[]
greens=[]
paving=[]
# Reserve the street wall first. For deep parcels a single arch serves four wings.
for block in parts(blocks):
    if block.area<60: continue
    room=block
    ring=list(block.simplify(.28).exterior.coords)
    # Use remaining quay frontage only after allocating the street walls.
    edges=sorted(zip(ring,ring[1:]),key=lambda e:(away_from_street(e), frontage(e)))
    for a,b in edges:
        length=math.dist(a,b)
        if length<6:continue
        angle=math.atan2(b[1]-a[1],b[0]-a[0])
        u,v=math.cos(angle),math.sin(angle)
        n=1 if block.contains(Point((a[0]+b[0])/2-v*.55,(a[1]+b[1])/2+u*.55)) else -1
        parade = not frontage((a,b))[0]
        if away_from_street((a,b)) and max(land.boundary.distance(Point(p)) for p in (a,b))>4.6:continue
        # Intersect several lines parallel to the street, then verify the entire footprint.
        def at(t,d):return (a[0]+t*u-v*n*d,a[1]+t*v+u*n*d)
        local=rotate(room,-angle,origin=a,use_radians=True)
        for depth in ([25,21,17] if length>=21 and block.area>=580 else [])+[10.2,7.8,5.1]:
            if local.is_empty:break
            runs=box(a[0],a[1]-1,a[0]+length,a[1]+1)
            lo,hi=sorted([a[1]+.28*n,a[1]+(depth+.28)*n])
            for yy in (lo,hi,(lo+hi)/2):
                segment=local.intersection(LineString([(a[0],yy),(a[0]+length,yy)]))
                runs=runs.intersection(translate(segment,yoff=-yy+a[1]))
                if runs.is_empty:break
            for line in parts(runs):
                if line.geom_type!='LineString':continue
                l,r=line.bounds[0]+.1,line.bounds[2]-.1
                if r-l<(18 if depth>16 else 6.4):continue
                span=r-l
                count=max(1,math.ceil(span/(39 if depth>16 else 24)))
                for i in range(count):
                    start=l+span*i/count
                    end=start+span/count-.06
                    width=end-start
                    if width<(16 if depth>16 else 6):continue
                    outer=box(start,lo,end,hi)
                    if not local.covers(outer):continue
                    x,z=at((start+end)/2-a[0],depth/2+.28)
                    yaw=-angle+(math.pi if n>0 else 0)
                    floors=rng.choice([3,4,4,5] if parade else [2,3,3,4])
                    # Lower secondary frontages on Vasilyevsky, continuous multi-storey
                    # street walls along the central commercial axes.
                    if x < -315 and z < -480 and not parade:
                        floors=min(floors,3)
                    if -190 < x < 145 and -640 < z < -370 and width >= 10:
                        floors=max(floors,4 if parade else 3)
                    if depth>16:
                        courts.append([x,z,width,depth,yaw,floors,len(courts)%4])
                    else:
                        lots.append([x,z,width,depth,yaw,floors])
                    local=local.difference(outer.buffer(.025,join_style=2))
        room=rotate(local,angle,origin=a,use_radians=True)
    for pocket in parts(room.buffer(-.55)):
        if pocket.area<22:continue
        (greens if pocket.area>90 and pocket.area/pocket.length>1.3 else paving).append(pocket)
# Carve the cross street after subdivision, before kerbs, lamps and walkers.
fit_central_blocks(lots, courts, plazas, parks, paving, greens)
street(6,*SADOVAYA)
# Keep the old axes for distribution of seeded lamp posts and residents,
# but build the actual carriageways, pavements, banks and collision sheets
# from the corrected geometry. Do not retain a hidden deck across the river.
seed_roads = roads.copy()
seed_land = land
seed_streets = streets.union(strip(SADOVAYA,6).buffer(.15))
links.survey(roads,lots,courts,plazas,greens,paving,strip)
water = unary_union([strip(line,w) for w,line in links.bend_fontanka(channels)+delta.channels]+[estuary])
# Add playable land only after the old parcel and street surveys are
# frozen. Keep the original route seeds separate from the new shores.
core_lots, core_courts, core_paths = len(lots),len(courts),len(roads)
# Preserve local footprints and room between houses. Only the four
# crossing axes between the two groups of banks change length.
relief = Delta(unary_union([side,hare,*delta.islets]))
# Pull back the tip of the Spit and the University quay. The first
# subdivision above stays fixed so the waterfront retains its houses.
# Keep the Little Neva narrower than the main stem. Taper the extra
# foreland to zero at the western seam and at the Exchange.
north_quay = [(-525,-711),(-485,-728),(-444,-726),(-394,-707),
              (-343,-688),(-303,-674),(-276,-642),(-263,-630)]
old_quay = list(spit.exterior.coords)[:6]
foreland = Polygon(north_quay+old_quay[-2:0:-1])
spit = Polygon([*north_quay,(-258,-615),(-259,-602),
                (-265,-589),(-294,-568),(-331,-539),(-372,-511),(-405,-482),(-525,-451)])
reserved = reserved.difference(relief.land).union(shifted(reserved.intersection(relief.land)))
# Widen the Admiralty reach without moving the Galernaya approach.
main = main.difference(Polygon([(-364,-440),(-345,-440),(-330,-456),
                               (-317,-477),(-302,-508),(-343,-517)]))
# The Great Nevka opens out at Sampson Bridge and narrows again at
# the cabin garden. Keep the 30 m mouth in the original street grid.
nevka_reach = Polygon([(-1,-830),(14,-780),(19,-772),(50,-784),(37,-830)])
north_water = water.union(nevka_reach)
core_land = unary_union([main,spit]).difference(water).union(shifted(relief.land.difference(north_water)))
roads = [(w,relief.line(path)) for w,path in roads]
seed_roads = [(w,relief.line(path)) for w,path in seed_roads]
crossings = [relief.line(path) for path in crossings]
lots = [list(relief.point(r)) for r in lots]
courts = [list(relief.point(r)) for r in courts]
greens,paving,plazas = [[relief.patch(p) for p in layer] for layer in (greens,paving,plazas)]
side,hare,petrovsky,vyborg,north_paths,moat_paths,wall_blocks,arsenal_green,alexander_park = map(
    shifted,(side,hare,petrovsky,vyborg,north_paths,moat_paths,wall_blocks,arsenal_green,alexander_park))
fort_houses,arsenal,fort_trees,gates = map(north_line,(fort_houses,arsenal,fort_trees,gates))
fort_buildings = [[i,k,title,north_line(a),north_line(b),gate] for i,k,title,a,b,gate in fort_buildings]
fort_lawns,fort_paving = shifted(fort_lawns),shifted(fort_paving)
vatny_works,trinity = north_line(delta.vatny_works),north_line(delta.trinity)
liteiny = relief.line(delta.liteiny)
center.survey(roads,lots,courts,plazas,greens,paving,strip)
vo.extend(roads,lots,courts,greens,paving,strip)
roads.extend(east.ROADS)
lots.extend(east.LOTS)
courts.extend(east.COURTS)
# Fold every completed stage before appending the next. In particular,
# population seeds are ordinals of the combined stream, not per district.
admiralty.extend(roads,paving,strip)
for patch in (vo_mid,peski):
    roads.extend(patch.ROADS)
    lots.extend(patch.LOTS)
    courts.extend(patch.COURTS)
greens.append(vo_mid.GARDEN)
paving.append(vo_mid.COURT_COBBLES)
# Only after both prior releases: recorded plots, schedules, lights and
# access points retain their previous indices on each public map.
salny.extend(roads,paving,strip)
for patch in (vo_west,parish,myt):
    roads.extend(patch.ROADS)
    lots.extend(patch.LOTS)
    courts.extend(patch.COURTS)
roads.extend(kir.ROADS)
greens.append(vo_west.FIELD)
greens.extend(parish.PARKS)
paving.append(vo_west.FIRE_COURT)
paving.extend(parish.APRONS)
spit = unary_union([spit,vo.EXTRA,vo_mid.PATCH,vo_west.PATCH])
land = unary_union([core_land,center.LAND,vo.EXTRA,east.PATCH,admiralty.LAND,vo_mid.PATCH,peski.PATCH,salny.LAND,vo_west.PATCH,parish.PATCH,myt.PATCH,kir.PATCH])
expanded_lights = [*center.LAMPS,*vo.LAMPS,*east.LAMPS,*admiralty.LAMPS,*vo_mid.LAMPS,*peski.LAMPS,*salny.LAMPS,*vo_west.LAMPS,*parish.LAMPS,*myt.LAMPS]
expanded_walks = [*center.WALKS,*vo.WALKS,*east.WALKS,*admiralty.WALKS,*vo_mid.WALKS,*peski.WALKS,*salny.WALKS,*vo_west.WALKS,*parish.WALKS,*myt.WALKS]
street_names = vo_mid.names(links.street_names(roads) + [*center.NAMES,*vo.NAMES,*east.NAMES,*admiralty.NAMES,*peski.NAMES,*salny.NAMES,*parish.NAMES,*myt.NAMES,*kir.NAMES])
street_names = vo_west.names(street_names)
streets=unary_union([boulevard(19).buffer(.15)]+[strip(l,w).buffer(.15) for w,l in roads[1:]])
# Round the turn between the narrow bridge landing and the wider street;
# flat caps on the two axes alone leave a kerb 27 cm from the driving line.
streets = streets.union(Point(links.GARDEN_LINK[-1]).buffer(3.15))
# Fill junction gaps between the two carriageways of divided streets.
for x,z in [(453,-537),(458.6,-449),(513,-462),(408,-370)]:
    streets = streets.union(Point(x,z).buffer(2.6))
east_sites = kir.buildings(streets,unary_union([outline(l) for l in lots+courts]))
extra_houses = [site.pop("polygon") for site in east_sites.values()]
extra_blocks = unary_union(extra_houses)
print("East Peski",len(extra_houses))
# Reserve the garden's south edge for the Engineer's Bridge approach.
summer = summer.difference(streets.buffer(1.95))
print("courts",len(courts),"greens",len(greens))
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
    if isinstance(x,str):return x
    if isinstance(x,(list,tuple)):return [rounded(i) for i in x]
    return round(x,3)
# Widen the mouths in the parapet where bridge sidewalks continue on land.
central = box(-294,-348,-244,-317).union(box(-70,-783-NORTH,126,-337)).union(box(-286,-619,-175,-530))
central = central.union(unary_union([strip(relief.line(path),16) for path in
         [delta.birzhevoy, delta.sampson, delta.ioannovsky, *[path for _,path in delta.added_roads]]]))
central = central.union(center.APPROACH).union(admiralty.APPROACH).union(salny.APPROACH)
footprint = streets.buffer(1.65,join_style=2).union(strip(rays[0],26))
# Lower Swan Bridge connects the parade ground to the southern alleys.
footbridges = north_paths.union(moat_paths).union(strip([(14.1,-592),(29,-592)],3.6))
def quay_edges(ground, network, roadbed):
    return ground.boundary.difference(footbridges).difference(central.intersection(roadbed)).difference(box(-244,-260,-204,-203)).difference(box(-400,-290.1,-375,-289.9)).difference(network.buffer(.55)).difference(box(-92,-290.2,214,-288))

banks = quay_edges(land, streets, footprint)
# Existing walks are seeded along the earlier quays, then independently
# checked against actual dry land and buildings. Orders are citizen IDs.
seed_banks = quay_edges(seed_land, seed_streets, seed_streets.buffer(1.65,join_style=2).union(strip(rays[0],26)))
# Break only the parapet at stone boat landings. Orient the stairs outwards.
landings_plan=[]
for a,b in [(a,b) for line in lines(banks) for a,b in zip(line,line[1:])]:
    if not any(math.dist(a,p)<.01 for p in [(-315.376,-346.546),(-68,-644),(-159,-615),(-331,-539),(-134.796,-416.738)]):
        # The Panteleimonovsky bridge now clips the south end of this
        # segment. Keep the existing stair at the exact same quay position.
        shore = LineString([a,b])
        stair = Point(52.219,-594.786)
        if shore.distance(stair) > .001:
            continue
        x,z = shore.interpolate(shore.project(stair)).coords[0]
    else:
        x,z=(a[0]+b[0])/2,(a[1]+b[1])/2
    yaw=math.atan2(a[1]-b[1],b[0]-a[0])
    if land.covers(Point(x+math.sin(yaw),z+math.cos(yaw))):yaw+=math.pi
    landing=rotate(box(x-2,z,x+2,z+5.4),-yaw,origin=(x,z),use_radians=True)
    assert landing.intersection(land).area<.001 and not streets.intersects(landing)
    banks=banks.difference(Point(x,z).buffer(2.1))
    seed_banks=seed_banks.difference(Point(x,z).buffer(2.1))
    landings_plan.append([x,z,yaw])
assert len(landings_plan)==6,landings_plan
# Short abutments meet the quay. Never cut the old town at the southern seam.
decks=streets.difference(land).difference(box(-92,-290,205,-250))
# Continue the footways and railings across the central fixed bridges.
# The former wharf remains a public walk from bridge to bridge.
promenade = strip(old_quay,5).intersection(land)
walks = footprint.union(promenade).intersection(land.union(central)).union(footbridges).union(peski.ACCESS).difference(streets)
walks = walks.difference(extra_blocks.buffer(.14))
assert not streets.intersects(summer) and not streets.intersects(footbridges)
assert walks.covers(LineString([(14.1,-592),(29,-592)]))
bridge_edges = streets.union(walks).boundary.difference(land.buffer(.4))
rails = bridge_edges.difference(strip(bridge,26)).difference(box(-223,-273,-202,-242))
salny_bridge = salny.crossing(land)
salny_span = LineString([salny_bridge[1:3],salny_bridge[3:5]])
# The cast-iron bridge has its own railings and uninterrupted ribbed arch.
rails = rails.difference(salny_span.buffer(salny_bridge[-1]*.6))
# Derive kerbs from the union so junctions have no internal seams.
kerbs = streets.boundary.intersection(walks.buffer(.001)).difference(strip(bridge,26))
kerbs = kerbs.difference(box(-92,-290.2,214,-288)).difference(box(-228,-270,-202,-242))
kerbs = kerbs.difference(peski.CROSSING)
peski_crossings = list(polygons(peski.CROSSING.intersection(streets)))

# Protect front doors and the full width of every carriage arch from lamp posts.
def entrance(lot, court=False):
    x,z,w,d,yaw,*_ = lot
    bays = max(2,math.floor(w/2.85+.5))
    u = 0 if court or bays%2 else w/(2*bays)
    x,z = x+u*math.cos(yaw),z-u*math.sin(yaw)
    return LineString([(x+math.sin(yaw)*(d/2+r),z+math.cos(yaw)*(d/2+r))
                       for r in (0,2.4)])

doors=unary_union([entrance(lot).buffer(.85) for lot in lots+palaces[:2]]+
                  [entrance(lot,True).buffer(2.2) for lot in courts+palaces[2:]])
# Lamps are allowed on dry sidewalks only, outside junctions.
lights=[]
for i,(width,path) in enumerate(seed_roads):
    axis=LineString(path)
    for j in range(13,int(axis.length)-6,16 if i==0 else 24 if i<3 else 52):
        a,b=axis.interpolate(j),axis.interpolate(j+1)
        offset=(width/2+(2 if i==0 else 1.25))*(-1 if j%3==0 else 1)
        pole=Point(a.x+(b.y-a.y)*offset,a.y-(b.x-a.x)*offset)
        if i == 5 and -58 < pole.x < -56:
            # Keep the southern lamp on the new dry footway.
            pole = Point(pole.x, -304.75)
        if i == 7 and -86 < pole.x < -85:
            # Clear the granite parapet below the bend in the Fontanka.
            pole = Point(-72, pole.y)
        if pole.distance(Point(228.488,-386.854)) < .002:
            # First Rozhdestvenskaya now runs through the old sidewalk.
            pole = Point(east.offset(east.FIRST,7,-4.32))
        if not isaac.contains(pole) and not doors.contains(pole) and land.contains(pole) and streets.distance(pole)>.75 and all(pole.distance(p)>8 for p in lights):
            lights.append(pole)
# A raised granite apron follows the water even between the radial streets.
quays=land.difference(land.buffer(-3.4,join_style=2)).difference(streets.buffer(2.1)).difference(promenade)
# The two banks connect via the existing movable span and southern street grid.
assert len(list(parts(streets))) == 2, "Detached street"
# The connected carriageway must survive a 1.65 m inset on both sides.
assert len(list(parts(streets.buffer(-1.65)))) == 2, "Pinched junction"
landings = {(-214,-260.09),(-72,-290),(-39,-290),(20,-290),(68,-290),(197,-290)}
for width,path in roads:
    for end in (path[0],path[-1]):
        assert end in landings or land.covers(Point(end)) or streets.boundary.distance(Point(end)) > 1.65, end
# Road surface hierarchy shared by both charts.
avenue=boulevard(18.8)
trunk=unary_union([strip(path,w-.4) for w,path in roads[1:] if w>=10]).difference(avenue)
# Distant banks continue beyond the playable quays. No new streets or districts.
basin_west = min(x for x,_ in vo_west.HORIZON)
horizon = [
 center.HORIZON,
 [(basin_west,-875),(353,-875),(353,-842),(311,-825),(250,-803),(191,-754),(168,-758),(127,-837),(-498,-837),(-498,-773),(-565,-786),(basin_west,-797)],
 [(213,-290),(353,-290),(353,-748),(320,-723),(271,-709),(236,-672),(203,-623),(203,-511),(229,-473),(236,-379),(229,-318)],
 [(353,-748),(810,-748),(810,-290),(353,-290)],
 vo_west.HORIZON]
# Never leave a flat collision sheet across the moving leaves.
cut=strip(bridge,25).difference(Point(bridge[0]).buffer(1)).difference(Point(bridge[1]).buffer(1))
# Regular gravel alleys are gaps in the lawn, at the same grade as the quays.
alleys = unary_union([strip([(x,-640),(x,-582)],2.8) for x in (29,37,45)] +
                     [strip([(22,z),(64,z)],2.6) for z in (-622,-605,-592)])
parterres = summer.difference(alleys).difference(box(33,-638,50,-623))
parks.extend([shifted(islet).buffer(-1.25) for islet in delta.nursery])
parks.extend([petrovsky.buffer(-2),shifted(delta.cabin_garden).difference(outline(trinity[1]).buffer(2)),parterres,box(12,-552,21,-524).difference(box(11,-546,22,-530)),west_garden,*cathedral_lawns,
              alexander_park.intersection(side).intersection(land.buffer(-3.6)).difference(arsenal_green).difference(moat_paths)])
quay_green = foreland.buffer(-4).difference(streets.buffer(4))
parks.append(quay_green)
gardens=unary_union(parks).intersection(land).difference(streets.buffer(3.2)).difference(north_paths)
trees=[(x,z) for x in range(-460,182,6) for z in range(-606,-410,6) if not summer.contains(Point(x,z)) and gardens.contains(Point(x,z).buffer(1.7)) and not (-244<x<-230 and -509<z<-499)]
trees.extend((x,z) for x in (27,33,41,47,52) for z in (-634,-628,-618,-613,-609,-601,-597)
             if gardens.contains(Point(x,z).buffer(.55)))
trees.extend((x,z) for x in range(-242,-56,6) for z in range(-806-NORTH,-730-NORTH,6)
             if gardens.contains(Point(x,z).buffer(1.6)))
trees.extend((x,z) for x in range(-494,-355,5) for z in range(-816-NORTH,-720-NORTH,5)
             if gardens.contains(Point(x,z).buffer(1.25)))
trees.extend((x,z) for x in range(-4,16,4) for z in range(-739-NORTH,-723-NORTH,4)
             if gardens.contains(Point(x,z).buffer(1.3)))
trees.extend((x,z) for x in range(-510,-280,7) for z in range(-724,-639,7)
             if quay_green.contains(Point(x,z).buffer(1.6)))
trees = [pt for pt in trees if footbridges.distance(Point(pt)) > 1]
fort_trees = [pt for pt in fort_trees if footbridges.distance(Point(pt)) > 1]
# Walk on the dry side of the kerb, clear of railings, trees, shops and lamp bases.
from shapely.geometry import MultiPoint
avoids=unary_union([MultiPoint(lights).buffer(.69),MultiPoint(trees).buffer(1.05)])
pavement=core_land.buffer(-1.1).difference(avoids)
pedestrians=[]
def walk(a,b):
    if all(Point(a).distance(Point(p[:2]))>2.8 for p in pedestrians):
        pedestrians.append([*a,*b])
for a,b in [fort.line((-43,0),(-16,0)),fort.line((9,0),(40,0)),
            fort.line((16,4),(16,25)),fort.line((53,0),(72,0)),
            kazan.line((-8,-21),(8,-21)), kazan.line((0,-26),(0,-14))]:
    walk(relief.point(a),relief.point(b))
walk((18.9,-475.8),(18.9,-498.7))  # Mikhailovskaya Square, open central promenade
for x in (29,37,45):
    walk((x,-620),(x,-592))
for z in (-605,-592):
    walk((26,z),(46,z))
for i,(width,path) in enumerate(seed_roads):
    if i==0:
        for sign in [-1,1]:
            for offset in [10.2,12.3]:
                for j in range(6 if offset<11 else 17,355,29):
                    # At the head of Nevsky the old two tracks clipped the
                    # garden lindens and the posts/bench of NevskyStart.
                    # Keep both walking lanes within the same footway.
                    lane = offset
                    if j < 40 and sign > 0:
                        lane = 10.77 if offset < 11 else 11.68
                    elif sign < 0 and j == 6:
                        lane = 10.66
                    def foot(k):
                        return (-208+k-.225*sign*lane,-487+k*3/13+.974*sign*lane)
                    a,b=foot(j),foot(j+22)
                    if pavement.covers(LineString([a,b])):walk(a,b) if j%2 else walk(b,a)
        continue
    if i<3 or i in [3,5,9,13,16,19,21,25] or i>30:
        for j,(a,b) in enumerate(zip(path,path[1:])):
            if math.dist(a,b)<28: continue
            axis=LineString([a,b]).offset_curve((width/2+.63)*(1 if (i+j)%2 else -1))
            for k in range(4,int(axis.length)-19,56):
                leg=LineString([axis.interpolate(k),axis.interpolate(min(k+28,axis.length-3))])
                if pavement.covers(leg) and not reserved.intersects(leg):
                    walk(*list(leg.coords))
# Only uninterrupted quay sections with room between parapet and first frontage.
envelopes=[outline(lot) for lot in lots+courts+palaces+fort_houses+kaz_parts+arsenal+vatny_works+trinity+admiralty.HALLS+vo_mid.SHELTER+salny.WINGS+salny.ANNEXES+salny.PIERS+vo_west.FIRE_BUILDINGS]
envelopes.append(parish.CHURCH_BOUNDS)
envelopes.extend(extra_houses)
built=unary_union(envelopes)
for width,path in kir.ROADS:
    axis = LineString(path)
    for distance in range(13,int(axis.length)-6,24):
        a,b = axis.interpolate(distance),axis.interpolate(distance+1)
        for side in (-1,1):
            d = side*(width/2+1.1)
            pole = Point(a.x+(b.y-a.y)*d,a.y-(b.x-a.x)*d)
            if (walks.covers(pole.buffer(.35)) and built.distance(pole)>1.1
                    and streets.distance(pole)>.75 and MultiPoint(expanded_lights).distance(pole)>9
                    and all(LineString([r[:2],r[2:]]).distance(pole)>1 for r in expanded_walks)):
                expanded_lights.append((pole.x,pole.y))
                break
# Landscape undeveloped yards, leaving a continuous path around the grass.
orchards = kir.PATCH.buffer(-6).difference(streets.buffer(5)).difference(built.buffer(3))
for lawn in parts(orchards.buffer(-3).buffer(3,quad_segs=3)):
    if lawn.area < 80:
        continue
    greens.append(lawn)
    trees.extend((x,z) for x in range(368,570,8) for z in range(-600,-350,8)
                 if lawn.contains(Point(x,z).buffer(1.6)))
clear=pavement.difference(built.buffer(.65)).difference(reserved)
for segment in seed_banks.geoms:
    segment = relief.patch(segment)
    if segment.length<22: continue
    for side in [-2.1,2.1]:
        path=segment.offset_curve(side)
        for k in range(3,int(path.length)-17,64):
            leg=LineString([path.interpolate(k),path.interpolate(k+17)])
            if clear.covers(leg) and all(leg.distance(Point(p[:2]))>26 for p in pedestrians): walk(*leg.coords)
for x,z,w,d,yaw,*_ in courts[:core_courts:6]:
    walk((x,z),(x+math.sin(yaw)*(d/2+.5),z+math.cos(yaw)*(d/2+.5)))
for a,b in delta.rounds:
    walk(north(a),north(b))
# Retain the four original residents whose seed lines no longer fit
# the changed banks. Keep their place in the campaign population.
for index,route in [
    (74,[-384.787,-505.073,-367.533,-517.076]),
    (83,[52.35,-790.68-NORTH,76.285,-788.937-NORTH]),
    (93,[-389.361,-753.128-NORTH,-373.166,-747.959-NORTH]),
    (107,[-260,-605,-262,-619]),
]:
    assert land.covers(LineString([route[:2],route[2:]]).buffer(.55)), route
    pedestrians.insert(index,route)
print("walkers",len(pedestrians))
# Check all oriented lots before rounding to millimetres.
assert abs(sum(b.area for b in envelopes)-built.area)<.001
assert not built.intersects(meadow)
assert all(not b.intersects(streets) for b in envelopes)
assert all(land.covers(b) for b in envelopes)
assert not any(hare.contains(Point(t)) for t in trees)
assert not any(fort_paving.distance(Point(t)) < 1 for t in fort_trees)
assert not any(built.contains(Point(t)) for t in trees+fort_trees)
assert not wall_blocks.intersects(built) and not wall_blocks.intersects(streets)
assert not built.intersects(walks)
assert all(land.contains(Point(p).buffer(.4)) and not built.intersects(Point(p).buffer(.4))
           for p in columns)
# Liteiny is the fixed iron crossing here. Palace and Trinity traffic
# still used pontoons in 1899. Keep clear of the movable western lift.
# Name the actual wet polylines. Palace Bridge bends at its first pontoon.
for title,path in zip(["Дворцовый мост","Троицкий мост"],crossings,strict=True):
    wet = LineString(path).difference(land)
    street_names.append([title,6.3,list(wet.coords)])
north_links = delta.crossings(land,relief)
timber_spans,timber = delta.deck_geometry(north_links+[center.span(land),admiralty.span(land)],land,crossings)
garden_spans = links.garden_spans(land)
# A timber carriage deck, but with iron railings and no midstream pier.
chain_deck = strip([garden_spans[1][:2],garden_spans[1][2:]],9.6)
piers = []
girders = []
for span in parts(LineString(liteiny).difference(land)):
    for i in range(1,6):
        distance = i*span.length/6
        a,b = span.interpolate(distance), span.interpolate(distance+1)
        piers.append([a.x,a.y,math.atan2(b.x-a.x,b.y-a.y)])
    for a,b in zip(span.coords, list(span.coords)[1:]):
        girders.append([*a,*b])
eastern_land = east.PATCH.union(peski.PATCH).union(parish.PATCH).union(myt.PATCH).union(kir.PATCH)
horizon = [delta.clip_horizon(Polygon(bank),strip) for bank in horizon]
horizon[1] = shifted(horizon[1])
horizon = [ring for bank in horizon for ring in polygons(bank.difference(eastern_land).difference(salny.WATER_APERTURE))]
islet_banks = [["Тучков буян",coords(shifted(delta.buyan))],["Ватный остров",coords(shifted(delta.vatny_shore))],
               ["Петровский остров",coords(petrovsky)],["Выборгская сторона",coords(vyborg)]]
islet_banks.extend(["Питомник у Тучкова буяна", coords(shifted(islet))] for islet in delta.nursery)
estate_shores = [["vasily",coords(spit)],
                 ["petersburg",coords(next(p for p in land.geoms if p.contains(Point(-218,-808-NORTH))))]]
income_house, = [l for l in lots if math.dist(l[:2],north(delta.OBOLENSKY)) < .001]
data=dict(landmark_chart=list(palace_survey.chart(fit_shape).items()),basin_north=-875-NORTH,islet_banks=islet_banks,estate_shores=estate_shores,
          garden_spans=garden_spans,street_names=street_names,basin_west=basin_west,
          core_lots=core_lots,core_courts=core_courts,core_paths=core_paths,matisov_works=center.HALLS,
          alexandrinsky=vo_mid.SHELTER, fire_station=vo_west.FIRE_BUILDINGS,
          peski_church=parish.CHURCH,peski_church_fence=parish.FENCE,
          peski_church_bounds=coords(parish.CHURCH_BOUNDS),peski_church_garden=coords(parish.GARDEN), expansion_destinations=[*admiralty.PINS,*peski.DESTINATIONS,*salny.PINS,*vo_west.PINS,*parish.PINS,*myt.PINS,*kir.PINS], peski_crossings=peski_crossings,
          admiralty_works=admiralty.HALLS, admiralty_gate=admiralty.GATE,
          salny_wings=salny.WINGS, salny_annexes=salny.ANNEXES, salny_portal=salny.PORTAL,
          salny_piers=salny.PIERS, salny_bridge=salny_bridge,
          expanded_walks=expanded_walks,expanded_lights=expanded_lights,
          expansion_areas=[["Матисов остров",coords(center.LAND)],
                           ["Рождественская часть",coords(east.PATCH)],
                           ["Новое Адмиралтейство",coords(admiralty.LAND)],["Пески",coords(peski.PATCH)],
                           [salny.ISLAND,coords(salny.LAND)], ["Смоленское поле",coords(vo_west.FIELD)],
                           [parish.REGION,coords(parish.PATCH)],[myt.REGION,coords(myt.PATCH)],["Кирилловская часть Песков",coords(kir.PATCH)]],
          replaced_island_house=income_house[:2],
          north_links=north_links,vatny_works=vatny_works,trinity=trinity,
          timber_spans=timber_spans,timber_rails=list(lines(rails.intersection(timber))),
          timber_walks=list(polygons(walks.intersection(timber))),timber_streets=list(polygons(streets.intersection(timber.union(chain_deck)))),
          hare=coords(hare),piers=piers,girders=girders,arsenal=arsenal,moat_walks=list(map(north_line,moat_walks+delta.lanes)),fort=north(fort.pose), walls=list(map(north_line,walls)), gates=gates, fort_houses=fort_houses,
          fort_buildings=fort_buildings,fort_lanes=list(map(north_line,fort_lanes)), fort_trees=fort_trees,
          fort_grass=list(polygons(fort_lawns)),fort_paving=list(polygons(fort_paving)),
          kazan=kazan.pose,kaz_parts=kaz_parts,columns=columns,
          widths=[w for w,_ in roads],palaces=palaces,kerbs=list(lines(kerbs.simplify(.025))),stairs=landings_plan,pedestrians=pedestrians,courts=courts,yardstone=list(polygons(unary_union(paving))),lawns=list(polygons(unary_union(greens))),trees=trees,bridge=bridge,gardens=list(polygons(gardens)),horizon=horizon,avenue=list(polygons(avenue)),trunk=list(polygons(trunk.difference(cut))),quays=list(polygons(quays)),lights=[(p.x,p.y) for p in lights],walks=list(polygons(walks.difference(timber))),land=list(polygons(land)),streets=list(polygons(streets.difference(cut).difference(timber.union(chain_deck)))),plazas=list(polygons(unary_union(plazas).intersection(land))),
          banks=list(lines(banks)),rails=list(lines(rails.difference(timber))),lots=lots,rays=rays,
          paths=[l for w,l in roads],area=land.area)
print('area',land.area,'lots',len(lots),'decks',decks.area,'roads',len(roads))

# The secondary file retains string addresses and OSM identifiers.

source = read_lots()
sites = compile_sites(source, land, streets, walks, built.difference(outline(income_house)), income_house)
frontages = nevsky_frontages(source, lots+courts)
Path(__file__).with_name('addresses.json').write_text(json.dumps(
    dict(sites=sites,nevsky=frontages,peski=east_sites),ensure_ascii=False,separators=(',',':')))
Path(__file__).with_name('plan.json').write_text(json.dumps({k:rounded(v) for k,v in data.items()},separators=(',',':')))
