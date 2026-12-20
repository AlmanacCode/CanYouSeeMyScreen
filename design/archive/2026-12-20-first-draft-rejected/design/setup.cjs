const {Resvg}=require('@resvg/resvg-js'),fs=require('fs')
const ink='#191622',paper='#FAF8F2',lilac='#B7AFFE',red='#ff674e'
const rect=(x,y,w,h,r,c)=>'<rect x="'+x+'" y="'+y+'" width="'+w+'" height="'+h+'" rx="'+r+'" fill="'+c+'"/>'
const circle=(x,y,r,c)=>'<circle cx="'+x+'" cy="'+y+'" r="'+r+'" fill="'+c+'"/>'
const path=(d,c)=>'<path d="'+d+'" fill="'+c+'"/>'
const txt=(x,y,s,str,c=ink,w=500,a='start',f='Avenir Next')=>'<text x="'+x+'" y="'+y+'" font-family="'+f+'" font-size="'+s+'" text-anchor="'+a+'" font-weight="'+w+'" fill="'+c+'">'+str+'</text>'
const group=(x,y,z,v,alpha=1)=>'<g opacity="'+alpha+'" transform="translate('+x+' '+y+') scale('+z+')">'+v+'</g>'
const rep=(n,f)=>Array.from({length:n},(_,i)=>f(i)).join('')
const svg=(v,w=1280,h=720)=>'<svg xmlns="http://www.w3.org/2000/svg" width="'+w+'" height="'+h+'" viewBox="0 0 '+w+' '+h+'">'+v+'</svg>'
const logo='<defs><linearGradient id="tile" x2=".34" y2="1"><stop stop-color="#dcd9ff"/><stop offset=".56" stop-color="#b3a9ff"/><stop offset="1" stop-color="#8873e4"/></linearGradient></defs>'+rect(0,0,256,256,60,'url(#tile)')+path('M22 128Q128 -6 234 128Q128 262 22 128Z',ink)+circle(128,128,57,paper)+circle(131,127,38,ink)+path('M124 114L160 217L176 185L217 175Z',paper)+path('M139 133L161 198L173 179L197 173Z',ink)+circle(203,51,14,red)
const clamp=x=>Math.max(0,Math.min(1,x)), ease=x=>{x=clamp(x);return x*x*(3-2*x)}
const brand=group(47,36,.19,logo)+txt(113,69,25,'Can You See My Screen?',paper,650)+txt(1230,68,17,'DESIGN PREVIEW','#aaa5ba',700,'end')
const bg=rect(0,0,1280,720,0,ink)+brand
const render=(str)=>new Resvg(str,{font:{loadSystemFonts:false,fontFiles:['/System/Library/Fonts/Avenir Next.ttc','/System/Library/Fonts/Menlo.ttc','/System/Library/Fonts/Supplemental/Georgia.ttf']}}).render()
const cursor=(x,y,z=1)=>group(x,y,z,'<path d="M0 0L2 40L12 30L20 48L28 44L19 27L34 26Z" fill="#211c30" stroke="white" stroke-width="3" stroke-linejoin="round"/>')
function board(offset=0,active=true){
let v=rect(0,0,720,330,24,paper)+txt(35,55,27,'Inbox',ink,700)+txt(35,91,18,'Monday, December 21','#706e78')+rect(488,31,193,48,13,'#e6e2fa')+txt(508,62,20,'Newest first',ink,600)+path('M644 51h15l-7.5 8Z',ink)
for(let i=0;i<3;i++){let y=130+i*61;v+=rect(33,y-17,700,1,0,'#ddd9d4')+circle(52,y+13,17,[lilac,'#ffae82','#94d5be'][i])+txt(85,y+20,20,['Weekend plans','Your ticket to Kyoto','Studio visit'][i],ink,600)+txt(662,y+20,17,['9:41','9:23','8:55'][i],'#928b90',500,'end')}
if(active)v+=group(431,87+offset,1,rect(1,6,250,155,15,'#14132825')+rect(0,0,250,155,15,ink)+rect(9,9,232,44,9,'#423c57')+['Newest first','Oldest first','Unread first'].map((q,i)=>txt(22,39+45*i,21,q,paper)).join('')+circle(218,31,6,lilac))
return v
}
function video(t){
let u=t%9, second=t>=9, v=bg
let s=second?'See the jump between frames.':u<2?'Hold fn + Control.':u<6?'Show the problem as you explain it.':u<7?'Release to copy.':'Paste into your agent’s chat.'
if(second&&u>=4)s='Open one frame at full size.'
v+=txt(640,165,44,s,paper,700,'middle')
let scene=''
if(!second&&u<7){
let b=clamp((u-1)/1.45),off=32*Math.sin(Math.PI*clamp((u-2.7)/.4))
scene=group(280,225,1,board(off,u>=2.5))+cursor(520+366*ease(b),482-191*ease(b),1-.18*Math.sin(Math.PI*clamp((u-2.4)/.24)))
let c=u<6?circle(26,23,7,red)+txt(45,31,21,'0:0'+Math.floor(u),paper,650)+rep(11,i=>{let h=5+Math.abs(Math.sin(i*5+t*11))*22;return rect(142+6*i,23-h/2,3.8,h,2,'#ff7972')}):txt(111,31,21,'Copied',paper,700,'middle')
scene+=group(529,216,1,rect(0,0,222,46,19,'#08070e')+c,ease(u*4))
scene+=txt(640,632,27,u<2?'Start on the screen under your pointer.':'“When I open the sort menu, it jumps down and back up.”',lilac,550,'middle')
}else if(!second){
scene=group(161,280+20*(1-ease((u-7)*4)),1,rect(0,0,958,220,27,'#302c3e')+txt(36,48,19,'Message to your agent',lilac,650)+txt(36,100,27,'When I open the sort menu, it jumps down and back up.',paper)+txt(36,160,23,'Here’s my screen recording → /Users/me/Movies/CYSMS/7K3Q/clip.mp4','#cdcad6'),ease((u-7)*4))
scene+=txt(640,608,24,'Your words and one local file path.',lilac,550,'middle')
}else if(u<4){
scene=rep(6,i=>{let x=58+i%3*394,y=214+Math.floor(i/3)*201;return group(x,y,0.52,board([0,0,0,32,0,0][i],i>0)+rect(16,266,131,47,12,i===3?red:ink)+txt(81,300,30,(2.3+i*.2).toFixed(1)+' s',paper,700,'middle'),ease((u-.1*i)*3))})
scene+=txt(640,657,23,'cysms grid clip.mp4 --from 2.3 --to 3.3 --count 6',lilac,500,'middle','Menlo')
}else{
scene=group(280,222,1,board(32),ease((u-4)*4))+txt(640,635,24,'cysms frame clip.mp4 --at 2.9',lilac,500,'middle','Menlo')
if(u>5)scene+=group(1015,309,1,rect(0,0,8,32,5,red)+txt(26,28,23,'32 px lower',paper,600),ease((u-5)*3))
}
return svg(v+scene)
}

function setup(t){
let k=t<3.6?0:t<7.4?1:2
let a=[['Turn speech into text','Your Mac can transcribe your voice.','The first time, it downloads a language model.','Apple Speech','On this Mac','Use Apple Speech'],['Keep your Wispr shortcut','Wispr Flow uses fn + Control for Command Mode.','Try a different shortcut for screen recordings.','Record your screen','Option + Shift + R','Use this shortcut'],['Connect your agents','Install a skill so your agents know how to open a','recording, find a moment and inspect it frame by frame.','Codex   ·   Claude Code','2 selected','Install skill']][k]
let ok=t>10.3
let s=bg+group(192,124,1,rect(0,0,896,520,35,paper)+rep(3,i=>circle(38+i*22,34,7,['#ff6455','#ffbb53','#56c775'][i]))+rep(3,i=>rect(391+i*40,32,30,6,3,k>=i?'#7562ca':'#ddd9d8')))
let body=group(606,193,.265,logo)+txt(640,318,40,a[0],ink,700,'middle')+txt(640,366,24,a[1],ink,500,'middle')+txt(640,399,24,a[2],ink,500,'middle')+rect(302,439,676,69,17,'#e7e3f4')+txt(326,482,22,a[3],ink,600)+txt(953,482,22,a[4],'#554683',600,'end')+rect(499,548,282,58,17,ok?'#287b5c':ink)+txt(640,585,22,ok?'Skill installed':a[5],paper,600,'middle')
let u=t-[0,3.6,7.4][k], f=ease(u*3)
return svg(s+group(0,13*(1-f),1,body,f)+cursor(872-158*ease((u-1.7)/.9),494+88*ease((u-1.7)/.9),.85-.17*Math.sin(Math.PI*clamp((u-2.65)/.23)))+txt(640,690,19,'Setup example   /   Wispr Flow detected','#c1bdcb',500,'middle'))
}
for(let i=0;i<12*24;i++){let v=render(setup(i/24));let b=v.pixels;for(let k=0;k<b.length;)k+=fs.writeSync(1,b,k,b.length-k)}
