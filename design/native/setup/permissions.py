"""Pair offscreen Swift Testing fixtures. No app or System Settings launch."""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

root = Path(__file__).resolve().parents[3]
source = root / '.build/access-art'
dest = Path(__file__).parent
font = ImageFont.truetype(str(root / 'Sources/Coast/Assets/Host.ttf'), 19)


def sheet(filename, pairs):
    width = 800
    height = 484
    result = Image.new('RGB', (2 * width + 36, len(pairs) * (height + 52) + 12), '#111920')
    draw = ImageDraw.Draw(result)
    for i, pair in enumerate(pairs):
        for j, state in enumerate(pair):
            im = Image.open(source / (state + '.png')).convert('RGBA')
            x, y = 12 + j * (width + 12), 12 + i * (height + 52)
            draw.text((x, y), state, '#CBD9E8', font)
            im.thumbnail((width, height), Image.Resampling.LANCZOS)
            result.paste(im, (x + (width - im.width)//2, y + 32 + (height - im.height)//2), im)
    result.save(dest / filename, quality=95, subsampling=0)


sheet('permissions.jpg', [('mic', 'micAllowed'), ('screen', 'screenAllowed'),
                           ('direct', 'directAllowed'), ('keys', 'keysAllowed')])
sheet('permission-recovery.jpg', [('refused', 'guideMic'), ('screen', 'guideMissing'),
                                    ('reopen', 'guideFound'), ('directRetry', 'lessonRetry')])
sheet('navigation.jpg', [('welcome', 'agents'), ('tryHold', 'ready')])
