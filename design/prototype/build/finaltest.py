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

p.on("request",lambda r:errors.append(r.url[:60]) if r.url.startswith("http") else None)
def see(q):p.locator(q).first.wait_for(state='visible')
def play(w):
 p.set_viewport_size({'width':w,'height':850})
 p.emulate_media(reduced_motion='reduce' if w==728 else 'no-preference')
 p.reload()
 act('next');act('askMic')
 if w==1100:act('deny');act('micPane');act('flip')
 else:click('#sysw [data-act=next]')
 act('askScreen');act('flip');see('[data-act=askKeys]')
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
 see('#say');wait(800)
 if w==728:p.mouse.up()
 else:p.keyboard.up('Space')
 see('#play');wait(410);click('#play');click('#seek');wait(120);assert int(p.locator('#seek').input_value())>300
 act('next');see('#pad');wait(420)
 g=p.locator('#pad').bounding_box()
 p.mouse.move(g['x']+.1*g['width'],g['y']+.5*g['height'])
 if w==728:p.mouse.down()
 else:p.keyboard.down('Space')
 for i in range(25):
  p.mouse.move(g['x']+g['width']*(.1+.03*i),g['y']+g['height']*(.5+.24*math.sin(i*.5)));wait(21)
 see('#pad');assert 'Let go' in p.locator('#cue').inner_text()
 if w==728:p.mouse.up()
 else:p.keyboard.up('Space')
 see('#lasso');wait(410)
 if w==728:
  p.locator('#sub6').hover();p.mouse.down()
 else:p.keyboard.down('Space')
 b=p.locator('#lasso').bounding_box()
 for i in range(51):
  a=math.pi*i/25;p.mouse.move(b['x']+b['width']*(.5+.45*math.cos(a)),b['y']+b['height']*(.5+.417*math.sin(a)));wait(19)
 see('#lasso.done');p.get_by_text('Let go to copy your recording').wait_for()
 assert p.locator('#lasso').evaluate('e=>getComputedStyle(e).opacity')=='0'
 if w==728:
  p.mouse.up();see('#box.want');assert 'Claude Code' in p.locator('#box').inner_text()
  click('#box')
 else:p.keyboard.up('Space');see('#box.want');p.keyboard.press('Meta+v')
 see('.sent');assert '~/Movies/' in p.locator('.sent').inner_text()
 see('#sub6.big');see('#forward button');assert p.locator('.response .lg svg').count()==1
 act('next');see('.hands');wait(330)
 if w==728:click('[data-lock]');see('.free');click('.hands [data-hold]')
 else:p.keyboard.down('Space');wait(200);p.keyboard.press('Enter');see('.pill.locked');p.keyboard.up('Space');see('.free');p.keyboard.press('Space')
 act('next');see('.two');click('.two .second');act('finish');see('.v-notch');wait(400)
 p.locator('#pill').click(position={'x':18,'y':8});click('#tray [data-go=library]');click('.tile');act('closeLook');go('settings')
 assert p.locator('#voice').input_value()==('apple' if w==728 else 'wispr')
 assert 'on' not in p.locator('[aria-label="Open at login"]').get_attribute('class').split()
 for tab in ['recording','connections','storage','drawing']:click('[data-pane='+tab+']')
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
  if k=='nonotch':click('#mbi');see('.pill.open');click('#mbi');p.keyboard.down('Space');wait(600);p.keyboard.up('Space');click('#dbox')
  if k=='lost':act('fixed')
  if k=='rebind':p.keyboard.press('Alt+s');see('#scut .keys')
 print('checked',w,errors,flush=True)
play(728)
play(1100)
assert not errors,errors
p.close();pw.stop()
