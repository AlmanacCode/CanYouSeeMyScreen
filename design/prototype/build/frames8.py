from PIL import Image
from io import BytesIO
exec(open('build/test8.py').read().split('def play')[0])
out=Path('stills/r8')
def still(k):return Image.open(out/('1100-'+k+'.png')).convert('RGB')
def sheet(name,frames):
 result=Image.new("RGB",(3*556,3*350),'#151518')
 for i,frame in enumerate(frames):
  result.paste(frame.resize((550,344),Image.Resampling.LANCZOS),(i%3*556+3,i//3*350+3))
 result.save(out/(name+'.png'))
def shot():
 wait(80)
 return Image.open(BytesIO(p.screenshot(clip=p.locator('#display').bounding_box()))).convert('RGB')
p.set_content(Path('index.html').read_text().replace('/*BOOT*/','Object.assign(window,{go,S,setCount,practiceSite,offerPaste,todo});').replace('(performance.now()-S.dawnAt)/1000','window.progress??0'))
p.evaluate('go(10);S.alt=S.to')
wait(620)
frames=[]
for t in [0,.2,.36,.56,.76,.93,1.12,1.48,1.9]:
 p.evaluate('t=>window.progress=t',t)
 frames.append(shot())
sheet('celebration',frames)
p.evaluate("go(7);S.alt=S.to;setCount(8);practiceSite()");wait(500)
p.keyboard.down("Space");b=p.locator("#lasso").bounding_box();p.mouse.move(b["x"]+b["width"]*.95,b["y"]+b["height"]*.5)
p.evaluate("S.sayAt=Infinity;S.traced=true;document.querySelector('#lasso').classList.add('done');todo(4)")
wait(550)
def spoken(n):
 p.evaluate("n=>{S.sayAt=performance.now()-280*n;S.holdAt=S.sayAt-2900}",n)
 return shot()
sheet('instructions',[still('juniper-'+i) for i in ['hold','held','circle']]+[spoken(i) for i in range(5)]+[still('juniper-stop')])
p.evaluate("S.said=true;S.sayAt=0;todo(2)");p.keyboard.up('Space');wait(430)
p.keyboard.press('Meta+v');wait(220)
p.evaluate("""window.moves=[];const resize=document.querySelector('#sub6');resize.addEventListener('transitionrun',()=>{moves=resize.getAnimations();moves.forEach(a=>{a.pause();a.currentTime=0})})""")
p.keyboard.press('Enter')
p.wait_for_function('moves.length>0')
def size(t):
 p.evaluate('t=>moves.forEach(a=>a.currentTime=t)',t)
 return shot()
p.add_style_tag(content='.guide .advance{visibility:hidden}')
sheet('handoff',[still('copied'),still('pasted')]+[size(i) for i in [0,35,70,135,245,440]]+[still('done')])
assert not errors,errors
print('sheets ok')
pw.stop()
