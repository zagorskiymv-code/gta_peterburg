from PIL import Image, ImageChops, ImageDraw, ImageStat
from pathlib import Path
import base64, json, os, sys
root=Path(sys.argv[1])
a=root/"before"; b=root/"after"
names=sorted(p.name for p in a.glob("*.png"))
assert names and len(names)<=20 and names==sorted(p.name for p in b.glob("*.png")), "missing/unpaired screenshots"
rows=[]; stats=[]
for name in names:
    left=Image.open(a/name).convert("RGB"); right=Image.open(b/name).convert("RGB")
    assert left.size==right.size and left.width>=480 and left.height>=270, "mismatched/small viewport"
    for src in (left,right):
        st=ImageStat.Stat(src); assert max(st.stddev)>5, "blank screenshot "+name
    diff=ImageChops.difference(left,right); mask=ImageChops.lighter(ImageChops.lighter(diff.getchannel(0),diff.getchannel(1)),diff.getchannel(2))
    changed=sum(mask.histogram()[9:])
    stats.append(dict(name=name,size=list(left.size),pct_pixel_diff_gt8=round(100*changed/(left.width*left.height),3)))
    w=450; h=round(w*left.height/left.width); row=Image.new("RGB",(w*2,h+22),"#191d1f"); draw=ImageDraw.Draw(row); draw.text((6,4),name+" (before)",fill="white"); draw.text((w+6,4),name+" (after)",fill="white")
    row.paste(left.resize((w,h),Image.Resampling.LANCZOS),(0,22)); row.paste(right.resize((w,h),Image.Resampling.LANCZOS),(w,22)); rows.append(row)
sheet=Image.new("RGB",(max(r.width for r in rows),sum(r.height for r in rows)),"#191d1f")
y=0
for r in rows: sheet.paste(r,(0,y)); y+=r.height
sheet.save(root/"comparison.jpg",quality=88)
(root/"comparison.json").write_text(json.dumps(stats,indent=2))
print("SURFACE_PAIRED_CAPTURES="+json.dumps(stats))
# Bounded public game-camera preview to allow reviewer inspection directly in job logs.
for i,row in enumerate(rows):
    import io
    buf=io.BytesIO(); row.save(buf,format="JPEG",quality=70,optimize=True)
    data=base64.b64encode(buf.getvalue()).decode("ascii"); print(f"SURFACE_PREVIEW_META {i} {len(data)} {names[i]}")
    for off in range(0,len(data),6000): print(f"SURFACE_PREVIEW_BLOCK {i} {off} "+data[off:off+6000])
