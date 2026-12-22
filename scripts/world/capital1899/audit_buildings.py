"""Recheck the shipped 1899 plots against a local OSM extract (osmium, Shapely 2)."""
import argparse
import csv
import json
import math
from pathlib import Path

import osmium
import palace_survey as palace
from shapely import union_all
from shapely import Polygon, from_wkb, oriented_envelope
from shapely.affinity import rotate, scale, translate

from modern_sites import SITES, OBOLENSKY_ID, fit_shape, quay_plots

ROOT = Path(__file__).parent


class Buildings(osmium.SimpleHandler):
    def __init__(self, keys):
        super().__init__()
        self.keys = keys
        self.factory = osmium.geom.WKBFactory()
        self.found = {}

    def area(self, area):
        key = str(area.orig_id())
        if key not in self.keys or "building" not in area.tags:
            return
        assert key not in self.found, ("Ambiguous way/relation",key)
        shape = from_wkb(self.factory.create_multipolygon(area))
        assert shape.is_valid and len(shape.geoms)==1, key
        # Same local east/south axes and rotation as the embedded survey.
        # Absolute position is irrelevant after fitting to a compressed lot.
        metric = rotate(scale(shape.geoms[0],55750,-111400),.679,use_radians=True)
        ref = ("way/" if area.from_way() else "relation/")+key
        self.found[key] = (ref,area.tags.get("building:levels","—"),metric)


def fort_shape(raw,lot):
    # The fort has its own compressed grid. Match the longest axis to
    # local X, then fit the OSM polygon into the game's reserved plot.
    box = list(oriented_envelope(raw).exterior.coords)
    a,b = max(zip(box,box[1:]),key=lambda edge:math.dist(*edge))
    yaw = math.atan2(b[1]-a[1],b[0]-a[0])
    aligned = rotate(raw,math.pi/2 - (yaw+math.pi/2)%math.pi,use_radians=True)
    x,z,w,d,angle,_ = lot
    x0,z0,x1,z1 = aligned.bounds
    fitted = scale(aligned,w/(x1-x0),d/(z1-z0))
    return translate(rotate(fitted,-angle,use_radians=True),x-(x0+x1)/2,z-(z0+z1)/2)


def difference(source,actual):
    assert source.is_valid and actual.is_valid
    return round(100*source.symmetric_difference(actual).area/source.area,2)


def rows(plan,book,buildings):
    plots = {k:(bounds,0.) for k,_,bounds,*_ in SITES}
    plots.update({k:(bounds,yaw) for k,_,bounds,_,_,yaw in quay_plots()})
    x,z,w,d,yaw,_ = next(l for l in plan["lots"] if l[:2]==plan["replaced_island_house"])
    plots[OBOLENSKY_ID] = ((x-w/2+.24,z-d/2+.28,x+w/2-.24,z+d/2-.28),-yaw)
    for k,item in book["sites"].items():
        ref,levels,raw = buildings[k]
        source = fit_shape(raw,k,*plots[k])
        rings = [list(zip(r[::2],r[1::2])) for r in item["walls"]]
        actual = Polygon(rings[0],rings[1:])
        assert len(source.interiors)==len(actual.interiors), ("lost court",k)
        mismatch = difference(source,actual)
        assert mismatch<2.1, ("check updated OSM geometry",k,mismatch)
        if k in palace.SOURCE:
            assert mismatch < .15, ("old centre", k, mismatch)
        yield [ref,item["title"],levels,item["levels"],len(raw.interiors),
               len(actual.interiors),mismatch,"остров" if "quay_yaw" in item else "центр"]
    charts = dict(plan["landmark_chart"])
    assert charts.keys()==palace.ATLAS.keys()
    for k,bounds in palace.ATLAS.items():
        ref,levels,raw = buildings[k]
        source = fit_shape(raw,k,bounds,0)
        tiles = [Polygon(tri) for tri in charts[k]]
        actual = union_all(tiles)
        assert abs(sum(t.area for t in tiles)-actual.area)<.001
        assert len(source.interiors)==len(actual.interiors)
        delta = difference(source,actual)
        assert delta<.05,(k,delta)
        title = {"69424":"Зимний дворец","3229838":"Исаакиевский собор"}[k]
        yield [ref,title,levels,"—",len(source.interiors),len(actual.interiors),delta,"только атлас"]
    for k,item in book["nevsky"].items():
        ref,levels,raw = buildings[k]
        yard = any(all(abs(a-b)<.002 for a,b in zip(lot,item["center"])) for lot in plan["courts"])
        yield [ref,item["title"],levels,item["levels"],len(raw.interiors),int(yard),"—","фасад"]
    for i,k,title,outer,inner,_ in plan["fort_buildings"]:
        ref,levels,raw = buildings[str(k)]
        lot = plan["fort_houses"][i]
        assert ref.startswith("relation/") and Polygon(outer).is_valid
        # The Commandant's yard is roofed in contemporary OSM.
        exterior_only = k==227970
        if not exterior_only:
            assert len(raw.interiors)==int(bool(inner)) and int(levels)==lot[5]
        actual = Polygon(outer,[inner] if inner and not exterior_only else [])
        delta = difference(fort_shape(raw,lot),actual)
        assert delta < 3, ("check fort geometry",k,delta)
        yield [ref,title,levels,lot[5],len(raw.interiors),int(bool(inner)),delta,
               "крепость, внешний контур" if exterior_only else "крепость"]
    ref,levels,raw = buildings["30325184"]
    assert levels=="1" and plan["fort_houses"][7][5]==1
    yield [ref,"Артиллерийский цейхгауз",levels,1,len(raw.interiors),0,"—","крепость"]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("pbf")
    parser.add_argument("--report",type=Path)
    args = parser.parse_args()
    plan = json.loads((ROOT/"plan.json").read_text())
    book = json.loads((ROOT/"addresses.json").read_text())
    keys = set(book["sites"]) | set(book["nevsky"]) | {"30325184"}
    keys.update(palace.ATLAS)
    keys.update(str(row[1]) for row in plan["fort_buildings"])
    reader = Buildings(keys)
    reader.apply_file(args.pbf,locations=True)
    assert not keys-reader.found.keys(), ("missing OSM buildings",keys-reader.found.keys())
    data = list(rows(plan,book,reader.found))
    if args.report:
        with args.report.open("w",encoding="utf-8",newline="") as stream:
            out = csv.writer(stream,delimiter="\t",lineterminator="\n")
            out.writerow(["OSM","Здание","Этажи OSM","Этажи игры","Дворы OSM",
                          "Дворы игры","Расхождение после вписывания, %","Тип сверки"])
            out.writerows(data)
    print(f"{len(data)} OSM IDs, {len(book['sites'])} polygons, "
          f"3 fitted fort buildings, max difference {max(r[6] for r in data if r[6]!='—')}%")


if __name__=="__main__":
    main()
