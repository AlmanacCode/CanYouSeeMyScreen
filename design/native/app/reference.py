from pathlib import Path
import os, sys

out = Path(__file__).resolve().parent
os.chdir(out.parents[1] / "prototype")
exec(
    Path("build/test8.py")
    .read_text()
    .split("def play")[0]
    .replace("browser.new_page(", "browser.new_page(device_scale_factor=2,")
)
p.set_content(Path("index.html").read_text())
p.add_style_tag(
    content="""#display{position:fixed!important;left:0;top:0;width:952.38px!important;height:595.24px!important}#settings,#library{left:36px;top:50px;width:876px;height:518px;transform:none!important}*{transition:none!important;animation:none!important}"""
)
p.evaluate("document.fonts.ready")


def shot(name, sel):
    wait(130)
    e = p.locator(sel).first
    print(
        name,
        e.evaluate(
            """e=>{let a=e.getBoundingClientRect();return [...e.querySelectorAll('h1,h2,h3,.r,.tb,.seg,button,.ag,.usage,.prefgroup,.key,.tile,.th,.at,.sheet,.side,p,small,#sample,.foot')].filter(x=>x.offsetWidth).map(x=>{let r=x.getBoundingClientRect();return (x.id||x.classList[0]||x.tagName)+' '+[r.x-a.x,r.y-a.y,r.width,r.height].map(Math.round).join(',')}).join(' ')}"""
        ),
        flush=True,
    )
    if sel in ("#pill","#mbi"):
        box=e.bounding_box()
        box["width"]=round(box["width"])
        box["height"]=round(box["height"])
        box["x"]=round(box["x"])
        box["y"]=round(box["y"])
        p.screenshot(path=out/(name+"-chrome.png"),clip=box)
        shade=p.add_style_tag(content=sel+"{visibility:hidden!important}")
        p.screenshot(path=out/(name+"-desktop.png"),clip=box)
        shade.evaluate("e=>e.remove()")
    else:
        e.screenshot(path=out / (name + "-chrome.png"))


click = lambda s: p.locator(s).first.evaluate("e=>e.click()")
go("library")
shot("library", "#library")
hide = p.add_style_tag(content=".tile .len{visibility:hidden!important}")
for i, e in enumerate(p.locator(".tile .th").all()):
    e.scroll_into_view_if_needed()
    box = e.bounding_box()
    p.screenshot(path=out / f"clip{i}.png", clip=dict(x=round(box["x"]), y=round(box["y"]), width=264, height=159))
hide.evaluate("e=>e.remove()")
p.evaluate('document.querySelector("#roll").scrollTop=0')
click(".tile")
shot("player", "#library")
print(p.evaluate("""()=>{let b=document.querySelector('#library').getBoundingClientRect();return [...document.querySelectorAll('.sheet *')].filter(x=>x.offsetWidth).map(x=>{let r=x.getBoundingClientRect();return [x.className, r.x-b.x, r.y-b.y, r.width, r.height]})}"""))
click("[data-act=closeLook]")
click("[data-s=size]")
shot("largest", "#library")
click("[data-s=date]")
click("#selbtn")
click(".tile")
shot("selection", "#library")
click("#selbtn")
go("settings")
for name in ["general", "recording", "connections", "storage", "drawing"]:
    click(f"[data-pane={name}]")
    if name == "drawing":
        for i, b in enumerate(p.locator("#inks button").all()):
            b.click()
            wait(1470)
            shot("drawing" + str(i), "#settings")
    else:
        shot(name, "#settings")
    if name == "storage":
        act("emptyDemo")
        shot("delete", "#settings")
        click("#storageNote button:last-child")
click("#inks button:first-child")
for k, sel in [
    ("rebind", "#settings"),
    ("empty", "#library"),
    ("nonotch", "#mbi"),
    ("lost", "#pill"),
]:
    click("#tabs [data-more]")
    click(f"#more [data-more={k}]")
    shot(k, sel)
    if k == "empty":
        click("#pill")
        shot("few", "#pill")
go("notch")
click("#pill")
shot("tray", "#pill")
click("#tabs [data-more]")
click("#more [data-more=nonotch]")
p.keyboard.down("Space")
wait(300)
shot("active", "#mbi")
p.keyboard.up("Space")
for state in ("mic","reopen"):
    click("#tabs [data-more]")
    click(f"#more [data-more={state}]")
    wait(300)
    assert p.locator("#setup").is_visible()
assert not errors,errors
browser.close()
