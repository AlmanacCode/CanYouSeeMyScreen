from pathlib import Path
from playwright.sync_api import sync_playwright
from PIL import Image
import io, json

d = Path(".build")
html = Path("../../design/prototype/index.html").read_text()
with sync_playwright() as pw:
    browser = pw.chromium.launch(channel="chrome", args=["--force-color-profile=srgb"])
    page = browser.new_page(
        viewport={"width": 960, "height": 416}, reduced_motion="reduce"
    )
    page.set_content(
        html.replace("/*BOOT*/", "Object.assign(window,{inks,chooseInk,art});")
    )
    page.evaluate("""()=>{
 const board=document.createElement('div')
 board.style='position:fixed;inset:0;background:black;z-index:100000'
 document.body.append(board)
 const fixtures=[
 '<div class="pill rec"><div class="in"></div></div>',
 '<div class="pill rec"><div class="recdot"></div></div>',
 '<div class="wave"><i></i></div>',
 '<div class="mini"><div class="recdot"></div></div>',
 '<div class="mini"><div class="wave"><i></i></div></div>',
 '<div class="holding"><div class="edge"></div></div>',
 '<div class="holding"><div class="cur"></div></div>',
 '<div class="holding"><div class="cur"></div></div>',
 '<canvas width="48" height="48"></canvas>',
 '<div class="keys"><div class="key"></div></div>',
 '<div class="deck"><div class="keys"><div class="key"></div></div></div>',
 '<div class="deck"><div class="keys"><div class="key hot"></div></div></div>',
 '<div class="holding"><div class="keys" data-hold><div class="key"></div></div></div>',
 '<div class="guide"><div id="cue"><div class="key"></div></div></div>',
 '<div id="settings"><div id="scut"><div class="key"></div></div></div>',
 '<div class="pill done"><div class="recdot"></div></div>',
 '<div class="tray"><div class="foot"><button></button></div></div>',
 '<div class="mini"><div class="hands" data-beat="1"><div data-lock><div class="key"></div></div></div></div>',
 '<div class="th"></div>',
 '<div class="swatch"></div>'
 ]
 Object.entries(inks).forEach(([name,color],row)=>{
 chooseInk(name)
 fixtures.forEach((fixture,col)=>{
 let cell=document.createElement('div')
 cell.style='position:absolute;overflow:hidden;background:black;width:48px;height:48px;font-size:16px;left:'+col*48+'px;top:'+row*52+'px;--draw:'+getComputedStyle(document.getElementById('display')).getPropertyValue('--draw')
 cell.innerHTML=fixture;board.append(cell)
 for (const node of cell.querySelectorAll('*')) node.style.cssText+=';position:absolute!important;inset:0!important;transform:none!important;mask:none!important;opacity:1!important;display:block!important;visibility:visible!important;width:48px!important;height:48px!important;padding:0!important;margin:0!important;animation:none!important;transition:none!important'
 if(col===8){let c=cell.firstChild.getContext('2d');c.strokeStyle=cell.style.getPropertyValue('--draw');c.lineWidth=10;c.beginPath();c.moveTo(0,24);c.lineTo(48,24);c.stroke()}
 if(col===18){let photo=document.createElement('div');photo.innerHTML=art('juniper');let ring=photo.querySelector('circle[r="27"]');cell.firstChild.style.background=ring.getAttribute('fill')}
 if(col===19)cell.firstChild.style.background=document.querySelector('#inks button[title="'+name+'"]').style.background
 })
 })
}""")
    reference = Image.open(
        io.BytesIO(page.screenshot(path=str(d / "chrome.png")))
    ).convert("RGB")
    browser.close()
roles = [
    "hardware",
    "dot",
    "wave",
    "replayDot",
    "replayWave",
    "edge",
    "ring",
    "fill",
    "stroke",
    "rest",
    "deck",
    "hot",
    "held",
    "guide",
    "settings",
    "copiedDot",
    "action",
    "lock",
    "thumbnailFill",
    "swatch",
]
proof = Image.new("RGB", (960, 416))
results = []
for i in range(8):

    def sample(name, x, y):
        return Image.open(d / (name + ".png")).convert("RGB").getpixel((x, y))

    def pill(mini, x):
        return sample(f"pill-{i}-{mini}", x, 19)

    def ink(x, y=32):
        return sample(f"ink-{i}", x, y)

    def key(k):
        return sample(f"keys-{i}", k * 64 + 30, 32)

    values = [
        pill("false", 200),
        pill("false", 50),
        pill("false", 332),
        pill("true", 50),
        pill("true", 332),
        ink(34, 1),
        ink(75),
        ink(95),
        ink(30),
        *[key(k) for k in range(6)],
        sample("copied", 49, 19),
        sample("panel", 68, 212),
        key(6),
        ink(159),
        ink(221),
    ]
    row = {}
    for j, (role, native) in enumerate(zip(roles, values)):
        chrome = reference.getpixel((48 * j + 24, 52 * i + (1 if j in [5, 6] else 24)))
        delta = max(abs(a - b) for a, b in zip(chrome, native))
        row[role] = dict(chrome=chrome, native=native, delta=delta)
        if delta > 1:
            print(i, role, chrome, native, delta)
        proof.paste(chrome, (48 * j, i * 52, 48 * j + 24, i * 52 + 48))
        proof.paste(native, (48 * j + 24, i * 52, 48 * j + 48, i * 52 + 48))
    results.append(row)
proof.save("frames/colours.png")
Path("frames/colours.json").write_text(json.dumps(results, indent=1) + "\n")
print("max RGB delta", [(k, max(row[k]["delta"] for row in results)) for k in roles])
# Isolate the remaining paints from glyph coverage, blur kernels and hover timing.
import re

lines = html.splitlines()


def css(n, pattern):
    return re.search(pattern, lines[n - 1])[1]


def opacity(n):
    return "rgb(255 255 255 / " + css(n, r"opacity:([.0-9]+)") + ")"


more = {
    "foreground": css(147, "color:(#[a-f0-9]+)"),
    "recordingGlow": css(154, "(rgba[^)]+[)])"),
    "panelShadow": css(159, "(rgba[^)]+[)])"),
    "stop": opacity(170),
    "detail": opacity(177),
    "metadata": opacity(185),
    "rowHover": css(182, "(rgba[^)]+[)])"),
    "actionHover": css(189, "(rgba[^)]+[)])"),
    "menuRecording": css(444, "color:(#[a-f0-9]+)"),
    "menuHover": css(442, "(rgba[^)]+[)])"),
    "keyBorder": css(603, "em (#[a-f0-9]+)}"),
    "deckText": css(500, "color:(#[a-f0-9]+)"),
    "deckBorder": css(500, "em (#[a-f0-9]+)}"),
    "hotText": css(505, "color:(#[a-f0-9]+)"),
    "heldText": css(621, "color:(#[a-f0-9]+)"),
    "button": css(591, "background:(#[a-f0-9]+)"),
    "titleShadow": css(593, "em (#[a-f0-9]+)"),
    "dotMinimum": "color-mix(in srgb,"
    + css(127, "--rec:(#[A-F0-9]+)")
    + " "
    + str(float(css(165, r"opacity:([.0-9]+)")) * 100)
    + "%,transparent)",
    "liveLock": css(127, "--rec:(#[A-F0-9]+)"),
}
with sync_playwright() as pw:
    b = pw.chromium.launch(channel="chrome", args=["--force-color-profile=srgb"])
    p = b.new_page(viewport={"width": 32 * len(more), "height": 32})
    p.set_content(
        '<body style="display:flex;margin:0;background:black">'
        + "".join(
            f'<div style="width:32px;height:32px;background:{v}"></div>'
            for v in more.values()
        )
    )
    chrome = Image.open(io.BytesIO(p.screenshot())).convert("RGB")
    b.close()
    native = Image.open(d / "roles.png").convert("RGB")
    rows = {}
    for i, name in enumerate(more):
        pos = (i * 32 + 16, 16)
        a, b = chrome.getpixel(pos), native.getpixel(pos)
        rows[name] = dict(
            chrome=a, native=b, delta=max(abs(x - y) for x, y in zip(a, b))
        )
    print({k: v["delta"] for k, v in rows.items()})
    Path("frames/roles.json").write_text(json.dumps(rows, indent=1) + "\n")
assert all(v["delta"] == 0 for row in [*results, rows] for v in row.values())
