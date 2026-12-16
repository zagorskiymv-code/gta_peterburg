from __future__ import annotations
from pathlib import Path
import hashlib, json, statistics, sys
root=Path(sys.argv[1])
x,y=[json.loads((root/key/"metrics.json").read_text()) for key in ("base","game")]
same=("engine","rendered","display","adapter","method","preset","viewport","seed","playing","stepped_clock","physics_rate")
assert all(x[f]==y[f] for f in same), {f:[x[f],y[f]] for f in same if x[f]!=y[f]}
similar=dict(x["graphics"]); similar.pop("scale",None)
other=dict(y["graphics"]); other.pop("scale",None)
assert similar==other,(similar,other)
if x["preset"]==3:
    assert x["graphics"]["taa"] and x["graphics"]["scale"]==y["graphics"]["scale"]==1.0 and x["graphics"]["reflections"]
    assert x["graphics"]["shadow_atlas"]==4096 and not x["graphics"]["dynamic"]
assert len(x["results"])==len(y["results"])
if x["rendered"]:
    from PIL import Image, ImageChops, ImageDraw
    canvas=Image.new("RGB",(1320,260*len(x["results"])*2),(17,19,21))
    draw=ImageDraw.Draw(canvas)
    def paste(im,col,i,label):
        pic=im.copy()
        pic.thumbnail((434,240))
        draw.text((col*440+5,i*260+2),label,fill="white")
        canvas.paste(pic,(col*440+3,i*260+19))
report={"engine":x["engine"],"viewport":x["viewport"],"adapter":x["adapter"],"mode":x["method"],
        "preset":x["preset"],"graphics":[d["graphics"] for d in (x,y)],
        "load_ms":[x["load_ms"],y["load_ms"]],"rendered":x["rendered"],"samples":{}}
for i,(a,b) in enumerate(zip(x["results"],y["results"])):
    assert a["name"]==b["name"] and a["ticks"]==b["ticks"] and a["grounded"]==b["grounded"], ([a["name"],a["ticks"],a["grounded"]],[b["name"],b["ticks"],b["grounded"]])
    assert abs(a["moved_m"]-b["moved_m"])<.006
    case=a["name"]
    data={s:[d[s] for d in (a,b)] for s in ("ticks","grounded","moved_m","nodes","wall_ms","heap_peak","heap_end")}
    for s in ("visible_draws","shadow_draws","visible_primitives","shadow_primitives","vram","render_cpu_ms","render_device_ms","scale_range"):
        if s in a:
            data[s]=[a[s],b[s]]
    data["states"]={}
    data["pixels"]={}
    for j,f in enumerate(("start","finish")):
        m,n=a[f],b[f]
        assert all(m[k]==n[k] for k in ("hero_visible","citizens","cars","carriages","fog_enabled","fov","grounded")), (case,f,m,n)
        absdiff=lambda name:max(abs(l-r) for l,r in zip(m[name],n[name]))
        data["states"][f]={"hero":absdiff("at"),"cam":absdiff("eye"),"rad":absdiff("camera"),
                           "minute":abs(m["hour"]-n["hour"])*60,"fog":max(m["fog"],n["fog"]),
                           "active": [m["active_citizens"],n["active_citizens"]],"scale":[m["scale"],n["scale"]],
                           "actor_count":m["citizens"],"weather":m["rain"]}
        assert absdiff("at")<.007 and absdiff("eye")<.03 and absdiff("camera")<.02,(case,f,data["states"][f])
        if not x["rendered"]: continue
        pa,pb=[root/key/f"{case}-{f}.png" for key in ("base","game")]
        ua,ub=[Image.open(p).convert("RGB") for p in (pa,pb)]
        assert ua.size==ub.size==tuple(x["viewport"])
        diff=ImageChops.difference(ua,ub)
        rgb=diff.split(); mx=ImageChops.lighter(ImageChops.lighter(rgb[0],rgb[1]),rgb[2]); hist=mx.histogram()
        pixels=ua.width*ua.height
        data["pixels"][f]={"sha":[hashlib.sha256(p.read_bytes()).hexdigest() for p in (pa,pb)],
             "above8":sum(hist[9:]),"above8_pc":round(100*sum(hist[9:])/pixels,6),"exact":hist[0]==pixels,
             "mean_abs_rgb":round(sum((k%256)*v for k,v in enumerate(diff.histogram()))/(3*pixels),6),"max":mx.getextrema()[1],
             "scale":data["states"][f]["scale"]}
        paste(ua,0,2*i+j,f"{case}-{f} / base"); paste(ub,1,2*i+j,f"{case}-{f} / candidate")
        paste(diff.point([min(255,k*8) for k in range(256)]*3),2,2*i+j,f"diff x8 >8: {data['pixels'][f]['above8_pc']:.3f}%")
    report["samples"][case]=data
if x["rendered"]:
    canvas.save(root/"comparison.jpg",quality=88)
(root/"comparison.json").write_text(json.dumps(report,indent=2)+"\n")
print("TRI_PAIR "+json.dumps(report,separators=(",",":")))
