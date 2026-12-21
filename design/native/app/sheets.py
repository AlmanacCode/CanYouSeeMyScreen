from pathlib import Path
from PIL import Image
import numpy as np
import os

os.chdir(Path(__file__).resolve().parent)
report = [
    "Chrome left, Swift right. Full 2× RGB. Tray and menu samples share the same desktop.",
    "",
    "|State|Mean absolute RGB error / 255|Pixels with any channel off by > 8|",
    "|---|---:|---:|",
]
for path in sorted(Path(".").glob("*-chrome.png")):
    name = path.name[:-11]
    a = Image.open(path).convert("RGB")
    b = Image.open(name + "-native.png")
    desktop = Path(name + "-desktop.png")
    if desktop.exists():
        b = Image.alpha_composite(Image.open(desktop).convert("RGBA"), b.convert("RGBA"))
    b = b.convert("RGB")
    assert a.size == b.size, name
    pair = Image.new("RGB", (a.width * 2, a.height))
    pair.paste(a)
    pair.paste(b, (a.width, 0))
    pair.save(name + ".jpg", quality=86, optimize=True)
    d = np.abs(
        np.array(pair.crop((0, 0, *a.size)), dtype=int)
        - np.array(pair.crop((a.width, 0, *pair.size)), dtype=int)
    )
    report.append(f"|{name}|{d.mean():.3f}|{(d.max(axis=2) > 8).mean():.2%}|")
Path("differences.md").write_text("\n".join(report) + "\n")
for motion in ["open", "close", "play", "section", "ink", "delete"]:
    frames = []
    for i in range(5):
        for source in ("reference", "native"):
            frame = Image.open(f"{motion}-{i}-{source}.png")
            if motion in ("open", "close") and source == "native":
                frame = Image.alpha_composite(
                    Image.open("background.png").convert("RGBA"), frame.convert("RGBA")
                )
            frame = frame.convert("RGB")
            frame.thumbnail((720, 445))
            frames.append(frame)
    w, h = frames[0].size
    result = Image.new("RGB", (w * 2, h * 5))
    for i, f in enumerate(frames):
        result.paste(f, (i % 2 * w, i // 2 * h))
    result.save("motion-" + motion + ".jpg", quality=86, optimize=True)
Image.open("conflict-native.png").convert("RGB").save(
    "conflict.jpg", quality=86, optimize=True
)

baseline = Image.open("rebind-chrome.png").convert("RGB")
rejected = Image.new("RGB", (baseline.width * 2, baseline.height))
rejected.paste(baseline)
rejected.paste(Image.open("rejected-native.png"), (baseline.width, 0))
rejected.save("rejected.jpg", quality=86, optimize=True)
