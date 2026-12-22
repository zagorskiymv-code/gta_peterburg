"""Compare the compressed map with an external St Petersburg OSM PBF.

Use the contemporary network for junction order only. A shared OSM node
is required, so a crossing at another level cannot stand in for a junction.
Run with Shapely 2 and osmium. See docs/petersburg1899/mytninskaya.md.
"""
import argparse
from collections import defaultdict
import json
from pathlib import Path

import osmium
from shapely.geometry import LineString
from shapely.ops import nearest_points, unary_union

ALIASES = {
    "Ново-Исакиевская улица": "улица Якубовича",
    "Знаменская улица": "улица Восстания",
    "Слоновая улица": "Суворовский проспект",
    "Рождественский переулок": "Красноборский переулок",
    "Калашниковский проспект": "проспект Бакунина",
    "Пантелеймоновская улица": "улица Пестеля",
    "Симеоновская улица": "улица Белинского",
    "Симеоновский мост": "мост Белинского",
    "Николаевская набережная": "набережная Лейтенанта Шмидта",
    "Гагаринская набережная": "набережная Кутузова",
    "Невский проспект · за Знаменской площадью": "Невский проспект",
    **{f"{n}-я Рождественская улица": f"{n}-я Советская улица" for n in range(1,11)},
    **{f"{side}-я линия В.О.": f"{n-1}-{n}-я линии В.О." for n in [11,13,19,21] for side in (n-1,n)},
    "15-я линия В.О.": "15-я линия Васильевского острова",
    "14-я линия В.О.": "14-я линия Васильевского острова",
}
# Disappeared or modelled internal roads without a reliable modern counterpart.
HISTORIC = {"Главная аллея Нового Адмиралтейства","Проезд между эллингами",
            "Заводская улица","Корабельная набережная","Сальнобуяновский мост",
            "Складской проезд Сального буяна"}


class Network(osmium.SimpleHandler):
    def __init__(self):
        super().__init__()
        self.nodes = defaultdict(dict)
        self.bridges = set()

    def way(self, way):
        name = way.tags.get("name")
        if not name or "highway" not in way.tags:
            return
        for node in way.nodes:
            if node.location.valid() and 30.22 < node.lon < 30.41 and 59.91 < node.lat < 59.98:
                self.nodes[name][node.ref] = node.lon
                if way.tags.get("bridge") not in (None,"no"):
                    self.bridges.add(name)

    def junction(self, a, b):
        left, right = self.nodes[a], self.nodes[b]
        common = left.keys() & right.keys()
        assert common, ("No shared OSM node",a,b)
        return min(left[k] for k in common)


# Core paths with a known counterpart on at least part of the axis.
# Several compressed paths continue beyond the named road into a square
# or combine more than one modern street. Do not assign names by proximity.
CORE = {
    0:"Невский проспект", 1:"Гороховая улица", 2:"Вознесенский проспект",
    3:"Адмиралтейский проспект", 5:"Почтамтская улица", 14:"Дворцовая набережная",
    22:"набережная реки Фонтанки", 33:"Благовещенский мост",
    37:"6-7-я линии В.О.", 38:"4-5-я линии В.О.", 39:"2-3-я линии В.О.",
    42:"Университетская набережная", 43:"Биржевой мост", 44:"Сампсониевский мост",
    52:"Иоанновский мост", 53:"Миллионная улица", 58:"улица Якубовича",
    61:"Синий мост", 67:"Тучков мост", 68:"Литейный мост",
}


def inventory(plan, osm):
    """List all game axes, including gaps in the historical survey."""
    rows = []
    for i,points in enumerate(plan["paths"]):
        path = LineString(points)
        names = {CORE[i]} if i in CORE else set()
        for title,_,line,*other in plan["street_names"]:
            # Ignore point crossings. Allow for millimetre rounding and
            # labels that run over several successive gameplay segments.
            if path.intersection(LineString(line).buffer(.02)).length>2:
                names.update(ALIASES.get(n,n) for n in [title,*other])
        modern = names - HISTORIC
        assert modern <= osm.nodes.keys(), (i,modern-osm.nodes.keys())
        rows.append((i,round(path.length,1),", ".join(sorted(modern)),
                     ", ".join(sorted(names & HISTORIC))))
    print(f"{len(rows)} axes: {sum(bool(r[2]) for r in rows)} with a modern name on at least one section")
    return rows


def audit(plan, osm):
    sections = defaultdict(list)
    for name,_,points,*other in plan["street_names"]:
        for title in [name,*other]:
            if title not in HISTORIC:
                sections[ALIASES.get(title,title)].append(LineString(points))
    missing = sections.keys() - osm.nodes.keys()
    assert not missing, ("Missing modern names",missing)
    lines = {name:unary_union(parts) for name,parts in sections.items()}
    lines["Невский проспект"] = lines["Невский проспект"].union(LineString(plan["paths"][0]))
    count = 0

    def order(main, cross):
        nonlocal count
        modern = [osm.junction(main,side) for side in cross]
        game = []
        for side in cross:
            a,b = nearest_points(lines[main],lines[side])
            assert a.distance(b)<.003, ("Missing game junction",main,side)
            game.append(a.x)
        # Only east-west streets here. The lengths and angles are compressed.
        for positions in (modern,game):
            assert all(x<y for x,y in zip(positions,positions[1:])), (main,cross,positions)
        count += len(cross)

    for n in range(3,10):
        cross = ["Греческий проспект","Суворовский проспект"]
        if 5<=n<=7:
            cross.append("Красноборский переулок")
        order(f"{n}-я Советская улица", cross+["Дегтярная улица","Мытнинская улица"])
    order("2-я Советская улица",["Греческий проспект","Суворовский проспект","проспект Бакунина"])
    order("Невский проспект",["Думская улица","Садовая улица","Литейный проспект","улица Восстания",
                             "проспект Бакунина","Полтавская улица"])
    for avenue in ["Большой","Средний","Малый"]:
        pairs = [19,17,15,13,11,9]
        if avenue!="Малый":
            pairs.insert(0,21)
        cross = [ALIASES.get(f"{n}-я линия В.О.",f"{n}-я линия В.О.") for n in pairs]
        # On Bolshoy both sides are mapped as one OSM way.
        if avenue=="Большой":
            cross[cross.index("17-я линия В.О.")] = "16-17-я линии В.О."
            lines["16-17-я линии В.О."] = lines["17-я линия В.О."]
        order(avenue+" проспект В.О.",cross)

    bridges = {"Верхний Лебяжий мост","Благовещенский мост","Дворцовый мост","Троицкий мост","Аничков мост",
               "Синий мост","Казанский мост","Эрмитажный мост","1-й Зимний мост",
               "Прачечный мост","1-й Инженерный мост","Пантелеймоновский мост",
               "мост Белинского","Банный мост","Адмиралтейский мост","Литейный мост",
               "Иоанновский мост","Сампсониевский мост","Тучков мост","Биржевой мост"}
    assert bridges <= osm.bridges, ("Missing modern bridge tags",bridges-osm.bridges)
    print(f"{len(sections)} contemporary street names, {count} ordered junctions, "
          f"{len(bridges)} modern bridge names with bridge tags")
    print("No direct equivalent:",", ".join(sorted(HISTORIC)))


if __name__=="__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("pbf",type=Path)
    parser.add_argument("--report",type=Path,help="write axis coverage as TSV")
    args = parser.parse_args()
    network = Network()
    network.apply_file(str(args.pbf),locations=True)
    plan = json.loads(Path(__file__).with_name("plan.json").read_text())
    audit(plan,network)
    rows = inventory(plan,network)
    if args.report:
        import csv
        with args.report.open("w",encoding="utf-8",newline="") as stream:
            out = csv.writer(stream,delimiter="\t",lineterminator="\n")
            out.writerow(["Ось","Игровые м","Современный ориентир на части оси","Без прямого аналога"])
            out.writerows((i,length,modern or "—",old or "—") for i,length,modern,old in rows)
