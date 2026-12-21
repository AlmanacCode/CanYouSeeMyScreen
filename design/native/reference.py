"""Stage the frozen Chrome design at the size of Motion.Flight."""
from pathlib import Path
import os,sys,io
from PIL import Image
root=Path(__file__).resolve().parents[2]
os.chdir(root/'design/prototype')
outdir=root/'design/native/setup'
assets=root/'Sources/Coast/Assets'
export='--art' in sys.argv
exec(Path('build/test8.py').read_text().split('def play')[0].replace("browser.new_page(","browser.new_page(device_scale_factor=2,"))
html=Path("index.html").read_text().replace('/*BOOT*/','Object.assign(window,{S,go,permOff,reopenScreen,bridge,practiceSite,todo,startHold,teach,review,offerPaste,doPaste,submitExample,lock,freed,endHold,traceAt,inkAt});').replace('reduce?0:ms/1000','0').replace('(performance.now()-S.dawnAt)/1000','window.elapsed??10')
p.set_content(html)
p.add_style_tag(content="""#display{position:fixed!important;left:0;top:0;width:930.233px!important;height:581.395px!important}#setup{left:0;top:0;width:800px;height:484px;transform:none!important}#display>.scale>:not(#setup){display:none!important}*{transition:none!important;animation:none!important}""")
p.evaluate('document.fonts.ready')
def shot(dest):
 p.screenshot(path=dest,clip=dict(x=0,y=0,width=800,height=484))
def show(n,name,action='',after=''):
 p.evaluate(f'S.fresh=true;go({n});S.alt=S.to;')
 wait(65)
 if action:p.evaluate('S.fresh=true;'+action)
 wait(80)
 if after:p.evaluate(after)
 wait(80)
 print(name,p.evaluate("""()=>{const q='.name,.lede,.btn,.private,.t,.sub,.opt,.agent,.lesson,.deck,#cue,.instruction p,.learn,.paper,.browser,#sub6,#lasso,.composer,.agentTitle,#box,.response,.end,.key,.player,.mini,.pt,#psaid,.count,.lg';return [...document.querySelectorAll('#setup '+q.split(',').join(',#setup '))].filter(e=>!e.closest('.mini *')&&!e.closest('.deck .keys')&&e.offsetWidth).map(e=>{let r=e.getBoundingClientRect(),s=getComputedStyle(e);return [e.id||e.classList[0]||e.tagName,...[r.x,r.y,r.width,r.height,parseFloat(s.fontSize),s.fontWeight,parseFloat(s.letterSpacing)].map(x=>Math.round(x*10)/10)].join(' ')}).join('; ')}"""),flush=True)
 shot(outdir/(name+'-chrome.png'))
 if not export:return
 if name in ('welcome','mic','screen','keys','voice','agents','tryHold','tryReplay','drawAsk','bridge','juniperHold','handsHold','login','ready'):
  hide=p.add_style_tag(content='.stage>*,#count,.lights{visibility:hidden!important}#setup{border-radius:0!important;box-shadow:none!important}')
  shot(assets/('sky-'+name+'.png'))
  if name in ('agents','voice'):
   blur=p.add_style_tag(content='#setup::before{display:none!important}#setup::after{position:absolute;inset:0;content:"";backdrop-filter:blur(12px);border:none!important}')
   shot(assets/('frost-'+name+'.png'))
   blur.evaluate('e=>e.remove()')
  hide.evaluate('e=>e.remove()')
 if name in ('voice','agents','juniperHold','tryHold','drawHeld'):
  css=p.add_style_tag(content="""html,body,.proto,#display,#display>.scale,#setup,.stage{background:transparent!important;box-shadow:none!important}body *{visibility:hidden!important}.lg,.lg *,.browser,.browser *,.deck,.deck *,.paper,.paper *{visibility:visible!important}#lasso,#lasso *,#sub6,.deck .hot,.deck .hot *{visibility:hidden!important}.browser{box-shadow:none!important}""")
  for i,e in enumerate(p.locator('#stage .lg,#stage .browser,#stage .deck,#stage .paper').all()):
   e.screenshot(path=assets/(name+str(i)+'.png'),omit_background=True)
  css.evaluate('e=>e.remove()')
show(0,'welcome')
show(1,'mic')
show(1,'refused',"""permOff('Microphone','Turn it on in System Settings to record what you say.','micPane')""")
show(2,'screen')
show(2,'reopen','reopenScreen()')
show(3,'keys')
show(4,'voice')
show(4,'apple',"""document.querySelector('[data-voice=apple]').click()""")
show(5,'agents')
show(6,'tryHold')
show(6,'trySay','startHold();S.holdAt=Infinity')
show(6,'tryStop','startHold();S.holdAt=0')
show(6,'tryReplay',"startHold();todo(1);S.hold=false;review(2000,2,'0:02',false)",'S.play.paused=true;S.play.p=.5')
show(7,'drawAsk')
show(7,'drawHeld','startHold()')
trace="""for(let i=0;i<=NUM;i++){let u=i/40,v=1-u,r=document.querySelector('#pad').getBoundingClientRect();inkAt({clientX:r.x+r.width*(48*v**3+432*u*v*v+810*u*u*v+392*u**3)/440,clientY:r.y+r.height*(99*v**3-219*u*v*v+666*u*u*v+47*u**3)/148})}"""
for name,num in [('drawTracing',19),('drawStop',40),('drawReplay',40)]:
 show(7,name,'startHold();'+trace.replace('NUM',str(num))+("S.hold=false;review(2000,2,'0:02',true)" if name=='drawReplay' else ''),'S.play.paused=true;S.play.p=.85' if name=='drawReplay' else '')
show(7,'bridge','bridge()')
for i,name in enumerate(['juniperHold','juniperHeld','juniperCircle','juniperCircled','juniperStop','copied','pasted','done']):
 action=['','startHold()','startHold();for(let i=0;i<41;i++){let a=i*Math.PI/25,r=document.querySelector("#lasso").getBoundingClientRect();traceAt(r.x+r.width*(.5+.45*Math.cos(a)),r.y+r.height*(.5+.417*Math.sin(a)))}','todo(4)','todo(2)','S.phase=1;S.copied=true;offerPaste()','S.phase=1;S.copied=true;offerPaste();doPaste()','S.phase=1;S.copied=true;offerPaste();doPaste();submitExample()'][i]
 show(7,name,'bridge();S.fresh=true;practiceSite()',action)
 if name=='done':wait(510);shot(outdir/'done-chrome.png')
for name,action in zip(['handsHold','handsHeld','handsLocked','handsStop','handsStopped'],['','startHold()','startHold();lock()','startHold();lock();freed()','startHold();lock();freed();endHold()']):show(8,name,action)
show(9,'login')
show(10,'ready')
assert not errors,errors
browser.close();pw.stop()
