"""Offline Shapely 2.x checks of the *shipped*, rounded geometry."""
import json
import math
from pathlib import Path
from shapely import get_parts
from shapely.geometry import Polygon, Point, LineString
from shapely.ops import unary_union
from historic_sites import outline
from northern_islands import OBOLENSKY_ID
from street_links import GOSTINY, MARKET, STALL_Z
from peski_extension import ACCESS, EDGE_DOOR, audit as audit_peski
from parish_extension import audit as audit_parish

root = Path(__file__).parent
plan = json.loads((root / "plan.json").read_text())


def surface(key):
    return unary_union([Polygon(ring).buffer(0) for ring in plan[key]])


# The raised movable span is intentionally absent from the ground mesh.
land = surface("land")
walks = surface("walks").union(surface("timber_walks"))
streets = surface("streets").union(surface("timber_streets")).union(LineString(plan["bridge"]).buffer(11, cap_style=2))
street_sheet = streets.buffer(.003)
street_sheet_wide = streets.buffer(.01)
paths = [LineString(line) for line in plan["paths"]]
assert len(paths) == len(plan["widths"])
houses = plan["lots"] + plan["courts"]

# Additional principal masonry envelopes authored in Godot (x,z,w,d,yaw).
# Auxiliary decoration, stairs and overhanging cornices are not plot boundaries.
gostiny = (*GOSTINY,-math.atan(3/13))
station = (166,-360,28,13,0)
fixed = [
    (-273,-610,3.5,3.5,0), (-273,-587,3.5,3.5,0),  # Rostral columns
    (-125,-584,102,25,0), (-59,-605,20,19,0), (-208,-513,44,9,0),
    (-270,-405,39,42,0), (-289,-597,27,17,math.pi/2),
    gostiny, station,
]
replaced, = [lot for lot in plan["lots"] if lot[:2] == plan["replaced_island_house"]]
fixed.extend(plan['matisov_works'])
fixed.extend(plan['admiralty_works'])
for key in ('salny_wings','salny_annexes','salny_piers'):
    fixed.extend(plan[key])
fixed.extend(plan['alexandrinsky'])
fixed.extend(plan['fire_station'])
plots = [outline(lot) for lot in [house for house in houses if house != replaced] + plan["palaces"] + plan["fort_houses"]
         + plan["arsenal"] + plan["kaz_parts"] + plan["vatny_works"] + plan["trinity"] + fixed]
plots.append(Polygon(plan['peski_church_bounds']))
occupied = unary_union(plots)
# Allow only sub-centimetre discrepancies where rounded parts of one building meet.
assert abs(sum(p.area for p in plots) - occupied.area) < .02
for i, p in enumerate(plots):
    assert land.covers(p), ("wet plot",i)
    assert p.disjoint(streets) and p.disjoint(walks), ("encroachment",i)
for x,z in plan["trees"] + plan["fort_trees"]:
    assert occupied.disjoint(Point(x,z)), ("tree inside structure",x,z)

for lot in houses:
    assert lot[5] > 0 and lot[5] == int(lot[5]), ("invalid storeys", lot)
for court in plan["courts"]:
    assert min(court[2:4]) > 2*4.1 + 3.2, ("no open yard", court)
    assert all(f > 0 and f == int(f) for f in court[8:10]), court

# Check the actual fitted ranges *inside* the reserved fort lots. Opposite
# eaves must form non-crossing wings. The gate must span a paved route.
fort_lots = plan["fort_houses"]
assert [lot[5] for lot in fort_lots[4:8]] == [1,2,1,1]
ramparts = unary_union([LineString(w).buffer(1.7) for w in plan["walls"]])
for lot in fort_lots:
    assert outline(lot).disjoint(ramparts), ("rampart overlap", lot)
paving = surface("fort_paving").buffer(.002)
assert paving.geom_type == "Polygon", "disconnected courtyard paving"
assert [row[0] for row in plan["fort_buildings"]] == [4,5,6]
for index,osm_id,title,outer,inner,gate in plan["fort_buildings"]:
    shell = Polygon(outer,[inner] if inner else [])
    assert shell.is_valid and shell.exterior.is_ccw, title
    assert outline(fort_lots[index]).buffer(.01).covers(shell), title
    if not inner:
        assert gate == -1 and index == 4
        continue
    assert len(outer) == len(inner) and 0 <= gate < len(inner)
    yard = Polygon(inner)
    assert yard.exterior.is_ccw and paving.covers(yard), title
    wings = [Polygon([outer[i-1],outer[i],inner[i],inner[i-1]]) for i in range(len(outer))]
    assert all(w.is_valid and w.area>0 for w in wings), title
    assert abs(sum(w.area for w in wings)-shell.area) < .001, title
    nxt = (gate+1)%len(outer)
    front = LineString([outer[gate],outer[nxt]])
    back = LineString([inner[gate],inner[nxt]])
    center = front.interpolate(.5, normalized=True)
    offset = back.project(center)
    assert 1.6 < offset < back.length-1.6, title
    passage = LineString([center,back.interpolate(offset)])
    assert passage.length > 1.8 and paving.covers(passage.buffer(1.6, cap_style=2)), title

# For every ordinary entrance/arch, cast outwards along local +Z, rather
# than using the nearest street (which may be behind a corner building).
fronts = [0]*len(paths)
quay_count = 0
promenade = LineString([(-525,-711),(-404,-686),(-335,-661),(-300,-644),(-276,-634),(-263,-630)])
assert walks.union(streets).buffer(.003).covers(promenade)
assert all(promenade.intersects(paths[i]) for i in [43,67])
for i, (x,z,w,d,yaw,*_) in enumerate(houses):
    bays = max(2,math.floor(w/2.85+.5))
    u = 0 if i >= len(plan["lots"]) or bays%2 else w/(2*bays)
    def outward(r):
        return (x+u*math.cos(yaw)+(d/2+r)*math.sin(yaw),
                z-u*math.sin(yaw)+(d/2+r)*math.cos(yaw))
    approach = LineString([outward(.04),outward(2)])
    assert approach.disjoint(occupied), ("blocked front", i, x, z)
    ray = LineString([outward(.04),outward(5.5)])
    if not ray.intersects(streets):
        # The former quay door at the R1/R2 seam retains a continuous
        # footway to the street, without moving the house or its entrance.
        if ray.intersects(promenade) and not ray.intersects(land.boundary):
            assert ray.intersection(walks).length > 2
            assert land.covers(ray) and ray.disjoint(occupied), ("blocked promenade", i)
            quay_count += 1
            continue
        if (x,z) == EDGE_DOOR:
            assert ACCESS.difference(walks.buffer(.002).union(streets.buffer(.002))).area < .001
            assert ray.intersection(walks).length > ray.length-.15
        else:
            assert ray.intersects(land.boundary), ("no public frontage", i, x, z)
            quay_count += 1
            continue
    # Compare distance to road edges, not centerlines of unequal widths.
    front = Point(outward(.04))
    best = min(range(len(paths)),key=lambda j: front.distance(paths[j])-plan["widths"][j]/2)
    fronts[best] += 1

print(f"{len(plots)} envelopes, {sum(fronts)} street and {quay_count} quay frontages")
assert len(houses) == sum(fronts)+quay_count
for i, path in enumerate(paths):
    assert path.distance(occupied) >= 1.65, ("lane obstruction",i)
    assert path.difference(street_sheet_wide).length < .02, ("broken deck",i)
    print(f"{i:02} | {path.length:.1f} | {path.difference(land).length:.1f} | {fronts[i]}")

# Surveyed buildings use polygon walls with courtyards, independent of the
# rectangular lots. Check the same rounded coordinates used for collision.
from modern_sites import read_lots

source = read_lots()
records = json.loads((root / "addresses.json").read_text())
for key, site in records['sites'].items():
    assert source[key][2] == site['address']
    rings = [list(zip(raw[::2],raw[1::2])) for raw in site['walls']]
    footprint = Polygon(rings[0],rings[1:])
    assert footprint.is_valid and land.covers(footprint), key
    assert footprint.disjoint(streets.union(walks)), key
    assert footprint.disjoint(occupied), key
    if key == OBOLENSKY_ID:
        assert outline(replaced).covers(footprint) and site["levels"] == 4
    assert all(footprint.distance(Point(pt))>.2 for pt in plan['trees']+plan['lights']+plan['expanded_lights']), key
    if site.get("hipped"):
        hip = site["hipped"]
        tiled = unary_union([Polygon([(hip[j],hip[j+2]) for j in range(i,i+9,3)])
                            for i in range(0,len(hip),9)])
        assert abs(tiled.symmetric_difference(footprint).area) < .014, ("uncovered roof",key)
    raw = site['roof']
    roof = unary_union([Polygon(list(zip(raw[i:i+6:2],raw[i+1:i+6:2]))) for i in range(0,len(raw),6)])
    assert roof.symmetric_difference(footprint).area < .01, key
    occupied = occupied.union(footprint)

# East Peski has common party walls. Shared edges are legitimate, shared
# floor area is not. Include the rounded shells in all further clearance tests.
east_blocks = []
for key, site in records['peski'].items():
    rings = [list(zip(raw[::2],raw[1::2])) for raw in site['walls']]
    footprint = Polygon(rings[0],rings[1:])
    assert footprint.is_valid and land.covers(footprint), key
    assert footprint.disjoint(streets) and footprint.disjoint(walks), key
    assert occupied.disjoint(footprint), key
    east_blocks.append(footprint)
east_union = unary_union(east_blocks)
assert abs(east_union.area-sum(p.area for p in east_blocks))<.001
occupied = occupied.union(east_union)
print(f"{len(east_blocks)} East Peski footprints clear of old plots and traffic")

for key, site in records['nevsky'].items():
    assert site['address'] == source[key][2], key
    x,z = site['center']
    number = int(site['address'].split()[-1].split('/')[0])
    assert (z > -487+(x+208)*3/13) == (number%2 == 1), key
    assert any(Point(lot[:2]).distance(Point(x,z))<.002 and lot[5]==site['levels'] for lot in houses)

# A single scale cannot fit these blocks. Preserve the order and side
# of each frontage instead. In the bundled OSM survey, use the line
# parallel to Nos 5 -> 41 through the midpoint of the opposite Duma /
# Engelhardt frontages. Avoid the modern station annex as a bearing.
# The campaign has its own rotated centreline from the rays.
def osm_center(key):
    rings = [list(zip(raw[::2], raw[1::2])) for raw in source[key][5]]
    return Polygon(rings[0], rings[1:]).centroid.coords[0]


def coordinates(point, origin, direction):
    dx,dz = direction
    x,z = point[0]-origin[0], point[1]-origin[1]
    return (x*dx+z*dz, z*dx-x*dz)


def vector(a, b):
    return b[0]-a[0], b[1]-a[1]


def street_order(points, origin, direction):
    chain = [coordinates(p,origin,direction) for p in points]
    assert all(a[0]<b[0] for a,b in zip(chain,chain[1:])), chain
    return [side>0 for _,side in chain]


reference = tuple((a+b)*.5 for a,b in zip(osm_center("16774540"),osm_center("7034614")))
bearing = vector(osm_center("1027334"),osm_center("1588865"))
start,corner = plan["rays"][0][:2]
sites = {k:v["center"] for layer in records.values() for k,v in layer.items()}
sites.update({"1147588":gostiny[:2], "2404499":station[:2]})
assert source["1147588"][2] == "Невский проспект 35"
assert source["2404499"][2] == "Невский проспект 85 литА"
chains = [
    ["1027334","419768","1028087","1268114","16774540","1147588","3798383","1588865","2404499"],
    ["102305449","7034614","2873195","60203061","16655507"],
]
for group, ids in enumerate(chains):
    reference_side = street_order(map(osm_center,ids), reference, bearing)
    game_side = street_order([sites[key] for key in ids], start, vector(start,corner))
    assert reference_side == game_side == [group==0]*len(ids), ids
print(f"{sum(map(len,chains))} Nevsky landmarks in street order and on the correct side (OSM)")

# Measure exposed water independently of bridge meshes. Avoid false
# positives from narrow cuts between separate polygons at rounded seams.
def wet_span(index):
    spans = [part for part in get_parts(paths[index].difference(land)) if part.length>.01]
    assert len(spans)==1, ("interrupted river crossing", index)
    return spans[0].length


assert min(wet_span(66),wet_span(68)) > 105
assert 70 < min(wet_span(43),wet_span(67)) <= max(wet_span(43),wet_span(67)) < 90
assert wet_span(33)>70 and wet_span(65)>35 and wet_span(44)>36
assert land.bounds[1] > plan["basin_north"]
for x in (-200,-180,-160,-140,-120,-100):
    reach = LineString([(x,-740),(x,-580)]).difference(land)
    assert max(g.length for g in get_parts(reach)) > 80, ("fortress narrows",x)

# The Moika continues under Blue Bridge, with a deck but no land fill.
assert not land.contains(Point(-269,-333)) and streets.contains(Point(-269,-333))
for lane in plan["moat_walks"]:
    assert walks.buffer(.001).covers(LineString(lane).buffer(.85, cap_style=2)), lane
print(f"{len(records['sites'])} surveyed footprints and {len(records['nevsky'])} Nevsky frontages")

# Round-trip topology of the northern delta: do not infer dry land from
# the road polygons. Each industrial island has its own encircling water.
from northern_islands import quay_sites, rounds
from river_scale import north_line, NORTH

dry = [piece for piece in land.buffer(.002).geoms if piece.area > 1]
anchors = [(-289,-597),(-159,-721-NORTH),(-151,-789-NORTH),(-218,-808-NORTH)]
anchors.extend(Polygon(ring).representative_point().coords[0]
               for _,ring in plan["islet_banks"])
island_ids = []
for pt in anchors:
    island, = [i for i,piece in enumerate(dry) if piece.contains(Point(pt))]
    island_ids.append(island)
assert len(island_ids) == len(set(island_ids)), island_ids
for key,*_ in quay_sites:
    assert key in records["sites"], key
assert len(records["sites"]["165182"]["walls"]) == 6  # five Academy courtyards
assert len(plan["piers"]) == 5  # six spans of the metal Liteiny bridge

for name,x0,z0,x1,z1,width in plan["north_links"]:
    span = LineString([(x0,z0),(x1,z1)])
    assert span.intersection(land).length < .01, ("filled channel",name)
    assert all(land.boundary.distance(Point(pt)) < .002 for pt in span.coords), name
    sheet = streets if width > 5 else walks
    assert sheet.buffer(.002).covers(span.buffer(1.25,cap_style=2)), name

barriers = unary_union([LineString(ring) for key in ["banks","rails","timber_rails"]
                        for ring in plan[key]])
# A car must be able to get to each axis from Nevsky or the original
# campaign abutment (the southern bridge is built separately in Godot).
# Erode first so a point contact or a narrow sliver cannot count as a road.
usable = [part for part in get_parts(streets.buffer(-1.25))
          if part.intersects(paths[0]) or part.intersects(paths[25])]
over_water = 0
for index,path in enumerate(paths):
    assert path.distance(barriers)>1.5, ("quay/rail obstruction",index)
    assert any(piece.intersects(path) for piece in usable), ("isolated road",index)
    span = path.difference(land)
    if span.length>.01:
        over_water += 1
        assert street_sheet.covers(span.buffer(1.25,cap_style=2)), ("narrow deck",index)
print(f"{len(paths)} connected axes, including {over_water} over water")
for a,b in map(north_line, rounds):
    lane = LineString([a,b])
    assert lane.distance(barriers) > .85 and lane.distance(occupied) > .85
    assert any(all(abs(u-v)<.001 for u,v in zip(row,(*a,*b)))
               for row in plan["pedestrians"]), (a,b)
print(f"{len(anchors)} distinct northern banks, {len(plan['north_links'])} links, "
      f"{len(rounds)} open island itineraries")

# Recheck relative ordering against named OSM controls. The input survey
# uses the rotated metre grid; only relative positions, not absolute scale,
# are carried across to the compressed campaign map.


def control(key, address):
    row = source[key]
    assert row[2] == address, (key, row[2])
    raw = row[5][0]
    c = Polygon(list(zip(raw[::2],raw[1::2]))).centroid
    ca, sa = math.cos(.679), math.sin(.679)
    return Point(c.x*ca+c.y*sa, -c.x*sa+c.y*ca)


castle = control("238571", "Садовая улица 2")
axis = [control(key, "Садовая улица "+number) for key,number in
        [("1502558","12"),("66519271","22"),("66519293","26"),("66696073","29")]]
assert all(a.x > b.x and a.y < b.y for a,b in zip([castle]+axis,axis))
assert (control("1147588","Невский проспект 35").x < axis[1].x
        < control("3798383","Невский проспект 39").x)
assert (control("60203061","Невский проспект 48").x < axis[0].x
        < control("16655507","Невский проспект 56").x)
assert (control("96827444","улица Пестеля 2А").x >
        control("97257516","улица Пестеля 1/12").x > castle.x)
for prefix, group in [("Кадетская", [("14768756","3"),("28691306","5"),("28691441","9")]),
                      ("1-я", [("1257272","4"),("84046088","6"),("84046012","8")])]:
    side = [control(key,prefix+" линия В.О. "+number) for key,number in group]
    assert side[0].y > side[1].y > side[2].y, prefix

named = {row[0]:LineString(row[2]) for row in plan["street_names"]}
# A street can have multiple sections (e.g. Sixth on both sides of the
# church). A last-value dictionary alone silently drops earlier sections.
for title,_,points,*_ in plan["street_names"]:
    line = LineString(points)
    assert street_sheet.covers(line) and line.distance(barriers) > 3, title
for title in ["Дворцовый мост","Троицкий мост","Верхний Лебяжий мост"]:
    axis = named[title]
    assert axis.intersection(land).length < .003, ("dry span",title)
    assert all(land.boundary.distance(Point(pt)) < .002 for pt in
               [axis.coords[0],axis.coords[-1]]), ("missed landing",title)
    assert street_sheet.covers(axis.buffer(3.5,cap_style=2)), title
sad = named["Садовая улица"]
cadet = named["1-я линия В.О."]
assert land.covers(sad) and land.covers(cadet) and land.covers(MARKET)
assert surface("plazas").buffer(.002).covers(MARKET)
assert sad.intersects(MARKET) and sad.distance(paths[16]) < .01
assert sad.intersects(paths[0]) and sad.distance(Point(GOSTINY[:2])) > 17
assert sad.buffer(2.6,cap_style=2).within(streets)
assert cadet.intersects(paths[35]) and cadet.intersects(paths[36]) and cadet.distance(paths[67]) < .002
for z in STALL_Z:
    roof = outline([-59.6,z,5.8,3.2,0])
    assert land.covers(roof) and roof.disjoint(occupied.union(walks).union(streets))
assert len(plan["garden_spans"]) == 2
for span in plan["garden_spans"]:
    axis = LineString([span[:2],span[2:]])
    assert axis.intersection(land).length < .002
    assert all(land.boundary.distance(Point(p)) < .002 for p in axis.coords)
    assert axis.buffer(4.4,cap_style=2).within(streets.union(walks).buffer(.002))
    assert axis.distance(barriers) > 4.7
assert paths[76].distance(streets.boundary) > 3
assert not streets.union(walks).union(land).covers(Point(76,-559))
assert surface("timber_streets").contains(Point(67.78,-583.22))
assert all(Point(p).distance(barriers) > .4 for p in plan["lights"])
from mytninskaya import AXES, WALKS as myt_walks, LAMPS as myt_lamps
for title,width,points in AXES:
    line = LineString(points)
    matches = [i for i,path in enumerate(paths) if line.hausdorff_distance(path)<.002]
    assert len(matches)==1 and plan["widths"][matches[0]]==width, title
    assert any(name==title and LineString(pts).hausdorff_distance(line)<.002
               for name,_,pts,*_ in plan["street_names"]), title
    assert land.covers(line) and street_sheet.covers(line.buffer(2.4,cap_style=2)), title
for x,z,u,v in myt_walks:
    assert walks.covers(LineString([(x,z),(u,v)]))
    assert [round(n,3) for n in (x,z,u,v)] in plan["expanded_walks"]
for pole in myt_lamps:
    assert walks.covers(Point(pole)) and [round(n,3) for n in pole] in plan["expanded_lights"]
print(f"{len(named)} named axes, two garden crossings, dry Sadovaya and paired V.O. lines")


# No hidden sidewalk, quay or gas post interruption on a new resident path.
from center_extension import audit as audit_center
from mainland_extension import audit as audit_mainland
from audit_island_mid import audit as audit_island_mid

audit_center(plan,land,streets,walks,occupied,barriers)
crossing = surface("peski_crossings")
assert crossing.area > 8 and streets.buffer(.002).covers(crossing)
assert not crossing.intersects(occupied) and land.covers(crossing)
audit_mainland(plan,land,streets,walks,control,crossing)
audit_peski(plan,land,streets,walks,control)
audit_parish(plan,land,streets,walks,barriers,control)
audit_island_mid(plan,land,streets,walks,occupied,barriers)
from audit_island_west import audit as audit_west
audit_west(plan,land,streets,walks,occupied,barriers)
lamps = [Point(p) for p in plan["expanded_lights"]]
for pole in lamps:
    assert land.contains(pole) and pole.distance(streets) > .6, ("wet or driving lane",pole)
    assert pole.distance(barriers) > .4 and pole.distance(occupied) > .4, ("blocked lamp",pole)
for x,z,u,v in plan["expanded_walks"]:
    line = LineString([(x,z),(u,v)])
    assert land.covers(line), ("wet route",line)
    assert min(line.distance(obstacle) for obstacle in [barriers,occupied,*lamps]) > .45, line
assert plan["basin_west"] <= land.bounds[0], "Land extends off the atlas"
print(f"{len(lamps)} additional dry lights, {len(plan['expanded_walks'])} clear routes")

from novo_admiralty import audit as audit_admiralty
audit_admiralty(plan, land, streets, walks, occupied, barriers)
print("New Admiralty: separate dry island, original river belt, bridge, works and pedestrian clearances")

from salny_buyan import audit as audit_salny
audit_salny(plan,land,streets,walks,occupied,barriers,surface("horizon"))
print("Salny Buyan: separate historical loading island, cast-iron crossing and three open portals")
