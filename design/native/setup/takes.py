"""Isolated recording folders for terminal tests, never record the user's desktop."""
from pathlib import Path
import json, tempfile, subprocess
def run(*args):
    subprocess.run(args,check=True)
for name,line in [('tryReplay','Can you see my screen?'),('drawReplay','Trace the dotted line.')]:
    draw=name=='drawReplay'
    target=Path(__file__).parent/'takes'/name
    target.mkdir(exist_ok=True,parents=True)
    with tempfile.TemporaryDirectory() as tmp:
        audio=Path(tmp)/'line.aiff'
        run('say','-o',audio,line)
        points=[]
        for i in range(24):
            t=i/12
            u=min(t/1.6,1)
            v=1-u
            x=165.6+468.8*(48*v**3+432*u*v**2+810*u*u*v+392*u**3)/440
            y=226.4+159.4*(99*v**3-219*u*v*v+666*u*u*v+47*u**3)/148
            points.append(dict(time=t,display=1,x=x if draw else 500+u*90,y=y if draw else 300,width=800,height=484))
            state=('drawTracing' if u<.8 else 'drawStop') if draw else ('trySay' if t<1.68 else 'tryStop')
            run('.build/debug/CanYouSeeMyScreen','--setup-state',state,'--at',str(t),'--trace',str(int(40*u)),'--png',f'{tmp}/{i}.png')
        run('ffmpeg','-loglevel','error','-y','-framerate','12','-i',tmp+'/%d.png','-i',audio,'-af','apad','-t','2','-c:v','libx264','-pix_fmt','yuv420p','-c:a','aac',target/'recording.mp4')
        for file,value in [('manifest',dict(date='2026-12-20T09:41:00Z',duration=2,width=1600,height=968)),('events',dict(pointer=points,clicks=[],keys=[],strokes=[])),('transcript',dict(text=line,words=[]))]:
            (target/(file+'.json')).write_text(json.dumps(value)+'\n')
