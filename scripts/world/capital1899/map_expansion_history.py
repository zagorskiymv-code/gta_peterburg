"""Draw the three shipped, compressed main-map expansions from real game geometry.

Example: python map_expansion_history.py --base ea9b057 --step 233fdf3
         --step c283f92 --output docs/petersburg1899/three-expansions.svg
The last step is the current --plan. The campaign and 1:1 map are not plotted.
"""
import argparse
import json
from pathlib import Path
import subprocess
from xml.sax.saxutils import escape

from audit_expansion_step import ROOT, PLAN, land
from shapely.geometry import LineString
from shapely.ops import unary_union


def from_git(ref):
    sha = subprocess.check_output(["git","rev-parse","--verify","--end-of-options",ref+"^{commit}"],
                                  cwd=ROOT,text=True).strip()
    return json.loads(subprocess.check_output(["git","show",sha+":"+PLAN],cwd=ROOT))


def shapes(geometry, kind):
    if geometry.is_empty:
        return
    if geometry.geom_type == kind:
        yield geometry
    elif hasattr(geometry,"geoms"):
        for member in geometry.geoms:
            yield from shapes(member,kind)


def draw(plans):
    if not 2 <= len(plans) <= 4:
        raise ValueError("supply the base and one to three sequential releases")
    territories = [land(plan) for plan in plans]
    minx,minz,maxx,maxz = unary_union(territories).bounds
    scale=min(940/(maxx-minx),438/(maxz-minz))
    dx=(1000-(maxx-minx)*scale)/2
    dz=68+(438-(maxz-minz)*scale)/2
    def coords(seq, closed=False):
        points=list(seq)
        if closed and points[0]==points[-1]:
            points.pop()
        return "M"+"L".join(f"{dx+(x-minx)*scale:.1f},{dz+(z-minz)*scale:.1f}"
                            for x,z in points)+("Z" if closed else "")
    def label(x,y,string,attrs=''):
        return f'<text x="{x}" y="{y}" {attrs}>{escape(string)}</text>'
    colors=("#e1dbca","#e5bd69","#89baa5","#c48b84")
    inks=[
        '<svg xmlns="http://www.w3.org/2000/svg" width="1000" height="597" viewBox="0 0 1000 597" role="img" aria-labelledby="title description">',
        '<title id="title">Три расширения сжатой основной карты Петербурга</title>',
        '<desc id="description">Добавленная суша выделена по раундам, линии показывают игровые оси улиц и мостов. Север сверху; это не план в реальном масштабе.</desc>',
        '<rect width="1000" height="597" fill="#faf6ea"/>',
        '<g font-family="DejaVu Sans, sans-serif" fill="#23363a">',
        label(27,30,"ПЕТЕРБУРГЪ 1899 • РОСТ ОСНОВНОЙ КАРТЫ",'font-size="20" font-weight="bold"'),
        label(27,52,"Центр и Коломна · Васильевский остров · материковая Рождественская часть",'font-size="13"'),
        '<rect x="14" y="61" width="972" height="457" fill="#d2e3e5" rx="4"/>',
    ]
    previous=None
    for i,area in enumerate(territories):
        gain=area if previous is None else area.difference(previous)
        if gain.area < 1:
            raise ValueError(f"release {i} has no extra land")
        # Simplification is for the diagram only; gain is computed on the full
        # millimetre-rounded game survey. Keep water holes via even-odd fill.
        parts=[]
        for poly in shapes(gain.simplify(.28,preserve_topology=True),"Polygon"):
            parts.append(coords(poly.exterior.coords,True))
            parts.extend(coords(hole.coords,True) for hole in poly.interiors)
        inks.append(f'<path fill="{colors[i]}" fill-rule="evenodd" d="{"".join(parts)}"/>')
        previous=area if previous is None else previous.union(area)
    roads=[]
    for path in plans[-1]["paths"]:
        line=LineString(path).simplify(.22)
        roads.append(coords(line.coords))
    inks.append(f'<path d="{"".join(roads)}" fill="none" stroke="#384c4a" stroke-width="1.15" opacity=".8" stroke-linejoin="round" stroke-linecap="round"/>')
    inks += ['<path d="M951,109V80m-5,8 5,-8 5,8" fill="none" stroke="#304347" stroke-width="1.8"/>',
             label(932,125,"Север",'font-size="11"')]
    for i,area in enumerate(territories):
        name="До расширений" if i==0 else f"Раунд {i}"
        x=29+236*i
        inks += [f'<rect x="{x}" y="538" width="21" height="14" rx="2" fill="{colors[i]}" stroke="#687978"/>',
                 label(x+29,550,name,'font-size="14"')]
    inks.append(label(28,578,"Цвет — фактически добавленная суша, линии — дороги и мосты. Масштаб сжат; сюжетная карта и прогулка 1:1 не показаны.",'font-size="12"'))
    inks.append("</g></svg>")
    return "\n".join(inks)+"\n"


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--base",required=True)
    parser.add_argument("--step",action="append",default=[],help="an intermediate shipped Git revision")
    parser.add_argument("--plan",type=Path,default=ROOT/PLAN)
    parser.add_argument("--output",type=Path,required=True)
    args=parser.parse_args()
    args.output.write_text(draw([from_git(r) for r in [args.base,*args.step]]+
                                [json.loads(args.plan.read_bytes())]),encoding="utf-8")


if __name__=="__main__":
    main()
