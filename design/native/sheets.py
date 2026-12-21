"""Compare at native resolution. Sheets are downsampled after measurement."""
from pathlib import Path
from PIL import Image,ImageDraw,ImageChops
import numpy as np
import subprocess,sys,tempfile,os,time
root=Path(__file__).resolve().parents[2]
os.chdir(root)
app='.build/debug/CanYouSeeMyScreen'
out=root/'design/native/setup'
# Only the original steps have a frozen Chrome counterpart.
names=[n for n in subprocess.check_output([app,'--setup-states'],text=True).split()
       if n in {'welcome', 'mic', 'refused', 'screen', 'reopen', 'direct', 'keys', 'voice', 'apple', 'agents', 'login'} and (out/f'{n}-chrome.png').is_file()]
def sheet(images,cols,width,dest):
 h=round(images[0].height*width/images[0].width)
 result=Image.new('RGB',((width+4)*cols,(h+4)*((len(images)+cols-1)//cols)),'#222226')
 for i,im in enumerate(images):
  result.paste(im.resize((width,h),Image.Resampling.LANCZOS),((i%cols)*(width+4),(i//cols)*(h+4)))
 result.save(dest,quality=94,subsampling=0)
def load(n,kind='native'):
 return Image.open(out/f'{n}-{kind}.png').convert('RGB')
subprocess.run([app,'--setup-state','all','--png',out],check=True)
groups = [
    'tryHold fnFirst controlFirst trySay tryReplay silent',
    'drawAsk drawHeld drawReplay bridge juniperHold juniperHeld',
    'receiving words pasted done silentChat manual',
    'handsHold handsHeld handsLocked handsStop handsStopped ready',
    'lessonRetry cancelled failure copyOnly',
]
for i, group in enumerate(groups, 1):
    sheet([load(name) for name in group.split()], 2, 800, out / f'lessons-{i}.jpg')
if '--lessons' in sys.argv:
    folder = out.parent / 'app'
    subprocess.run([app, '--app-gallery', folder], check=True)
    states = ['general', 'recording', 'manual', 'rebind', 'conflict', 'rejected']
    sheet([Image.open(folder / f'{name}-native.png').convert('RGB') for name in states],
          2, 876, folder / 'settings.jpg')
    sys.exit()
table=['|State|Mean absolute RGB error / 255|Pixels with any channel off by > 8|','|---|---:|---:|']
pairs=[]
for n in names:
 a,b=load(n,'chrome'),load(n)
 assert a.size==b.size==(1600,968)
 d=np.asarray(ImageChops.difference(a,b))
 table.append(f'|{n}|{d.mean():.3f}|{(d.max(axis=2)>8).mean()*100:.2f}%|')
 pairs.extend([a,b])
 if len(pairs)>=8 or n==names[-1]:
  sheet(pairs,2,800,out/f'{names.index(n)//4+1:02}-pairs.jpg');pairs=[]
(out/'differences.md').write_text('Chrome on the left, Swift on the right. Full 2× RGB, including the corners. Each pixel contributes equally.\n\n'+'\n'.join(table)+'\n')
print('\n'.join(table))
crops=[]
for n,r in [('welcome',(144,130,656,187)),('voice',(200,182,600,350)),('agents',(150,95,650,335)),('tryHold',(182,170,450,277)),('juniperHeld',(140,330,270,415)),('pasted',(190,345,610,470)),('tryReplay',(210,90,590,380)),('drawReplay',(210,101,590,375)),('ready',(312,180,490,268))]:
 for kind in ['chrome','native']:
  tile=Image.new('RGB',(1024,580),'#171719')
  tile.paste(load(n,kind).crop(tuple(x*2 for x in r)))
  crops.append(tile)
sheet(crops,2,800,out/'crops.jpg')
if '--motion' in sys.argv:
 with tempfile.TemporaryDirectory() as temp:
  def render(n,t,from_=None):
   f=Path(temp)/'frame.png'
   subprocess.run([app,'--setup-state',n,'--png',f,'--at',str(t)]+(['--from',from_] if from_ else []),check=True)
   return Image.open(f).convert('RGB')
  for name,times in [('trySay',[0,.04,.09,.13,.29,.57,.85,1.13,1.41]),('receiving',[0,.03,.07,.12,.17,.22,.29,.35,.7]),('done',[0,.035,.07,.135,.245,.34,.44,.48,.6]),('ready',[0,.2,.36,.56,.76,.93,1.12,1.48,1.9])]:
   sheet([render(name,t) for t in times],3,480,out/f'motion-{name}.jpg')
  for i,group in enumerate([['drawAsk','drawHeld','drawReplay'],['juniperHold','juniperHeld','receiving','words','pasted','done'],['handsHold','handsHeld','handsLocked','handsStop','handsStopped']]):
   sheet([load(n) for n in group],2,500,out/f'motion-lesson{i}.jpg')
  steps=['welcome','mic','screen','keys','voice','agents','tryHold','tryReplay','drawAsk','drawReplay','bridge','juniperHold','handsHold','login','ready']
  for i,(a,b) in enumerate(zip(steps,steps[1:])):
   if b=='tryReplay':a='trySay'
   if b=='drawReplay':a='drawHeld'
   if b=='handsHold':a='done'
   if b=='login':a='handsStopped'
   sheet([load(a)]+[render(b,t,a) for t in [.05,.11,.16,.19,.24,.31,.6]]+[load(b)],3,360,out/f'motion-step{i:02}.jpg')
  subprocess.run([app,'--setup-state','ready','--at','.7','--flight','--png',temp],check=True)
  sheet([Image.open(f).convert('RGB') for f in sorted(Path(temp).glob("flight-*.png"))],3,480,out/'motion-flight.jpg')
samples=[('welcome',400,262),('welcome',55,72),('tryHold',210,203),('trySay',210,203),('juniperHeld',160,340),('handsHeld',260,255),('ready',326,210)]
with (out/'samples.md').open('w') as file:
 print('|State|Point|Chrome sRGB|Swift sRGB|\n|---|---|---|---|',file=file)
 for n,x,y in samples:
  colors=['#%02X%02X%02X'%load(n,k).getpixel((2*x,2*y)) for k in ['chrome','native']]
  print(f'|{n}|{x}, {y}|{colors[0]}|{colors[1]}|',file=file)
