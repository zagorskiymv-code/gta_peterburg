from PIL import Image, ImageChops, ImageDraw, ImageStat, ImageFont
from pathlib import Path
import base64, json, io, sys, re
root=Path(sys.argv[1])
a=root/"before"; b=root/"after"
files=sorted(p.name for p in a.glob("*.png"))
assert files and len(files)<=16 and files==sorted(p.name for p in b.glob("*.png")), "missing/unpaired PNG"
stats=[]; rows=[]
captions={"01_east_frontage_dry.png":"Восточная улица · день","02_east_frontage_rain.png":"Восточная улица · дождь","03_pavement_splashes.png":"Дождь на мостовой","04_canal_bridge_rain.png":"Дождь у канала","05_market_lane.png":"Рыночный переулок","06_extended_frontages.png":"Жилые фасады и тротуары","07_palace_control.png":"Дворцовая площадь","03_pavement_splashes-tick03.png":"Брызги · кадр 03","03_pavement_splashes-tick06.png":"Брызги · кадр 06","03_pavement_splashes-tick09.png":"Брызги · кадр 09"}
for name in files:
    assert re.fullmatch(r"[a-zA-Z0-9._-]+\.png",name)
    la=Image.open(a/name).convert("RGB"); rb=Image.open(b/name).convert("RGB")
    assert la.size==rb.size and la.width>=480 and la.height>=270, "mismatched/small viewport"
    for src in (la,rb): assert max(ImageStat.Stat(src).stddev)>4, "blank screenshot "+name
    diff=ImageChops.difference(la,rb); mask=ImageChops.lighter(ImageChops.lighter(diff.getchannel(0),diff.getchannel(1)),diff.getchannel(2))
    stats.append(dict(name=name,size=list(la.size),pct_diff_gt8=round(100*sum(mask.histogram()[9:])/(la.width*la.height),3)))
    w=min(570,la.width); h=round(w*la.height/la.width)
    row=Image.new("RGB",(2*w+8,h+40),(25,33,38)); draw=ImageDraw.Draw(row)
    try: font=ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",17)
    except OSError: font=ImageFont.load_default()
    t=captions.get(name,name.removesuffix(".png").replace("_"," "))
    draw.text((8,9),"ДО  ·  "+t,font=font,fill="#d8e0e5");draw.text((w+16,9),"ПОСЛЕ  ·  "+t,font=font,fill="#d8e0e5")
    row.paste(la.resize((w,h),Image.Resampling.LANCZOS),(0,40));row.paste(rb.resize((w,h),Image.Resampling.LANCZOS),(w+8,40));rows.append((name,row))
sheet=Image.new("RGB",(max(r.width for _,r in rows),sum(r.height for _,r in rows)),"#192126");y=0
for _,r in rows:sheet.paste(r,(0,y));y+=r.height
sheet.save(root/"comparison.jpg",quality=88,optimize=True)
(root/"comparison.json").write_text(json.dumps(stats,indent=2))
print("CITYLIFE_PAIRED_CAPTURES="+json.dumps(stats))
for i,(name,row) in enumerate(rows):
    buf=io.BytesIO();row.save(buf,format="JPEG",quality=76,optimize=True)
    data=base64.b64encode(buf.getvalue()).decode("ascii");assert len(data)<330000
    print(f"CITY_VIZ_META {i} {len(data)} {name}")
    for off in range(0,len(data),6000):print(f"CITY_VIZ_BLOCK {i} {off} "+data[off:off+6000])
