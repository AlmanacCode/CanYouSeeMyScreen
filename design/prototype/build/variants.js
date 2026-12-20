const fs=require("fs");const raw=fs.readFileSync("index.html","utf8");
const still=raw.replace("const reduce=matchMedia('(prefers-reduced-motion:reduce)').matches;","const reduce=true;const _st=window.setTimeout;window.setTimeout=(f,ms)=>_st(f,ms>0?(ms>3000?1e7:Math.min(ms,5)):0);")
 .replace("</style>","*{transition:none!important;animation:none!important}</style>");
const all="for(let i=0;i<24;i++)markSeg(i);";
const V={
 hello:``, screen:`S.step=2;`, transc:`S.step=4;`, agents:`S.step=5;`, try:`S.step=6;`,
 held:`S.step=6;_st(()=>{startHold();S.holdAt-=1050},120);`,
 yes:`S.step=6;_st(()=>{startHold();S.holdAt-=3000;S.trail=[{t:200,x:.42,y:.5},{t:1500,x:.61,y:.6},{t:2600,x:.66,y:.64}];endHold()},120);`,
 draw:`S.step=7;`,
 use:`S.step=7;S.learned=true;`,
 usetrace:`S.step=7;S.learned=true;_st(()=>{startHold();S.holdAt-=900;for(let i=0;i<13;i++)markSeg(i);const r=$("#lasso").getBoundingClientRect();place({clientX:r.left+.05*r.width,clientY:r.top+.5*r.height})},120);`,
 usecopied:`S.step=7;S.learned=true;_st(()=>{startHold();S.holdAt-=2500;${all}endHold()},120);`,
 usepaste:`S.step=7;S.learned=true;_st(()=>{startHold();S.holdAt-=2500;${all}endHold();_st(()=>{doPaste();timers.forEach(clearTimeout)},60)},120);`,
 usedone:`S.step=7;S.learned=true;_st(()=>{startHold();S.holdAt-=2500;${all}endHold();_st(()=>doPaste(),60)},120);`,
 lock0:`S.step=8;`,
 locked:`S.step=8;_st(()=>{startHold();S.holdAt-=4000;lock();freed()},120);`,
 lockdone:`S.step=8;_st(()=>{startHold();S.holdAt-=4000;lock();freed();endHold()},120);`,
 login:`S.step=9;`, set:`S.step=10;`,
 tip:`S.view="notch";_st(()=>tip(),0);`,
 tray:`S.view="notch";_st(()=>pill.className="pill open",0);`,
 look:`S.view="library";_st(()=>document.querySelector(".tile").click(),0);`,
 library:`S.view="library";`,
 drawing:`S.view="settings";_st(()=>preferences("drawing"),0);`,
 recording:`S.view="settings";_st(()=>preferences("recording"),0);`,
 storage:`S.view="settings";_st(()=>preferences("storage"),0);`,
 connections:`S.view="settings";_st(()=>preferences("connections"),0);`,
 settings:`S.view="settings";`,
 askmic:`S.step=1;_st(()=>ACT.askMic(),100);`, switch:`S.step=3;_st(()=>ACT.askKeys(),100);`,
 mic1:`S.step=1;`, keys3:`S.step=3;`,
 m_mic:`_st(()=>{$("#more").classList.add("on");more("mic")},0);`,
 m_reopen:`_st(()=>{$("#more").classList.add("on");more("reopen")},0);`,
 m_empty:`_st(()=>{$("#more").classList.add("on");more("empty")},0);`,
 m_emptytray:`_st(()=>{$("#more").classList.add("on");more("empty");openTray()},0);`,
 m_nonotch:`_st(()=>{$("#more").classList.add("on");more("nonotch")},0);`,
 m_nonotchrec:`_st(()=>{$("#more").classList.add("on");more("nonotch");startHold();S.holdAt-=3000},0);`,
 m_nonotchopen:`_st(()=>{$("#more").classList.add("on");more("nonotch");openTray()},0);`,
 m_lost:`_st(()=>{$("#more").classList.add("on");more("lost")},0);`,
 m_rebind:`_st(()=>{$("#more").classList.add("on");more("rebind")},0);`,
 m_rebind2:`_st(()=>{$("#more").classList.add("on");more("rebind");S.rebind.add("⌥");S.rebind.add("S");drawScut()},0);`
};
fs.rmSync("build/v",{recursive:true,force:true});fs.mkdirSync("build/v",{recursive:true});
for(const k in V)fs.writeFileSync("build/v/"+k+".html",still.replace("/*BOOT*/",V[k]));
// motion frames: the window going into the notch, paused at set times
const mot=raw.replace("if(reduce||!setup.animate)","if(!setup.animate)").replace("</style>","*{transition:none!important}</style>");
for(const t of [0,40,80,120,160,200,240,280,320]){
 const action=t===320?'setView("notch");tip()':`ACT.finish();setup.getAnimations().forEach(a=>{a.pause();a.currentTime=${t}});$(".dim").style.opacity=String(.62*(1-${t}/320))`;
 fs.writeFileSync("build/v/genie"+t+".html",mot.replace("/*BOOT*/",`S.step=10;S.alt=S.to=ALT[10];setTimeout(()=>{${action}},60);`));
}
console.log(Object.keys(V).join(" "));
