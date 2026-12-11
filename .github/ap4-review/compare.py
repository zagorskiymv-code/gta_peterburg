"""Validate fixed camera captures and produce paired original images/timing data. No synthetic image generation."""
import base64, io, json, math, statistics, sys
from pathlib import Path
from PIL import Image, ImageChops, ImageDraw, ImageFont, ImageStat

root=Path(sys.argv[1])
mode=sys.argv[2] if len(sys.argv)>2 else 'compat'
folder=root/mode
as_json=lambda p: json.loads(p.read_text())
r=lambda v:round(v,3)
pc=lambda a,b:round((b/a-1)*100,2) if a else None
def print_bytes(label, data):
    enc=base64.b64encode(data).decode('ascii')
    print(f'AP4_FILE {label} {len(data)} {len(enc)}')
    for ix in range(0,len(enc),7000):
        print(f'AP4_B64 {label} {ix} {enc[ix:ix+7000]}')
def pct(t, quant):
    return sorted(t)[math.ceil(quant*len(t))-1]
ids=['before','after']
reports=[as_json(folder/s/'metrics.json') for s in ids]
assert reports[0]['engine']==reports[1]['engine']
for d in reports:
    assert d['rendered'] and d['method']==('gl_compatibility' if mode=='compat' else 'forward_plus'),d['method']
assert len(reports[0]['views'])==len(reports[1]['views'])>0
for k in ('display','adapter','viewport','render_scale','preset','native','seed','ticks_hz'):
    assert reports[0][k]==reports[1][k],k
summary={'mode':mode,'method':reports[0]['method'],'adapter':reports[0]['adapter'],'engine':reports[0]['engine'],'seed':reports[0]['seed'],'viewport':reports[0]['viewport'],'preset':reports[0]['preset'],'native':reports[0]['native'],'render_scale':reports[0]['render_scale'],'load_to_ready_ms':[r(d['load_to_ready_ms']) for d in reports],'static_peak_MiB':[r(d['memory_end']['godot_static_peak_bytes']/1048576) for d in reports],'linux_maxrss_MiB':[],'views':[]}
for s in ids:
    rss=folder/s/'maxrss-kib.txt'
    summary['linux_maxrss_MiB'].append(r(float(rss.read_text().strip())/1024) if rss.is_file() else None)
labels={'01':'Квартал с высоты · день','02':'Подворотня · день','03':'Подворотня · ночь','04':'Подворотня · дождь','05':'Восточный проход','06':'Двор на Неве','07':'Исаакиевская площадь','08':'Арка Главного штаба','09':'Дворцовая площадь','10':'Тюрьма «Кресты»','11':'Невский · маршрут вдоль фасадов','12':'Сквозная цепочка дворов · уровень глаз','13':'Дворы и флигели на Неве · общий план'}
font=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',16)
if any("preset_smoke" in d for d in reports):
    summary["preset_smoke"]={}
    for side,report in zip(ids,reports):
        checkpoints=report["preset_smoke"]
        assert [x["index"] for x in checkpoints]==list(range(5)),side
        for row in checkpoints:
            im=Image.open(folder/side/("preset-%d.png"%row["index"])).convert("RGB")
            assert max(ImageStat.Stat(im).stddev)>1.5 and row["draws"]>0,(side,row)
        summary["preset_smoke"][side]=checkpoints
aggregate=[[],[]]
for lv,rv in zip(*(d['views'] for d in reports)):
    assert all(lv[k]==rv[k] for k in ('name','eye','look','hero','fov','minute','wet','profile','track')),lv['name']
    name=lv['name']; data={'name':name,'profile':lv['profile'],'eye':lv['eye'],'look':lv['look'],'minute':lv['minute'],'track':lv['track'],'wet':lv['wet'],'citizens':[lv['citizens'],rv['citizens']]}
    photos=[Image.open(folder/s/(name+'.png')).convert('RGB') for s in ids]
    assert photos[0].size==photos[1].size
    for im in photos:assert min(im.size)>=180 and max(ImageStat.Stat(im).stddev)>1.5, 'blank '+name
    diff=ImageChops.difference(*photos).split()
    hist=ImageChops.lighter(ImageChops.lighter(*diff[:2]),diff[2]).histogram()
    data['changed_gt8_pct']=r(100*sum(hist[9:])/sum(hist))
    if lv['profile']:
        def metrics(v):
            rows=v['runs']
            times=[x for rep in rows for x in rep['ticks_ms']]
            assert all(x>0 for x in times)
            stats={k:r(statistics.mean(rep[k] for rep in rows)) for k in ['visible_draws','shadow_draws','visible_primitives','npc_decision_ms','npc_move_ms','npc_pose_ms','npc_move_calls']}
            return dict(n=len(times),mean_ms=r(statistics.mean(times)),p95_ms=r(pct(times,.95)),p99_ms=r(pct(times,.99)),**stats),times
        ab=[metrics(v) for v in (lv,rv)]
        for i in [0,1]:aggregate[i]+=ab[i][1]
        for k in ab[0][0]:data[k]=[ab[0][0][k],ab[1][0][k]]
        data['mean_pct']=pc(*data['mean_ms']);data['p95_pct']=pc(*data['p95_ms'])
    summary['views'].append(data)
    if mode=='compat':
        w=560; h=round(w*photos[0].height/photos[0].width); gap=8
        sheet=Image.new('RGB',(2*w+gap,h+36),'#192128'); draw=ImageDraw.Draw(sheet)
        for k,im in enumerate(photos):
            col=k*(w+gap);draw.text((col+8,8),('ДО  ·  ' if k==0 else 'ПОСЛЕ  ·  ')+labels.get(name[:2],name),font=font,fill='#e7e9ef')
            sheet.paste(im.resize((w,h),Image.Resampling.LANCZOS),(col,36))
        sink=io.BytesIO();sheet.save(sink,format='JPEG',quality=78,optimize=True)
        data=sink.getvalue();(folder/(name+'.jpg')).write_bytes(data); print_bytes(name+'.jpg',data)
assert all(aggregate)
summary['pooled']={'n':[len(t) for t in aggregate],'mean_ms':[r(statistics.mean(t)) for t in aggregate],'p95_ms':[r(pct(t,.95)) for t in aggregate],'p99_ms':[r(pct(t,.99)) for t in aggregate]}
for key in ('mean','p95'):summary['pooled'][key+'_pct']=pc(*summary['pooled'][key+'_ms'])
out=(json.dumps(summary,ensure_ascii=False,indent=2)+'\n').encode()
(folder/'comparison.json').write_bytes(out);print_bytes(mode+'-comparison.json',out)
print('AP4_POOLED',mode,json.dumps(summary['pooled']))
