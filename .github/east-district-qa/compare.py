from pathlib import Path
from PIL import Image, ImageChops, ImageStat, ImageDraw, ImageFont
import json, sys, io, base64, statistics
root=Path(sys.argv[1]); sides=['before','after']; records=[json.loads((root/s/'metrics.json').read_text()) for s in sides]
assert all(d['rendered'] and d['method']=='gl_compatibility' for d in records)
assert records[0]['screen']==records[1]['screen'] and records[0]['render_scale']==records[1]['render_scale']
captions={'01_lamps_far_day':'Фонари вдалеке · день','02_lamps_far_night':'Фонари вдалеке · ночь','03_lamps_near_night':'Ближний фонарь · ночь','04_east_arrival':'Улица нового квартала','05_prison_exterior':'Тюремные корпуса','06_prison_yard':'Тюремный двор','07_prison_interior':'Внутри тюрьмы','08_palace_control':'Дворцовая площадь','09_district_overview':'Квартал к востоку от площади','10_prison_interior_night':'Внутри тюрьмы · ночь'}
try: font=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',16)
except OSError: font=ImageFont.load_default()
summary=[]
for i,(l,r) in enumerate(zip(records[0]['views'],records[1]['views'])):
    assert l['name']==r['name'] and l['eye']==r['eye'] and l['look']==r['look'] and l['minute']==r['minute']
    n=l['name']; assert n in captions
    photos=[Image.open(root/s/(n+'.png')).convert('RGB') for s in sides]
    assert photos[0].size==photos[1].size and photos[1].width>=640 and max(ImageStat.Stat(photos[1]).stddev)>1, 'blank candidate frame '+n
    diff=ImageChops.difference(*photos); ch=diff.split(); mask=ImageChops.lighter(ImageChops.lighter(ch[0],ch[1]),ch[2]); 
    probes=[]
    for ix,(p,q) in enumerate(zip(l.get('lenses',[]),r.get('lenses',[]))):
        assert p['xyz']==q['xyz'] and p['uv']==q['uv']
        w,h=photos[0].size; px,py=round(p['uv'][0]*w),round(p['uv'][1]*h)
        if not (p['in_frustum'] and 4<=px<w-4 and 4<=py<h-4): continue
        def at(im):
            pix=list(im.crop((px-3,py-3,px+4,py+4)).getdata())
            ys=sorted(.2126*a+.7152*b+.0722*c for a,b,c in pix)
            # Peak and top three are diagnostic values around the projected actual lens.
            return dict(lum_max=round(ys[-1],2),lum_top3=round(sum(ys[-3:])/3,2),warm_pixels=sum(a>=65 and a>=b*1.08 and a>=c*1.25 for a,b,c in pix))
        probes.append(dict(distance_m=round(p['distance_m'],2),pixel=[px,py],before=at(photos[0]),after=at(photos[1])))
    def stat(run,key):return round(statistics.mean(rep[key] for rep in run['runs']),3)
    v={'name':n,'screen':list(photos[0].size),'changed_gt8_pct':round(100*sum(mask.histogram()[9:])/(photos[0].width*photos[0].height),4),'lamp_rois':probes}
    for key in ['p50_ms','p95_ms','mean_ms','visible_draws','shadow_draws','visible_primitives']:
        v[key]=[stat(x,key) for x in (l,r)]
    for key in ['prison_guards','prison_guard_centers_visible','guard_subdivisions','guard_moved_over_10cm','active_real_lamps','indexed_lamp_meshes','citizens']:
        v[key]=[x.get(key) for x in (l,r)]
    summary.append(v)
    print('EAST_AB '+json.dumps(v,ensure_ascii=True,separators=(',',':')))
    w=560; h=round(w*photos[0].height/photos[0].width); gap=8
    sheet=Image.new('RGB',(2*w+gap,h+36),'#192128'); draw=ImageDraw.Draw(sheet)
    for k,im in enumerate(photos):
        col=k*(w+gap);draw.text((col+8,8),('ДО   ·   ' if k==0 else 'ПОСЛЕ   ·   ')+captions[n],font=font,fill='#e7e9ef')
        sheet.paste(im.resize((w,h),Image.Resampling.LANCZOS),(col,36))
    sink=io.BytesIO();sheet.save(sink,format='JPEG',quality=78,optimize=True)
    data=sink.getvalue();(root/(n+'.jpg')).write_bytes(data)
    encoded=base64.b64encode(data).decode('ascii'); print('EAST_PAIR_META %d %d %s'%(i,len(encoded),n))
    for off in range(0,len(encoded),5000): print('EAST_PAIR_BLOCK %d %d %s'%(i,off,encoded[off:off+5000]))
assert len(summary)==len(captions)
(root/'comparative-metrics.json').write_text(json.dumps(summary,indent=2,ensure_ascii=False)+'\n')
print('EAST_ARTIFACT_COUNT',len(summary))
