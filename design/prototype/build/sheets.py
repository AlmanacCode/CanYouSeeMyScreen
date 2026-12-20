from playwright.sync_api import sync_playwright
from pathlib import Path
import math,sys
from PIL import Image
pw=sync_playwright().start()
browser=pw.chromium.launch(channel="chrome",args=["--disable-background-networking"])
p=browser.new_page(viewport={'width':1100,'height':880})
errors=[]
p.on("pageerror",lambda e: errors.append(str(e)))
p.on("console",lambda e: errors.append(e.text) if e.type=='error' else None)
p.route('http*/**',lambda r:r.abort())
p.set_default_timeout(3500)
p.goto(Path("index.html").resolve().as_uri())
wait=p.wait_for_timeout
click=lambda s:p.locator(s).first.click()
def act(a):click('[data-act="'+a+'"]')
def snap(n):
 wait(350);p.locator('#display').screenshot(path=out+n+'.png')
def go(a):click('#tabs [data-go="'+a+'"]')

out='stills/r6/'
p.set_viewport_size({'width':1148,'height':1272})
p.wait_for_selector(".welcome")
p.evaluate("""icon=>{


 document.querySelector('.proto').style.display='none';
 let root=document.createElement('div');document.body.append(root);
 root.innerHTML=['#f3f5f5','#081827'].map((c,i)=>`<section style="display:flex;justify-content:space-between;padding:52px;box-sizing:border-box;height:636px;background:${c};color:${i?'#f3f5f5':'#081827'}">${[16,32,64,128,512].map(w=>`<div style="display:grid;grid-template-rows:512px auto;justify-items:center;align-items:center;gap:18px;font:500 16px Host"><div style="font-size:${typeof w==='number'?w:512}px">${icon}</div>${typeof w==='number'?w+' px':w}</div>`).join('')}</section>`).join('');
 const style=document.createElement('style');style.textContent='section svg{display:block;width:1em!important;height:1em!important}';root.append(style);
}""",Path(out+"app-icon.svg").read_text())
p.screenshot(path=out+'logo-sheet.png')
p.goto('about:blank')
p.set_content('<style>body{margin:0}</style>'+Path(out+'app-icon.svg').read_text())
p.locator('svg').screenshot(path=out+'app-icon.png',omit_background=True)
sheet=Image.new('RGB',(3*560,3*382),'#f7f7f7')
from PIL import ImageDraw,ImageFont
for i in range(9):
 t=i*40; x=i%3*560;y=i//3*382
 a=Image.open(out+f'genie{t}.png');sheet.paste(a.resize((544,340)),(x+8,y+8));ImageDraw.Draw(sheet).text((x+10,y+354),str(t)+' ms',fill='#15293b',font=ImageFont.load_default(size=15))
sheet.save(out+'notch-frames.png')
assert not errors,errors
p.close();pw.stop()
