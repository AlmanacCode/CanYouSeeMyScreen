"""Sample real browser animations at fixed local times. No changes to the prototype."""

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
    content="""#display{position:fixed!important;left:0;top:0;width:952.38px!important;height:595.24px!important}#settings,#library{left:36px;top:50px;width:876px;height:518px;transform:none!important}"""
)
p.evaluate("document.fonts.ready")
click = lambda s: p.locator(s).first.evaluate("e=>e.click()")


def frames(name, selector, target, ms, clip):
    wait(480)
    p.evaluate(
        """([s,t])=>{const root=document.querySelector(s);document.querySelector(t).click();root.getBoundingClientRect();window.timelineItems=root.getAnimations({subtree:true});timelineItems.forEach(a=>a.pause())}""",
        [selector, target],
    )
    for i in range(5):
        p.evaluate("v=>timelineItems.forEach(a=>a.currentTime=v)", ms * i / 4)
        p.screenshot(path=out / f"{name}-{i}-reference.png", clip=clip)
    p.evaluate("timelineItems.forEach(a=>a.play())")
    print(name, p.evaluate("timelineItems.length"))


window = dict(x=36, y=50, width=876, height=518)
tray = dict(x=304, y=0, width=344, height=235)
go("notch")
wait(500)
hide = p.add_style_tag(content="#pill{visibility:hidden!important}")
p.screenshot(path=out / "background.png", clip=tray)
hide.evaluate("e=>e.remove()")
frames("open", "#pill", "#pill", 280, tray)
frames("close", "#pill", "#pill", 280, tray)
go("library")
frames("play", "#library", ".tile", 300, window)
act("closeLook")
go("settings")
frames("section", "#settings", "[data-pane=drawing]", 160, window)
frames("ink", "#settings", "#inks button:nth-child(2)", 1450, window)
click("[data-pane=storage]")
frames("delete", "#settings", "[data-act=emptyDemo]", 160, window)
assert not errors, errors
browser.close()
