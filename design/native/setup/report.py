"""Report every state, including the worst local 2x difference without rescaling."""
from pathlib import Path
from collections import defaultdict
from statistics import median
from PIL import Image, ImageDraw
import numpy as np
root=Path(__file__).parent
rows=defaultdict(list)
lead={}
for row in (root/'presented.txt').read_text().splitlines():
    if row.split()[1] == 'prepare':
        run,_,ms=row.split()
        lead[int(run)]=float(ms)
        continue
    run,_,name,n,hz,gap,miss,*load=row.split()
    rows[name].append((int(run),int(n),float(gap),int(miss),float(load[0])))
assert len(rows)==32 and all(len(v)==20 for v in rows.values())
with (root/'pacing.md').open('w') as f:
    print("""# Signed bundle presentation

One launch per run. Each sample is a Metal drawable presentation timestamp on the sky or flight layer. Estimates count gaps between presentations within each state, rounded to the nearest refresh interval at 60 Hz. They exclude intervals across state boundaries and do not independently verify foreground AppKit or video compositing. Scripted inputs, no live capture. Load is the one-minute system average at the end of each run. The script drives the sky at display frequency, including states that normally idle at 12 Hz.

[All readings and three load averages](presented.txt) list run, marker, state, presented frames, refresh period in ms, maximum gap in ms, missed intervals and loads. A prepare row gives the delay in ms between the flight request and the start of its 320 ms clock, including snapshot, resize and waiting for the first static presentation. Repeat with `zsh design/native/setup/pace.sh` after a signed install.

|State|First frames|Missed|Max ms|Load|Runs 2–20 frames|Missed|Max ms|Load range|
|---|---:|---:|---:|---:|---:|---:|---:|---:|""",file=f)
    for name,r in rows.items():
        _,n,g,m,l=r[0]
        loads=[v[4] for v in r[1:]]
        print(f'|{name}|{n}|{m}|{g:.2f}|{l:.2f}|{sum(v[1] for v in r[1:])}|{sum(v[3] for v in r[1:])}|{max(v[2] for v in r[1:]):.2f}|{min(loads):.2f}–{max(loads):.2f}|',file=f)
    if lead:
        assert set(lead)==set(range(1,21))
        print('\n## Snapshot preparation\n',file=f)
        print(f'Median {median(lead.values()):.1f} ms, range {min(lead.values()):.1f}–{max(lead.values()):.1f} ms at one-minute loads {min(r[4] for r in rows["flight"]):.2f}–{max(r[4] for r in rows["flight"]):.2f}. This delay is in addition to the motion duration. The last drawable can still be pending when the window closes.',file=f)
        print('\n|Run|Preparation ms|Flight frames|Missed|Max gap ms|Load|\n|---|---:|---:|---:|---:|---:|',file=f)
        for run,n,gap,miss,load in rows['flight']:
            print(f'|{run}|{lead[run]:.1f}|{n}|{miss}|{gap:.2f}|{load:.2f}|',file=f)
for runs in [slice(1),slice(1,None)]:
    rr=[v for r in rows.values() for v in r[runs]]
    print(sum(v[1] for v in rr),sum(v[3] for v in rr),min(v[4] for v in rr),max(v[4] for v in rr))
crops=[]
for line in (root/'differences.md').read_text().splitlines():
    if '%|' not in line:continue
    _,state,_,p,_=line.split('|')
    if float(p[:-1])<=3:continue
    a,b=[np.asarray(Image.open(root/f'{state}-{kind}.png').convert('RGB'),dtype='int16') for kind in ['chrome','native']]
    d=np.abs(a-b)
    errors=(d.max(axis=2)>8)
    integral=np.pad(errors.cumsum(0).cumsum(1),((1,0),(1,0)))
    h,w=140,400
    score=integral[h:,w:]-integral[:-h,w:]-integral[h:,:-w]+integral[:-h,:-w]
    y,x=np.unravel_index(score.argmax(),score.shape)
    tile=Image.new('RGB',(w*3,162),'#14171a')
    ImageDraw.Draw(tile).text((4,3),f'{state}   {p}   x{x} y{y}  -  Chrome / Swift / absolute error x 4',fill='white')
    for i,arr in enumerate([a,b,np.minimum(255,d*4)]):
        tile.paste(Image.fromarray(arr[y:y+h,x:x+w].astype('uint8')),(w*i,22))
    crops.append(tile)
for j in range(0,len(crops),8):
    sheet=Image.new('RGB',(1200,min(8,len(crops)-j)*162))
    for k,c in enumerate(crops[j:j+8]):sheet.paste(c,(0,162*k))
    sheet.save(root/f'worst-{j//8+1}.png')
