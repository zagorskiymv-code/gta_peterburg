"""Reproduce the parcel map from actual world data. Python stdlib only."""
import json
import sys
from pathlib import Path
from html import escape

ledger, survey_file, destination = map(Path, sys.argv[1:])
city = json.loads(ledger.read_text())
zones = [json.loads(line.strip().rstrip(",")) for line in survey_file.read_text().splitlines() if line.strip().startswith('{"id":')]
out = ['<svg xmlns="http://www.w3.org/2000/svg" width="1000" height="850" viewBox="0 0 1000 850">',
       '<title>Петербургъ 1899: охват кадастровой реконструкции</title>',
       '<rect width="1000" height="850" fill="#f3f0e5"/>',
       '<g font-family="DejaVu Sans, sans-serif" fill="#273531">']
def write(x,y,txt,size=12,color="#273531",bold=False):
    out.append(f'<text x="{x}" y="{y}" fill="{color}" font-size="{size}" font-weight="{700 if bold else 400}">{escape(str(txt))}</text>')
def pos(x,z): return (37+(x+101)*1.78,94+(z+302)*1.78)
def poly(xz,color,stroke,w=0.6,opacity=1):
    pts=" ".join("%.1f,%.1f"%pos(x,z) for x,z in xz)
    out.append(f'<polygon points="{pts}" fill="{color}" stroke="{stroke}" stroke-width="{w}" opacity="{opacity}"/>')
write(35,42,"Петербургъ 1899  /  кадастр реконструкции",26,bold=True)
write(36,68,"Реальные контуры зданий и дворов в координатах игровой сцены · север наверху",14)
for x in range(-100,211,50):
    a=pos(x,-300);b=pos(x,92)
    out.append(f'<line x1="{a[0]}" y1="{a[1]}" x2="{b[0]}" y2="{b[1]}" stroke="#ddd9cb"/>')
for z in range(-300,101,50):
    a=pos(-100,z);b=pos(204,z)
    out.append(f'<line x1="{a[0]}" y1="{a[1]}" x2="{b[0]}" y2="{b[1]}" stroke="#ddd9cb"/>')
for z in zones:poly(z["polygon"],"#d3a299" if z["kind"]=="land" else "#e1c4ab","#a66c61",0.6,0.22)
for a in city["addresses"].values():
    poly(a["polygon_xz"],"#b5b1a3","#817f75",0.35)
active=sorted((name,b) for name,b in city["parcels"].items() if b["status"]=="reconstructed")
for i,(name,b) in enumerate(active,1):
    poly(b["parcel_xz"],"none","#2e6c63",1.3)
    for c in b["courts"]:poly(c["polygon_xz"],"#95c4a8","#417a68",0.6,0.85)
    x,z=zip(*b["parcel_xz"]);xx,yy=pos(sum(x)/len(x),sum(z)/len(z))
    out.append(f'<circle cx="{xx:.1f}" cy="{yy:.1f}" r="7" stroke="#f3f0e5" stroke-width="1" fill="#286d60"/>')
    out.append(f'<text x="{xx:.1f}" y="{yy+3:.1f}" text-anchor="middle" fill="#fff" font-size="8">{i}</text>')
for a in city["addresses"].values():
    if a["status"]=="new_ancillary_return":poly(a["polygon_xz"],"#c78433","#885222",1.1)
write(630,113,"21 участвующий квартал",19,bold=True)
write(630,138,"Корпуса остаются в кадастре домов.",12)
write(630,157,"Справа: число открытых дворов, до → после.",12)
for i,(name,b) in enumerate(active,1):
    write(631,183+i*20, str(i).rjust(2),11,"#286d60",True)
    write(659,183+i*20,name,12)
    write(921,183+i*20,f"{b['before']} → {b['after']}",12,"#286d60",True)
for i,(color,txt) in enumerate([("#95c4a8","Доступная площадь двора"),("#b5b1a3","Существующая городская застройка"),("#c78433","Два новых флигеля на глухих стыках"),("#dab5aa","Защищённые земли и видовые коридоры")]):
    out.append(f'<rect x="630" y="{656+i*21}" width="16" height="11" fill="{color}"/>')
    write(655,666+i*21,txt,11)
out.append('<path d="M37 808h89" stroke="#273531" stroke-width="3"/>')
write(37,830,"50 игровых метров",11)
write(630,792,"Вне охвата: существующие сады, вода, службы,",12)
write(630,812,"защищённые ансамбли и дальняя декорация.",12)
out.append('</g></svg>')
destination.write_text("\n".join(out)+"\n")
