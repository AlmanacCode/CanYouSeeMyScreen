from pathlib import Path
from playwright.sync_api import sync_playwright
from fontTools.ttLib import TTFont
import io, re, base64

html = Path("../../design/prototype/index.html").read_text()
font = TTFont(
    io.BytesIO(base64.b64decode(re.search("woff2;base64,([a-zA-Z0-9+/=]+)", html)[1]))
)
font.flavor = None
font.save("Sources/Coast/Assets/Host.ttf")
with sync_playwright() as pw:
    b = pw.chromium.launch(channel="chrome")
    p = b.new_page(viewport={"width": 1100, "height": 880}, device_scale_factor=2)
    p.set_content(html.replace("/*BOOT*/", "Object.assign(window,{go,S,art});"))
    p.evaluate("go(10);S.alt=S.to")
    p.wait_for_timeout(600)
    p.add_style_tag(content="#setup>*:not(canvas){visibility:hidden!important}")
    p.locator("#scene").screenshot(path="Sources/Notch/Assets/Dawn.png")
    for k in ["juniper", "chart", "code"]:
        p.evaluate(
            "k=>document.body.innerHTML='<div class=th style=\\\"width:240px\\\">'+art(k)+'</div>'",
            k,
        )
        p.evaluate("""document.querySelector('circle[r="27"]')?.remove()""")
        p.locator(".th").screenshot(path="Sources/Notch/Assets/" + k + ".png")
