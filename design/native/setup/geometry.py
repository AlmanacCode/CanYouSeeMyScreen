"""Compile the frozen paths into material masks. No colour or altitude is baked in."""
from pathlib import Path
import base64,io,zlib
import numpy as np
from PIL import Image
from playwright.sync_api import sync_playwright
root=Path(__file__).resolve().parents[3]
source=(root/'design/prototype/index.html').read_text()
source=source[source.index('const drawScene='):source.index('/* ========== END FIRST LIGHT')]
expose="""return {clouds,grain,stars,waves,waveMask,table,far,middle,head,coast,rocks,right,face,foreground,near,meadow,foam,surf,strata,trunks,leaves,tips,scrub,blades,bent,flowers,path,ragged};"""
with sync_playwright() as pw:
 b=pw.chromium.launch(channel="chrome")
 p=b.new_page()
 p.evaluate('()=>{'+source[:source.index(' return function drawScene')]+expose+'})();window.g=drawScene}')
 def layer(code):
  data=p.evaluate("""()=>{let c=document.createElement('canvas');c.width=1600;c.height=1000;let q=c.getContext('2d')
  function fill(shape,id=255){q.fillStyle='rgb('+id+',0,0)';q.fill(shape)}
  with(g){"""+code+"""}return c.toDataURL()}""")
  return np.asarray(Image.open(io.BytesIO(base64.b64decode(data.split(',')[1]))).convert('RGBA'))
 def mask(code):return layer(code)[:,:,3]
 def material(code):return layer(code)[:,:,0]
 # Rasterise each categorical shape separately. Blending numeric material
 # IDs creates unrelated materials, including bright lamps on dark cliffs.
 geo=material("""
 const pixels=q.createImageData(c.width,c.height);
 q=q.canvas.getContext('2d',{willReadFrequently:true});
 fill=(shape,id)=>{
   q.clearRect(0,0,c.width,c.height);
   q.fill(shape);
   const coverage=q.getImageData(0,0,c.width,c.height).data;
   for(let i=3;i<coverage.length;i+=4)if(coverage[i]>=128){
     pixels.data[i-3]=id;
     pixels.data[i]=255;
   }
 };
[far,middle,head,coast].forEach((s,i)=>fill(s,i+1));for(let r of rocks)fill(r.p,5);
 [right,face].forEach((s,i)=>fill(s,i+6));
 fill(path(ragged([[-5,546],[53,553],[147,557],[209,565],[245,572],[306,582],[373,602],[383,620],[321,609],[242,621],[176,595],[71,610],[-5,617]],.77)),11);
 fill(path([[-5,547],[128,551],[229,571],[254,580],[325,585],[372,608],[294,593],[254,596],[205,581],[69,566],[-5,572]]),18);
 const roof=12,wall=13,tower=14,ink=15;
 fill(path([[123,531],[279,531],[279,580],[125,570]]),wall);fill(path([[123,531],[221,531],[221,578],[125,570]]),7);
 fill(path([[113,536],[138,513],[258,513],[289,537]]),roof);fill(path([[229,536],[258,515],[281,536]]),wall);
 const rect=(x,y,w,h,i)=>fill(path([[x,y],[x+w,y],[x+w,y+h],[x,y+h]]),i);
 rect(140,502,11,22,roof);fill(path([[192,443],[226,443],[241,576],[177,576]]),tower);
 for(let i=0;i<3;i++)rect(211,466+i*34,5,11,ink);
 for(let x of [140,160,250,265])rect(x,541,7,12,16);
 fill(path([[180,437],[238,437],[226,451],[192,451]]),roof);
 rect(194,410,30,29,roof);rect(198,413,22,17,17);
 for(let i=0;i<7;i++)rect(181+i*9,425,1.6,13,roof);
 rect(180,424,58,2,roof);rect(208,379,2,25,roof);fill(path([[188,411],[209,395],[230,411]]),roof);
 fill(path(ragged([[84,563],[129,566],[155,570],[174,569],[193,575],[215,577],[249,576],[288,579],[307,589],[183,585],[120,574]],.94)),11);
 [foreground,near,meadow].forEach((s,i)=>fill(s,i+8));
 q.putImageData(pixels,0,0);
 """)
 foliage=np.zeros_like(geo)
 for i in range(10):
  coverage=mask(f"fill([trunks,leaves,tips,...scrub,blades,bent,flowers][{i}])")
  foliage=np.where(coverage>12,((i+1)*16+coverage//16),foliage)
 detail=material("""strata.forEach((s,i)=>fill(s,i+1));for(let r of rocks)fill(r.top,5)""")
 water=layer("q.drawImage(waves,0,656)")
 wave=(water[:,:,3]//4)*2+(water[:,:,0]>100)
 reflection=mask("q.drawImage(waveMask,0,656)")//8
 foam=mask("fill(foam);fill(surf)")//16
 clouds=layer("q.drawImage(clouds,0,0)")
 cloud=(clouds[:,:,3]//16)*16+np.minimum(15,(255-clouds[:,:,0])//5)
 cloud[522:]=foliage[522:]
 foam[:522]=foliage[:522]
 grain=material("q.drawImage(grain,0,0)")[:200,:200]
 stars=layer("""for(let [x,y,r,k] of stars){q.fillStyle='rgb('+Math.round(k*40)+',0,0)';q.beginPath();q.arc(x,y,r,0,Math.PI*2);q.fill()}""")
 spark=layer("""for(let i=0;i<295;i++){let k=table[i];q.fillStyle='rgb('+(i%255)+',0,0)';q.fillRect(800+(table[i+400]*2-1)*(18+k*99),657+k*k*337,1+table[221+i]**3*(12+k*27),.55+table[221+i]*2.2*k)}""")
 b.close()
def pack(*arrays):return np.stack(arrays,axis=2).astype('uint8').tobytes()
raw=pack(geo,detail,wave,reflection)+pack(cloud,foam,stars[:,:,0]|spark[:,:,0],stars[:,:,3]|spark[:,:,3])+grain.tobytes()
data=zlib.compress(raw,9)[2:-4]
print(len(data))
(root/'Sources/Coast/Assets/FirstLight.bin').write_bytes(data)
