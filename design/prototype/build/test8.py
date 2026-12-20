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
p.set_default_timeout(6500)

wait=p.wait_for_timeout
click=lambda s:p.locator(s).first.click()
def act(a):click('[data-act="'+a+'"]')
def snap(n):
 wait(380)
 if n.startswith(('try','draw','hands','settings','menubar')):return
 print(n,errors,flush=True);p.screenshot(path=out+n+'.png',clip=p.locator('#display').bounding_box())
def go(a):click('#tabs [data-go="'+a+'"]')

p.on('request',lambda r:errors.append(r.url[:60]) if not r.url.startswith(('data:','file:','blob:')) else None)
p.goto(Path("index.html").resolve().as_uri())
def see(q):p.locator(q).first.wait_for(state='visible')
def play(w):
 global out
 out='stills/r8/'+str(w)+'-'
 Path('stills/r8').mkdir(parents=True,exist_ok=True)
 p.set_viewport_size({'width':w,'height':850})
 p.emulate_media(reduced_motion='reduce' if w==728 else 'no-preference')
 p.reload()
 act('next');act('askMic')
 if w==1100:act('deny');act('micPane');act('flip')
 else:click('#sysw [data-act=next]')
 see('[data-act=askScreen]');snap('screen');act('askScreen');act('flip');see('[data-act=askKeys]')
 assert p.locator('#stage .key').count()==0
 act('askKeys');act('flip');see('.opt.on');assert p.locator('.opt.on').get_attribute('data-voice')=='wispr'
 if w==728:click('[data-voice=apple]')
 act('next');see('#cbtn')
 if w==728:
  click('#stage .agent:nth-child(2)');click('#stage .agent:nth-child(2)')
 act('connect');see('.deck');wait(440)
 if w==728:
  p.locator('.deck .key.hot').first.hover();p.mouse.down()
 else:p.keyboard.down('Space')
 see('#say');p.get_by_text('Let go to stop recording',exact=True).wait_for();snap('try-stop')
 if w==728:p.mouse.up()
 else:p.keyboard.up('Space')
 see('#play');wait(410);click('#play');click('#seek');wait(120);assert int(p.locator('#seek').input_value())>300
 p.mouse.click(24,100);snap('try-replay')
 act('next');see('.learn .deck');snap('draw-ask')
 assert not p.locator('#pad').count()
 if w==728:p.locator('.deck .key.hot').first.hover();p.mouse.down()
 else:p.keyboard.down('Space')
 see('#pad');snap('draw-held')
 g=p.locator('#pad').bounding_box()
 for i in range(41):
  u=i/40;v=1-u
  x=48*v**3+432*u*v*v+810*u*u*v+392*u**3
  y=99*v**3-219*u*v*v+666*u*u*v+47*u**3+4*math.sin(i*.36)
  p.mouse.move(g['x']+g['width']*x/440,g['y']+g['height']*y/148);wait(16)
  if i==19:snap('draw-tracing')
 assert 'Let go' in p.locator('#cue').inner_text()
 snap('draw-stop')
 if w==728:p.mouse.up()
 else:p.keyboard.up('Space')
 see('#play');wait(400)
 p.locator('#seek').click(position={'x':p.locator('#seek').bounding_box()['width']*.85,'y':4})
 p.mouse.click(24,100)
 snap('draw-replay')
 assert len(p.locator('.mini .stroke').get_attribute('d'))>100
 act('next');see('[data-act=next]:has-text("Try it")');snap('bridge');act('next')
 p.locator('#lasso').wait_for(state='attached');assert not p.locator('#lasso').is_visible();snap('juniper-hold')
 if w==728:
  p.locator('#sub6').hover();p.mouse.down()
 else:p.keyboard.down('Space')
 see('#lasso');snap('juniper-held');b=p.locator('#lasso').bounding_box()
 for i in range(51):
  if i==41:snap('juniper-circle')
  a=math.pi*i/25;p.mouse.move(b['x']+b['width']*(.5+.45*math.cos(a)),b['y']+b['height']*(.5+.417*math.sin(a)));wait(19)
 see('#lasso.done');see('#say');snap('juniper-circled');p.get_by_text('Let go to stop recording',exact=True).wait_for();snap('juniper-stop')
 assert p.locator('#lasso').evaluate('e=>getComputedStyle(e).opacity')=='0'
 if w==728:
  p.mouse.up();see('#box');assert 'Claude Code' in p.locator('.agentTitle').inner_text()
  snap('copied');click('.guide [data-act=paste]')
 else:p.keyboard.up('Space');see('#box');snap('copied');p.keyboard.press('Meta+v')
 see('#box .path');snap('pasted')
 assert p.evaluate("document.querySelector('.composer').getBoundingClientRect().bottom < document.querySelector('#setup').getBoundingClientRect().bottom")
 assert p.locator('#box').inner_text()=="Make this button bigger.\nHere's my screen recording:\n~/Movies/CanYouSeeMyScreen/2026-12-20-0941/"
 assert not p.locator('#sub6.big').count()
 if w==728:click('.guide [data-act=send]')
 else:p.keyboard.press('Enter')
 see('#sub6.big');see('.guide .advance');assert p.locator('.agentTitle .lg svg').count()==1
 snap('done');act('next');see('.hands');snap('hands-hold')
 if w==728:click('[data-lock]');see('.free');click('.hands [data-hold]')
 else:p.keyboard.down('Space');snap('hands-held');p.keyboard.press('Enter');see('.pill.locked');snap('hands-locked');p.keyboard.up('Space');see('.free');snap('hands-stop');p.keyboard.press('Space')
 snap('hands-stopped');act('next');see('.two');click('.two .second');see('.ready');snap('ready');act('finish');see('.v-notch');wait(400)
 p.locator('#pill').click(position={'x':18,'y':8});click('#tray [data-go=library]');click('.tile');snap('detail');act('closeLook');go('settings');snap('settings')
 assert p.locator('#voice').input_value()==('apple' if w==728 else 'wispr')
 assert 'on' not in p.locator('[aria-label="Open at login"]').get_attribute('class').split()
 for tab in ['recording','connections','storage','drawing']:click('[data-pane='+tab+']')
 click('[data-pane=storage]');act('folder');snap('storage');click('[data-pane=drawing]')
 for color in ['Red','Honey','Twilight blue','Teal']:
  click('#inks [title="'+color+'"]')
  assert p.locator('#ink-name').inner_text()==color
 p.locator('#sample').hover();see('#sample.touched')
 go('notch');p.keyboard.down('Space');wait(550)
 assert p.locator('#cur').evaluate("e=>getComputedStyle(e).borderColor")=='rgb(89, 180, 174)'
 p.keyboard.up('Space')
 for k in ['mic','reopen','empty','nonotch','lost','rebind']:
  click('#tabs [data-more]');click('#more [data-more='+k+']');wait(300)
  if k=='reopen':act('reopen');see('[data-act=askKeys]')
  if k=='empty':click('#pill');see('.nonerc')
  if k=='nonotch':snap('menubar');click('#mbi');see('.pill.open');click('#mbi');p.mouse.move(360,300);p.keyboard.down('Space');wait(550);snap('menubar-recording');p.keyboard.up('Space');see('#dbox.want');click('#dbox');see('#dbox.full .path');snap('notch-paste')
  if k=='lost':act('fixed')
  if k=='rebind':p.keyboard.press('Alt+s');see('#scut .keys')
 print('checked',w,errors,flush=True)
for w in (map(int,sys.argv[1:]) if sys.argv[1:] else [1100,728]):play(w)
assert not errors,errors
p.close();pw.stop()
