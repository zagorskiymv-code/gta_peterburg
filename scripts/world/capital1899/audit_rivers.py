"""Measure bank-to-bank spans along bridge axes from an offline OSM PBF."""
import argparse
import csv
import json
from pathlib import Path

import osmium
from shapely import LineString, Point, Polygon, get_parts, union_all
from shapely.affinity import scale

# Historical watercourse, crossing, modern OSM bridge way, plan axis, wet piece
# in travel order. Two Zhdanovka bridges are different historical sites.
SECTIONS = [
    ("Нева","Троицкий",142545019,66,0),
    ("Нева","Литейный",305097475,68,0),
    ("Большая Нева","Дворцовый",362796524,65,0),
    ("Большая Нева","Николаевский",117802271,33,0),
    ("Малая Нева","Биржевой",362785969,43,0),
    ("Малая Нева","Тучков",305504281,67,0),
    ("Большая Невка","Сампсониевский",333119586,44,0),
    ("Кронверкский пролив","Иоанновский",373635641,52,0),
    ("Ждановка","1-й Ждановский (ориентир 4-й)",265080324,70,0),
    ("Мойка","Синий",244007983,61,0),
    ("Фонтанка","Аничков",372394912,0,2),
    ("Фонтанка","Прачечный",548349392,14,2),
    ("Фонтанка","Симеоновский",375582775,16,1),
    ("Екатерининский канал","Казанский",243947044,0,1),
    ("Лебяжья канавка","Верхний Лебяжий",548349395,14,1),
    ("Зимняя канавка","Эрмитажный",548349399,14,0),
    ("Пряжка","Банный",378016234,78,0),
    ("Ново-Адмиралтейский канал","Адмиралтейский",377875037,96,0),
]


class Water(osmium.SimpleHandler):
    def __init__(self):
        super().__init__()
        self.outer = set()

    def relation(self, rel):
        if rel.tags.get("natural") == "water" or rel.tags.get("waterway") == "riverbank":
            self.outer.update(m.ref for m in rel.members if m.type=="w" and m.role=="outer")


class Lines(osmium.SimpleHandler):
    def __init__(self,outer):
        super().__init__()
        self.outer = outer
        self.ids = {r[2] for r in SECTIONS}
        self.roads = {}
        self.banks = []

    def way(self, way):
        bridge = way.id in self.ids
        if not bridge and way.id not in self.outer and way.tags.get("natural")!="water":
            return
        if len(way.nodes)<2 or not all(n.location.valid() for n in way.nodes):
            return
        line = LineString([(n.lon,n.lat) for n in way.nodes])
        if bridge:
            assert way.tags.get("bridge") not in (None,"no"),way.id
            self.roads[way.id] = line
        else:
            self.banks.append(line)

    def span(self,key):
        road = self.roads[key]
        a,b = road.coords[0],road.coords[-1]
        # The first half of the Ioannovsky alignment lies on the shore.
        m = road.interpolate(.75 if key==373635641 else .5, normalized=True)
        axis = LineString([(m.x+k*(b[0]-a[0]),m.y+k*(b[1]-a[1])) for k in (-30,30)])
        t = axis.project(m)
        points = [axis.project(pt) for bank in self.banks if axis.intersects(bank)
                  for pt in get_parts(axis.intersection(bank)) if isinstance(pt,Point)]
        left,right = max(d for d in points if d<t),min(d for d in points if d>t)
        span = LineString([axis.interpolate(left),axis.interpolate(right)])
        return scale(span,55800,111400).length


def measure(plan,lines):
    land = union_all([Polygon(r).buffer(0) for r in plan["land"]])
    for name,title,key,index,part in SECTIONS:
        axis = LineString(plan["paths"][index])
        spans = list(get_parts(axis.difference(land)))
        span = spans[part]
        assert span.length>1 and all(land.boundary.distance(Point(p))<.003
            for p in (span.coords[0],span.coords[-1])),title
        yield [name,title,key,round(lines.span(key),1),round(span.length,1)]


if __name__=="__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("pbf")
    parser.add_argument("--report",type=Path)
    args = parser.parse_args()
    water = Water()
    water.apply_file(args.pbf)
    lines = Lines(water.outer)
    lines.apply_file(args.pbf,locations=True)
    plan = json.loads(Path(__file__).with_name("plan.json").read_text())
    rows = list(measure(plan,lines))
    for row in rows:
        print(*row)
    if args.report:
        with args.report.open("w",encoding="utf-8",newline="") as output:
            writer = csv.writer(output,delimiter="\t",lineterminator="\n")
            writer.writerow(["Водоток","Мост","OSM way","OSM, м","Игра, м"])
            writer.writerows(rows)
