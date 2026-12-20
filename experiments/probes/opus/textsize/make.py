# Makes a 1920x1080 frame with random codes at several pixel sizes, plus crops.
# The answer key goes to key.json; the reader must not look at it before answering.
import json, random, secrets, sys
from PIL import Image, ImageDraw, ImageFont
out = sys.argv[1]; W=int(sys.argv[2]) if len(sys.argv)>2 else 1920; H=int(sys.argv[3]) if len(sys.argv)>3 else 1080
rng = random.Random(secrets.randbits(64))
alpha = "ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz0123456789"
sizes = [7, 8, 9, 10, 11, 12, 13, 14, 16, 18, 22]
img = Image.new("RGB", (W, H), (246, 246, 248))
d = ImageDraw.Draw(img)
font_path = "/System/Library/Fonts/HelveticaNeue.ttc"
key = {}
y = 40
for s in sizes:
    f = ImageFont.truetype(font_path, s)
    codes = ["".join(rng.choice(alpha) for _ in range(8)) for _ in range(3)]
    key[str(s)] = codes
    d.text((40, y), f"{s}px", font=ImageFont.truetype(font_path, 14), fill=(150, 0, 0))
    for i, c in enumerate(codes):
        # spread across the frame: left, middle, right
        d.text((140 + i * (W-300)//3, y), c, font=f, fill=(40, 40, 46))
    y += max(s * 2, 34) + 30
img.save(f"{out}/full.png")
img.crop((0, 0, 960, 540)).save(f"{out}/crop_960x540.png")
img.crop((0, 0, 960, 540)).resize((1920, 1080), Image.LANCZOS).save(f"{out}/crop_960x540_up2x.png")
json.dump(key, open(f"{out}/key.json", "w"))
print("done")
