#!/usr/bin/env python3
"""Generate a vector coverage map from two live Godot scene exports; no synthetic map data."""
import argparse, html, json, math
from pathlib import Path

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("baseline", type=Path)
    parser.add_argument("candidate", type=Path)
    parser.add_argument("output", type=Path)
    opt = parser.parse_args()
    before = json.loads(opt.baseline.read_text()); after = json.loads(opt.candidate.read_text())
    zones = after["zones"]; buildings = after["buildings"]
    all_p = [p for h in buildings.values() for p in h["footprint"]] + [p for z in zones for p in z["polygon"]]
    lx = math.floor(min(p[0] for p in all_p) / 10)*10-5
    lz = math.floor(min(p[1] for p in all_p) / 10)*10-5
    width = math.ceil((max(p[0] for p in all_p)-lx) / 10)*10+5
    height = math.ceil((max(p[1] for p in all_p)-lz) / 10)*10+5
    points = lambda q: " ".join(f"{p[0]:.2f},{p[1]:.2f}" for p in q)
    esc = lambda s: html.escape(str(s))
    chunks = [f'<svg xmlns="http://www.w3.org/2000/svg" width="1080" height="{int(1080*(height+108)/width)}" viewBox="{lx} {lz-48} {width} {height+108}">',
        '<title>Петербургъ 1899: охват реконструкции</title>',
        '<desc>Измеренные в игровой сцене контуры домов и дворов. Вверх – отрицательная Z. Схема не является картой Петербурга 1899 года.</desc>',
        '<defs><pattern id="land" width="2.5" height="2.5" patternUnits="userSpaceOnUse"><path d="M-1 1L1 -1M0 2.5L2.5 0M2 3L3 2" stroke="#ad5265" stroke-width=".35"/></pattern></defs>',
        f'<rect x="{lx}" y="{lz-48}" width="{width}" height="{height+108}" fill="#f3f0e9"/>',
        f'<g font-family="sans-serif" fill="#203936"><text x="{lx+2}" y="{lz-34}" font-size="9" font-weight="bold">Петербургъ 1899</text><text x="{lx+2}" y="{lz-24}" font-size="5">Охват реконструкции · игровая сцена в мировых метрах</text><text x="{lx+2}" y="{lz-16}" font-size="4">Вверх: −Z (север игровой системы). Контуры — проекции, не архивный план.</text></g>']
    def polygon(q, fill, stroke, weight, text):
        if len(q)>2: chunks.append(f'<polygon points="{points(q)}" fill="{fill}" stroke="{stroke}" stroke-width="{weight}"><title>{esc(text)}</title></polygon>')
    for h,e in buildings.items():
        new = h not in before["buildings"]
        applied = bool(e.get("configuration"))
        polygon(e["footprint"],"#c09c54" if new else "#1c7d72" if applied else "#b8bab6","#415450",.20,
                f'{h} | {e["configuration"] or e["style"]}')
    for zone in zones:
        if zone["kind"]=="view":
            polygon(zone["polygon"],"none","#8564ac",.55,zone["id"]+" | "+zone["source"])
    for zone in zones:
        if zone["kind"]=="land":
            polygon(zone["polygon"],"url(#land)","#a4475d",.45,zone["id"]+" | "+zone["source"])
    for cid,y in after["courts"].items():
        polygon(y["polygon"],"none","#144d47",.65,cid+" | "+y["archetype"])
    for arch, (x,z) in after["arches"].items():
        chunks.append(f'<circle cx="{x}" cy="{z}" r=".85" fill="#f6dbab" stroke="#603b18" stroke-width=".35"><title>{esc(arch)}</title></circle>')
    y=lz+height+6; x=lx+3
    labels=[("#b8bab6","Неизменённый корпус"),("#1c7d72","Новый профиль у старого ID"),("#c09c54","Новый ID корпуса"),
            ("url(#land)","Охраняемая территория"),("#8564ac","Видовой коридор (контур)"),("#144d47","Обследованный двор (контур)")]
    chunks.append('<g font-size="4.3" font-family="sans-serif" fill="#203936">')
    for i,(fill,title) in enumerate(labels):
        ox=x+(i%2)*(width*.50); oy=y+(i//2)*7.5
        chunks.append(f'<rect x="{ox}" y="{oy}" width="5" height="3.5" fill="{fill}" stroke="#777" stroke-width=".2"/><text x="{ox+7}" y="{oy+3.4}">{title}</text>')
    chunks.append(f'<circle cx="{x+2.5}" cy="{y+25}" r="1.1" fill="#f6dbab" stroke="#603b18" stroke-width=".35"/><text x="{x+7}" y="{y+26.2}">Физический свод</text>'
                  f'<path d="M{x} {y+35}h50" stroke="#203936" stroke-width=".7"/><text x="{x}" y="{y+41}">0</text><text x="{x+42}" y="{y+41}">50 м</text></g></svg>')
    opt.output.write_text("\n".join(chunks)+"\n")
if __name__ == "__main__": main()
