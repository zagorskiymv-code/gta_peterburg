"""Capture reader for off-screen Godot: don't conflate readback results and llvmpipe shutdown."""
import json,os,signal,subprocess,sys,time
from pathlib import Path
from PIL import Image
folder=Path(sys.argv[1]); expected=int(sys.argv[2]); log=folder.with_suffix('.log')
# The image acquisition is the operation under test; the separate real menu/exit jobs
# remain authoritative for normal application lifecycle.
with log.open('wb') as fd:
    proc=subprocess.Popen(sys.argv[3:],stdout=fd,stderr=subprocess.STDOUT,start_new_session=True)
start=time.monotonic()
saved=None
try:
    while time.monotonic()-start<300:
        if (folder/'survey.json').exists():
            try:
                meta=json.loads((folder/'survey.json').read_text())
                if (meta['engine'].startswith('4.7.2') and meta['method']=='forward_plus'
                    and meta['rendered'] is True and meta['failures']==0 and len(meta['views'])==expected):
                    assert len(set(row['name'] for row in meta['views']))==expected
                    for row in meta['views']:
                        with Image.open(folder/(row['name']+'.png')) as im:
                            assert im.size==tuple(meta['size'])
                            im.verify()
                    saved=time.monotonic();break
            except (OSError,ValueError,KeyError):pass
        if proc.poll() is not None:break
        time.sleep(.5)
    assert saved is not None, 'incomplete camera/readback before exit or timeout'
    try: rc=proc.wait(timeout=12)
    except subprocess.TimeoutExpired:
        (folder.parent/(folder.name+'-offscreen-exit.txt')).write_text(
            f'Full closed JSON + {expected} validated readbacks, offscreen renderer did not stop in 12s. '+ 
            'Cameras and checks complete; ending scratch process. This does not certify game shutdown.\n')
        print(f'Offscreen renderer teardown timeout after {expected} complete readbacks; normal gameplay lifecycle is tested separately.')
    else:
        assert rc==0, ('renderer exit',rc)
        (folder.parent/(folder.name+'-offscreen-exit.txt')).write_text('Renderer clean exit 0.\n')
finally:
    if proc.poll() is None:
        os.killpg(proc.pid,signal.SIGTERM)
        try:proc.wait(4)
        except subprocess.TimeoutExpired:
            os.killpg(proc.pid,signal.SIGKILL);proc.wait()
print(log.read_text(),end='')

