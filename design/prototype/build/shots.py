from playwright.sync_api import sync_playwright
from pathlib import Path
import math,sys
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
Path(out).mkdir(parents=True,exist_ok=True)
p.on("request",lambda r:errors.append(r.url[:60]) if r.url.startswith("http") else None)
failures=[]
for w in [1100,728]:
 p.set_viewport_size({'width':w,'height':880})
 for f in sorted(Path('build/v').glob("*.html")):
  if len(sys.argv)>1 and f.stem not in sys.argv:continue
  if w==728 and f.stem not in ['hello','try','use','yes','draw','drawing','usepaste','lock0','usecopied','usedone','locked','set','agents','settings','transc']:continue
  p.goto(f.resolve().as_uri());wait(265 if f.stem in ['yes','usecopied','usedone','locked','lockdone','usetrace'] else 145)
  p.evaluate('document.fonts.ready')
  p.screenshot(path=out+f.stem+('-728' if w==728 else '')+'.png',clip={'x':0,'y':0,'width':w,'height':round(w/1.6)})
  if errors:print(f,errors,flush=True);failures.extend(errors);errors=[]
assert not failures,failures
print("Rendered",len(list(Path("build/v").glob("*.html"))),"states and selected 728px versions without console errors or external requests")
p.close();pw.stop()

