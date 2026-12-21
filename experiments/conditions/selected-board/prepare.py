"""Long-task rescue: put marked regions in one native-width image."""
import json
from pathlib import Path
import sys

from PIL import Image, ImageDraw, ImageFont

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "selected-v2"))
from prepare import grab, prepare

source, destination = map(Path, sys.argv[1:])
prepare(source, destination)
truth = json.loads((source / "truth.json").read_text())
movie = destination / "recording.mp4"
panels = []
for i, stroke in enumerate(truth["strokes"][:6], 1):
    y_values = [p["y"] for p in stroke["points"]]
    top, bottom = max(0, min(y_values) - 48), min(1080, max(y_values) + 57)
    time = stroke["end"] + .05
    whole = grab(movie, time)
    panels.append((f"s{i} at {time:.2f}s · video x=0, y={top}", whole.crop((0, top, 1920, bottom))))
if panels:
    bar = 30
    sheet = Image.new("RGB", (1920, sum(panel.height + bar for _, panel in panels)), "#142035")
    draw = ImageDraw.Draw(sheet)
    y = 0
    font = ImageFont.truetype("/System/Library/Fonts/Menlo.ttc", size=17)
    for label, panel in panels:
        draw.text((12, y + 6), label, font=font, fill="white")
        sheet.paste(panel, (0, y + bar))
        y += panel.height + bar
    sheet.save(destination / "marked-rows.png")
    readme = destination / "README.md"
    text = readme.read_text()
    readme.write_text(text.replace("## Selected frames", "Open `marked-rows.png` for the drawn targets at native width. Use the timeline and video for the unmarked requests.\n\n## Selected frames", 1))
