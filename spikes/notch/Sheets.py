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
        return self.raw(i)

    def raw(self, i):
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
    sheet(k, lambda t: a.read(t).crop((200, 0, 600, h)), beats if k != "open" else [0, 42, 58, 75, 92, 117, 151, 306, 420])
sheet("drop", lambda t: b.read(t).crop((0, 0, 400, 72)), beats)
# One row for each raw arrival. A blank cell means no new buffer.
start = events["cross"]
def indices(m):
    lo = bisect.bisect_left(m.times,start)
    return range(max(0,lo-4),min(len(m.times),lo+5,bisect.bisect_right(m.times,start+.12)))
order = sorted((m.times[i],j,i) for j,m in enumerate([b,a]) for i in indices(m))
out = Image.new("RGB",(934,len(order)*65+30),"#111820")
pen = ImageDraw.Draw(out)
pen.text((115,6),"External · consecutive complete buffers")
pen.text((522,6),"Built-in · consecutive complete buffers")
live=[True,False]
for r,(stamp,j,i) in enumerate(order):
    m=[b,a][j]
    left=200*j
    frame=m.raw(i).crop((left,0,left+400,59))
    live[j]=sum(max(frame.getpixel((x,19))) < 12 for x in range(30 if j else 122,95 if j else 190)) > 18
    pen.text((4,r*65+42),f"{(stamp-start)*1000:+.2f} ms  #{i}",fill="#b0c5db")
    out.paste(frame,(115+j*407,r*65+30))
    print("handoff",round((stamp-start)*1000,2),j,i,live)
    assert not all(live)
out.save("frames/cross.png")
out.thumbnail((720,960))
out.save(d/"cross.jpg",quality=95)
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


# The crop follows the 50% alpha point on the trail.
base=Image.open("frames/ink.png")
proof=Image.new("RGB",(base.width,base.height+182),"#111820")
proof.paste(base)
pen=ImageDraw.Draw(proof)
import math
for k,ms in enumerate([680,865,1050,1280]):
    t=events["ink"]+ms/1000
    u=min(.95,(ms-610)/640)
    x,y=round(190+420*u),round(320-56*math.sin(6.28*u))
    crop=ink.read(t).crop((x-42,y-19,x+42,y+19))
    proof.paste(crop.resize((336,152),Image.Resampling.NEAREST),(k*350,base.height))
    pen.text((k*350+6,base.height+155),f"{ms} ms   4×   ink only",fill="#b0c5db")
proof.save("frames/ink.png")
proof.thumbnail((980,620))
proof.save(d/"ink.jpg",quality=96)

space=Movie("space")
only=Movie("spaceInk")
t=only.times[-1]-.425
out=Image.new("RGB",(1224,440),"#111820")
for i,(label,m,at) in enumerate([("Recording",space,space.times[0]+.14),("Tray during recording",space,t),("Ink only",only,t)]):
    out.paste(m.read(at).crop((200,0,600,406)),(i*408,0))
    ImageDraw.Draw(out).text((i*408+8,411),label,fill="#b0c5db")
out.save("frames/space.png")
