"""Audit the rounded game files against a PBF or the bundled ODbL extract."""
import argparse
import csv
import json
from pathlib import Path

import shapely as g
import kirillovskaya as east

ROOT = Path(__file__).parent


def read_pbf(path):
    import osmium
    factory = osmium.geom.WKBFactory()
    raw = {}
    def nearby(node):
        return 30.372 < node.lon < 30.39 and 59.929 < node.lat < 59.94

    for obj in osmium.FileProcessor(str(path)).with_areas():
        if obj.is_way() and obj.tags.get("name") and obj.tags.get("highway") and nearby(obj.nodes[0]):
            raw["r"+str(obj.id)] = [obj.tags["name"], [[n.lon,n.lat] for n in obj.nodes]]
        if obj.is_area() and "building" in obj.tags and nearby(next(iter(obj.outer_rings()))[0]):
            ref = ("w" if obj.from_way() else "a")+str(obj.orig_id())
            shape = g.from_wkb(factory.create_multipolygon(obj))
            raw[ref] = [dict(obj.tags),shape.__geo_interface__]
    return east.extract(raw)


def pairs(raw):
    return list(zip(raw[::2],raw[1::2]))


def audit(source):
    plan = json.loads((ROOT/"plan.json").read_text())
    houses = json.loads((ROOT/"addresses.json").read_text())["peski"]
    rows, errors, lengths = [], [], []
    for (name,ref),(_,ids) in zip(east.axes(source),east.AXES,strict=True):
        candidates = [g.LineString(p) for p in plan["paths"]]
        line = min(candidates,key=ref.hausdorff_distance)
        assert any(n==name and g.LineString(path).equals(line)
                   for n,_,path,*_ in plan["street_names"]),name
        deviation = 100*g.hausdorff_distance(ref,line,densify=.05)/ref.length
        length = 100*abs(line.length-ref.length)/ref.length
        assert max(deviation,length)<3, (name,deviation,length)
        errors.append(deviation)
        lengths.append(length)
        rows.append([name,",".join(map(str,ids)),round(deviation,4),round(length,4),"—","—"])
    print(f"{len(errors)} sections, max Hausdorff/length {max(errors):.4f}%, length error {max(lengths):.4f}%")
    refs = {k:(tags,p) for k,tags,p in east.shapes(source)}
    assert len(houses)>=99 and houses.keys()<=refs.keys()
    areas = []
    actual = []
    def layer(key):
        return g.union_all([g.Polygon(p).buffer(0) for p in plan[key]])
    land = layer("land")
    traffic = layer("streets").union(layer("walks"))
    props = g.MultiPoint(plan["expanded_lights"]+plan["trees"])
    for key,(tags,ref) in sorted(refs.items()):
        info = houses.get(key)
        address = " ".join(tags.get(n,"") for n in ("addr:street","addr:housenumber")).strip()
        levels = tags.get("building:levels","—")
        if not info:
            rows.append([address,key,"нет в импорте","—",levels,"—"])
            continue
        if levels.isdigit():
            assert int(levels)==info["levels"],key
        rings = list(map(pairs,info["walls"]))
        p = g.Polygon(rings[0],rings[1:])
        assert p.is_valid and len(p.interiors)==len(ref.interiors), key
        assert land.covers(p) and traffic.disjoint(p) and props.distance(p)>.35,key
        pts = pairs(info["roof"])
        tiles = g.union_all([g.Polygon(pts[i:i+3]) for i in range(0,len(pts),3)])
        assert tiles.symmetric_difference(p).area<.001,key
        delta = 100*ref.symmetric_difference(p).area/ref.area
        assert delta<3,(key,delta)
        areas.append(delta)
        actual.append(p)
        rows.append([address,key,round(delta,4),"—",levels,info["levels"]])
    assert sum(p.area for p in actual)-g.union_all(actual).area<.001
    print(f"{len(areas)}/{len(refs)} footprints, maximum symmetric difference {max(areas):.4f}%")
    return rows


if __name__=="__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("pbf",type=Path,nargs="?")
    parser.add_argument("--report",type=Path)
    args = parser.parse_args()
    source = read_pbf(args.pbf) if args.pbf else east.SOURCE
    rows = audit(source)
    if args.report:
        with args.report.open("w",encoding="utf-8",newline="") as stream:
            writer = csv.writer(stream,delimiter="\t",lineterminator="\n")
            writer.writerow(["Улица или адрес","OSM","Геометрия, %","Длина, %","Этажи OSM","Этажи игры"])
            writer.writerows(rows)
