from pathlib import Path
from playwright.sync_api import sync_playwright
from PIL import Image
import random
out=Path('../logo')
glyph='''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 20 20" fill="currentColor"><path fill-rule="evenodd" d="M9 1h2v1.3L15 5H5l4-2.7zM6 6h8v4h2l-2.6 2 1.2 7H5.4l1.2-7L4 10h2zm2 1.4v2.5h4V7.4zm1 6v3h2v-3zM.5 5.5 5 7v1L.5 9.5zm19 0V9.5L15 8V7z"/></svg>'''
(out/'menubar.svg').write_text(glyph)
def scene(tiny):
 random.seed(7)
 stars=''.join(f'<circle cx="{random.randrange(83,336)}" cy="{random.randrange(301,439)}" r="{3 if tiny else random.choice([.7,1,1.4,2])}" opacity="{random.randrange(18,57)/100}"/>' for i in range(5 if tiny else 39))
 detail='' if tiny else '''<path d="M211 466h5v11h-5zM211 500h5v11h-5zM211 534h5v11h-5z"/><path d="M209 379v21M180 425h58M182 425v13m9-13v13m9-13v13m9-13v13m9-13v13m9-13v13m9-13v13" stroke="#061727" stroke-width="2"/>'''
 windows='M139 540h13v16h-13zM253 540h13v16h-13z' if tiny else ''.join(f'M{x} 541h7v12h-7z' for x in [140,160,250,265])
 return f'''<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="33 258 352 352">
<defs>
<clipPath id="mask"><path id="rim" d="M157 292H261C350 292 351 320 351 382V486C351 548 350 576 261 576H157C68 576 67 548 67 486V382C67 320 68 292 157 292Z"/></clipPath>
<linearGradient id="sky" x2="0" y2="1"><stop stop-color="#0a2542"/><stop offset=".57" stop-color="#184065"/><stop offset="1" stop-color="#42617a"/></linearGradient>
<linearGradient id="wall"><stop stop-color="#081b30"/><stop offset=".46" stop-color="#365269"/><stop offset=".68" stop-color="#a5b5b8"/><stop offset="1" stop-color="#708b9a"/></linearGradient>
<linearGradient id="light"><stop stop-color="#fff1bb" stop-opacity=".62"/><stop offset="1" stop-color="#ffeebc" stop-opacity=".08"/></linearGradient>
<radialGradient id="glow"><stop stop-color="#fff"/><stop offset=".12" stop-color="#fff3bd" stop-opacity=".95"/><stop offset=".32" stop-color="#ffd685" stop-opacity=".54"/><stop offset="1" stop-color="#ffd992" stop-opacity="0"/></radialGradient>
</defs><g clip-path="url(#mask)" fill="#061727">
<path fill="url(#sky)" d="M60 290h300v300H60z"/><g fill="#deedff">{stars}</g>
<path fill="#1b354c" d="M60 454l48 9 27 3 50 27 41-4 42 8 61-10 34 6v90H60z"/>
<g transform="translate(0 -11)"><path fill="url(#light)" d="M211 412l150-22v58l-150-19z"/>
<path fill="#13293d" d="M123 531h156v49H123z"/><path fill="#547082" d="M229 535l29-21 21 19v46h-50z"/>
<path d="M113 536l25-23h120l31 24-31-20-29 19zM140 502h11v22h-11z"/>
<path fill="#ffcf78" d="{windows}"/>
<path fill="url(#wall)" d="M192 443h34l15 133h-64z"/>
<path d="M180 437h58l-12 14h-34zM194 410h30v29h-30zM188 411l21-16 21 16z"/>
{detail}<circle fill="url(#glow)" cx="209" cy="421" r="85" opacity=".50"/><circle fill="url(#glow)" cx="209" cy="421" r="31" opacity=".84"/>
<path fill="#fffbe1" d="M{193 if tiny else 198} 413h{32 if tiny else 22}v17h-{32 if tiny else 22}z"/>
<path d="M60 544l19 2 9-23-20 8-5-6 13-7-10-1-5-11 16 2 6-6 10 4 14-5 11 7-10 3 3 4-16 2-10 31 31 6 47 3 39 7 63-2 36 4-8-14-19-2 7-6-5-3 17-2 9-6 11 3 10-4 14 8-9 3 5 6-27-1 9 17 46-6v55H60z"/>
</g></g><use href="#rim" fill="none" stroke="#fff" stroke-opacity=".14" stroke-width="1.1"/></svg>'''
with sync_playwright() as pw:
 b=pw.chromium.launch(channel='chrome')
 p=b.new_page()
 sizes=[16,32,64,128,256,512,1024]
 for n in sizes:
  svg=scene(n<=32)
  (out/('app-icon-small.svg' if n<=32 else 'app-icon.svg')).write_text(svg)
  k=1024//n
  p.set_viewport_size(dict(width=n*k,height=n*k))
  p.set_content('<!doctype html><style>html,body{width:100%;height:100%}svg{display:block}body{margin:0}svg{width:100%;height:100%}</style>'+svg)
  path=out/f'app-icon-{n}.png'
  p.screenshot(path=path,omit_background=True)
  if k>1:Image.open(path).resize((n,n),Image.Resampling.LANCZOS).save(path)
 b.close()
sheet=Image.new('RGB',(2240,2160),'#f6f6f7')
sheet.paste('#1a1a1c',(0,1080,2240,2160))
for y in [540,1620]:
 x=64
 for n in sizes:
  im=Image.open(out/f'app-icon-{n}.png')
  sheet.paste(im,(x,y-n//2),im);x+=n+18
sheet.save(out/'logo-sheet.png')
