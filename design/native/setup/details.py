"""Compare the marked 2x regions with the approved art and pass two."""
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

root = Path(__file__).parent
regions = [
    ('welcome', 'Cliff and lighthouse', (0, 368, 640, 650)),
    ('screen', 'Screen permission', (0, 476, 640, 635)),
    ('voice', 'Headline', (480, 188, 1120, 282)),
    ('voice', 'Wispr Flow', (500, 370, 1140, 546)),
    ('apple', 'Apple Speech', (500, 550, 1140, 686)),
    ('agents', 'Selected agent', (254, 322, 894, 442)),
    ('agents', 'Unavailable agent', (254, 546, 894, 666)),
]
font = ImageFont.truetype('Sources/Coast/Assets/Host.ttf', 19)
sheet = Image.new('RGB', (3 * 648, 50 + sum(b[3] - b[1] + 40 for _, _, b in regions)), '#18212b')
draw = ImageDraw.Draw(sheet)
for i, title in enumerate(['Chrome', 'Previous native', 'Current native']):
    draw.text((i * 648 + 4, 8), title, 'white', font)
y = 46
for state, title, box in regions:
    old = Path(sys.argv[1]) / f'{state}-native.png'
    sources = [root / f'{state}-chrome.png', old, root / f'{state}-native.png']
    crops = [Image.open(src).convert('RGB').crop(box) for src in sources]
    for i, crop in enumerate(crops):
        pixels = np.asarray(crop, dtype=np.int16)
        error = np.abs(pixels - np.asarray(crops[0])).mean()
        caption = title if not i else f'Mean absolute RGB error {error:.2f}'
        draw.text((i * 648 + 4, y), caption, '#d3dce6', font)
        sheet.paste(crop, (i * 648 + 4, y + 29))
    y += crops[0].height + 40
sheet.save(root / 'details.png')
