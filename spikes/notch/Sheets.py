from pathlib import Path
from PIL import Image, ImageDraw
import bisect

d = Path(".build")
events = {
    a: float(b) for a, b in (x.split() for x in (d / "events").read_text().splitlines())
}


class Movie:
    def __init__(self, key, w=800, h=740):
        self.file = (d / (key + ".bgra")).open("rb")
        self.times = list(map(float, (d / (key + ".times")).read_text().splitlines()))
        self.w, self.h = w, h

    def read(self, t):
        i = max(0, bisect.bisect_right(self.times, t) - 1)
        n = self.w * self.h * 4
        self.file.seek(i * n)
        img = Image.frombytes(
            "RGBa", (self.w, self.h), self.file.read(n), "raw", "BGRa"
        ).convert("RGBA")
        return Image.alpha_composite(
            Image.new("RGBA", img.size, "#334d66"), img
        ).convert("RGB")


a = Movie("native")
b = Movie("external", 400, 260)
ink = Movie("ink")


def top(t):
    return a.read(t).crop((200, 0, 600, 88))


def cross(t):
    out = Image.new("RGB", (400, 156), "#172535")
    out.paste(b.read(t).crop((0, 0, 400, 72)))
    out.paste(top(t), (0, 82))
    return out


def sheet(name, get, times, cols=3):
    pictures = [get(events[name] + ms / 1000) for ms in times]
    w, h = pictures[0].size
    out = Image.new("RGB", ((w + 8) * cols, (h + 27) * (len(times) // cols)), "#111820")
    pen = ImageDraw.Draw(out)
    for i, img in enumerate(pictures):
        x, y = (i % cols) * (w + 8), (i // cols) * (h + 27)
        out.paste(img, (x, y))
        pen.text((x + 4, y + h + 3), f"{times[i]} ms", fill="#b0c5db")
    out.save(f"frames/{name}.png")
    out.thumbnail((780, 560))
    out.save(d / (name + ".jpg"), quality=92)


beats = [0, 34, 51, 68, 86, 118, 151, 201, 306]
for k in ["record", "lock", "copy", "open", "close"]:
    h = {"copy": 116, "open": 250, "close": 250}.get(k, 64)
    sheet(k, lambda t: a.read(t).crop((200, 0, 600, h)), beats)
sheet("drop", lambda t: b.read(t).crop((0, 0, 400, 72)), beats)
sheet("cross", cross, [-98, -65, -32, 0, 17, 34, 51, 85, 118])
sheet(
    "ink",
    lambda t: ink.read(t).crop((170, 234, 630, 405)),
    [0, 140, 270, 450, 680, 865, 1050, 1280, 1610],
)
for k in ["transform", "warp", "minimize"]:
    sheet(
        k,
        lambda t: a.read(t).resize((400, 370)),
        [0, 52, 85, 118, 152, 185, 219, 252, 286, 337],
        5,
    )

# Compare the same elapsed times, top to bottom: perspective, Metal, Dock.
compare = Image.new("RGB", (5 * 326, 6 * 326), "#111820")
pen = ImageDraw.Draw(compare)
for row, (name, label) in enumerate(
    [
        ("transform", "Core Animation"),
        ("warp", "Metal"),
        ("minimize", "System minimize"),
    ]
):
    for i, ms in enumerate([0, 52, 85, 118, 152, 185, 219, 252, 286, 337]):
        frame = a.read(events[name] + ms / 1000).resize(
            (320, 296), Image.Resampling.LANCZOS
        )
        x, y = (i % 5) * 326, (row * 2 + i // 5) * 326
        compare.paste(frame, (x, y))
        pen.text((x + 6, y + 301), f"{label}   {ms} ms", fill="#b0c5db")
compare.save("frames/flights.png")
compare.thumbnail((680, 815))
compare.save(d / "flights.jpg", quality=92)
