#!/usr/bin/env python3
"""Synthesise a realistic screen recording with voice, drawings, pointer,
clicks, keys, a flicker, scrolling and an app switch.

Usage: make_recording.py OUT_DIR SEED [--fps 30]

Writes:
  OUT_DIR/recording/          what the app would capture (video+audio and raw sidecars)
  OUT_DIR/paste.txt           what lands on the clipboard
  OUT_DIR/_key.json           hidden answers (the reader must not open this)
Details (ids, amounts, codes, rows) are random per seed, so the reader cannot
know them in advance.
"""
import json, math, os, random, subprocess, sys
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFont

HERE = Path(__file__).resolve().parent
SPEECH = HERE / "speech"
if not SPEECH.exists():  # built on first use from the shared fixture source
    import subprocess as _sp
    _sp.run(["swiftc", "-O", str(HERE.parents[2] / "fixtures" / "speech.swift"), "-o", str(SPEECH)], check=True)
VOICE = "com.apple.voice.compact.en-US.Samantha"
W, H = 1920, 1080
SANS = "/System/Library/Fonts/HelveticaNeue.ttc"
MONO = "/System/Library/Fonts/Menlo.ttc"
BLUE = (88, 104, 196)          # twilight blue drawing colour


def tilde(p):
    home = str(Path.home())
    p = str(Path(p).resolve())
    return "~" + p[len(home):] if p.startswith(home) else p


def font(size, mono=False, bold=False):
    return ImageFont.truetype(MONO if mono else SANS, size, index=1 if bold and not mono else 0)


# ---------------------------------------------------------------- data
COMPANIES = ["Northwind Traders", "Acme Robotics", "Bluebird Dental", "Kestrel Labs", "Harbor & Pine",
             "Orchid Studio", "Redwood Freight", "Lumen Analytics", "Copperline Inc", "Saltmarsh Foods",
             "Tidewater Group", "Quartz Legal", "Juniper Health", "Atlas Mechanical", "Fernhill Books",
             "Granite Bay Co", "Meridian Air", "Pebble Payments", "Wren & Co", "Cobalt Systems",
             "Silverleaf Farms", "Brightside HR", "Ironbark Tools", "Nimbus Cloud", "Oakridge Clinic",
             "Pioneer Print", "Riverstone Ltd", "Summit Gear", "Velvet Coffee", "Willow Media",
             "Ashford Partners", "Beacon Insure", "Cedar Point", "Delta Optics", "Evergreen Supply",
             "Foxglove Design", "Glacier Water", "Hollow Oak", "Indigo Labs", "Jasper Motors"]


def make_rows(rng):
    rows = []
    base = rng.randint(20000, 80000)
    for i, c in enumerate(rng.sample(COMPANIES, 40)):
        status = rng.choice(["Paid", "Paid", "Overdue", "Open", "Draft"])
        amt = rng.randint(1200, 1899000) / 100
        d1 = rng.randint(1, 28)
        rows.append(dict(id=f"INV-{base + i * rng.randint(3, 17)}", customer=c,
                         issued=f"Nov {d1:02d}", due=f"Dec {d1:02d}", amount=amt, status=status,
                         amount_text=f"${amt:,.2f}"))
    return rows


# ---------------------------------------------------------------- drawing helpers
def pill(d, x, y, text, colours):
    f = font(11)
    tw = d.textlength(text, font=f)
    d.rounded_rectangle([x, y, x + tw + 16, y + 20], radius=10, fill=colours[0])
    d.text((x + 8, y + 3), text, font=f, fill=colours[1])


STATUS_COL = {"Paid": ((223, 244, 230), (30, 120, 60)), "Overdue": ((252, 228, 228), (170, 40, 40)),
              "Open": ((228, 236, 252), (40, 80, 170)), "Draft": ((236, 236, 236), (90, 90, 90))}
COLS = [("Invoice", 0), ("Customer", 150), ("Issued", 400), ("Due", 500), ("Amount", 610), ("Status", 760)]
ROW_H = 36


def table_image(rows, hover=None):
    img = Image.new("RGB", (1000, max(TABLE_VIEW_H, len(rows) * ROW_H + 4)), "white")
    d = ImageDraw.Draw(img)
    f = font(13)
    for i, r in enumerate(rows):
        y = i * ROW_H
        if hover == i:
            d.rectangle([0, y, 1000, y + ROW_H], fill=(246, 247, 250))
        d.line([0, y + ROW_H - 1, 1000, y + ROW_H - 1], fill=(236, 236, 240))
        d.text((16, y + 11), r["id"], font=f, fill=(60, 60, 70))
        d.text((16 + 150, y + 11), r["customer"], font=f, fill=(30, 30, 35))
        d.text((16 + 400, y + 11), r["issued"], font=f, fill=(110, 110, 120))
        d.text((16 + 500, y + 11), r["due"], font=f, fill=(110, 110, 120))
        d.text((16 + 610, y + 11), r["amount_text"], font=f, fill=(30, 30, 35))
        pill(d, 16 + 760, y + 8, r["status"], STATUS_COL[r["status"]])
    return img


TABLE_X, TABLE_Y, TABLE_VIEW_H = 300, 380, 660
TABS = ["All", "Paid", "Overdue", "Open", "Draft"]


def tab_box(i):
    x = 300 + i * 96
    return (x, 214, x + 84, 244)


def browser_base(tab, count, total):
    img = Image.new("RGB", (W, H), (246, 246, 248))
    d = ImageDraw.Draw(img)
    # menu bar
    d.rectangle([0, 0, W, 24], fill=(236, 236, 238))
    d.text((14, 5), "  Safari   File   Edit   View   History   Bookmarks   Window   Help", font=font(13), fill=(20, 20, 20))
    d.text((W - 150, 5), "Tue 14:32", font=font(13), fill=(20, 20, 20))
    # browser chrome
    d.rectangle([0, 24, W, 76], fill=(232, 232, 236))
    for i, c in enumerate([(255, 95, 87), (254, 188, 46), (40, 200, 64)]):
        d.ellipse([16 + i * 20, 44, 28 + i * 20, 56], fill=c)
    d.rounded_rectangle([560, 36, 1360, 64], radius=8, fill=(255, 255, 255))
    d.text((580, 42), "app.ledgerline.io/invoices" + ("?status=" + tab.lower() if tab != "All" else ""), font=font(13), fill=(70, 70, 80))
    # sidebar
    d.rectangle([0, 76, 240, H], fill=(250, 250, 252))
    d.text((24, 100), "Ledgerline", font=font(20, bold=True), fill=(30, 30, 40))
    for i, s in enumerate(["Dashboard", "Invoices", "Customers", "Reports", "Settings"]):
        y = 150 + i * 36
        if s == "Invoices":
            d.rounded_rectangle([12, y - 6, 228, y + 24], radius=6, fill=(230, 233, 245))
        d.text((28, y), s, font=font(14), fill=(40, 40, 50))
    # header
    d.text((300, 110), "Invoices", font=font(28, bold=True), fill=(20, 20, 30))
    d.text((300, 152), f"Showing {count} invoices", font=font(13), fill=(110, 110, 120))
    for i, t in enumerate(TABS):
        x0, y0, x1, y1 = tab_box(i)
        if t == tab:
            d.rounded_rectangle([x0, y0, x1, y1], radius=6, fill=(30, 30, 40))
            d.text((x0 + 14, y0 + 8), t, font=font(13), fill="white")
        else:
            d.rounded_rectangle([x0, y0, x1, y1], radius=6, outline=(210, 210, 216), fill="white")
            d.text((x0 + 14, y0 + 8), t, font=font(13), fill=(50, 50, 60))
    # total card
    d.rounded_rectangle([1360, 100, 1860, 190], radius=10, fill="white", outline=(226, 226, 232))
    d.text((1384, 116), "Total of shown invoices", font=font(12), fill=(110, 110, 120))
    d.text((1384, 140), f"${total:,.2f}", font=font(26, bold=True), fill=(20, 20, 30))
    # table header
    d.rectangle([TABLE_X, 340, TABLE_X + 1000, TABLE_Y], fill=(250, 250, 252))
    for name, x in COLS:
        d.text((TABLE_X + 16 + x, 352), name.upper(), font=font(11), fill=(130, 130, 140))
    return img


def terminal_base(lines):
    img = Image.new("RGB", (W, H), (246, 246, 248))
    d = ImageDraw.Draw(img)
    d.rectangle([0, 0, W, 24], fill=(236, 236, 238))
    d.text((14, 5), "  Terminal   Shell   Edit   View   Window   Help", font=font(13), fill=(20, 20, 20))
    d.text((W - 150, 5), "Tue 14:33", font=font(13), fill=(20, 20, 20))
    d.rounded_rectangle([120, 60, 1800, 1040], radius=10, fill=(30, 31, 36))
    d.rectangle([120, 60, 1800, 92], fill=(52, 53, 58))
    d.text((860, 68), "ledgerline — npm run dev — 160×48", font=font(12), fill=(200, 200, 205))
    f = font(12, mono=True)
    for i, (txt, col) in enumerate(lines):
        d.text((140, 108 + i * 19), txt, font=f, fill=col)
    return img


def cursor(img, x, y):
    d = ImageDraw.Draw(img)
    pts = [(0, 0), (0, 22), (6, 17), (10, 26), (14, 24), (10, 16), (17, 16)]
    pts = [(x + px, y + py) for px, py in pts]
    d.polygon(pts, fill=(0, 0, 0), outline=(255, 255, 255))


def ellipse_points(cx, cy, rx, ry, rng, n=48, extra=0.15):
    a0 = rng.uniform(0, 2 * math.pi)
    pts = []
    for k in range(int(n * (1 + extra))):
        a = a0 + 2 * math.pi * k / n
        j = 1 + rng.uniform(-0.04, 0.04)
        pts.append((cx + rx * j * math.cos(a), cy + ry * j * math.sin(a)))
    return pts


# ---------------------------------------------------------------- audio
def synth(text, idx, tmp):
    (tmp / f"u{idx}.txt").write_text(text)
    out = subprocess.run([str(SPEECH), str(tmp / f"u{idx}.txt"), str(tmp / f"u{idx}.caf"), VOICE],
                         capture_output=True, text=True, check=True).stdout.split("\n")
    rate, bpf = 22050.0, 4
    words = []
    for line in out:
        p = line.split()
        if not p:
            continue
        if p[0] == "format":
            rate, bpf = float(p[1]), int(p[2])
        elif p[0] == "1":
            loc, ln, off = int(p[1]), int(p[2]), int(p[3])
            words.append((text[loc:loc + ln], off / bpf / rate))
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", str(tmp / f"u{idx}.caf"), "-f", "f32le", "-ac", "1",
                          "-ar", "22050", "-"], capture_output=True, check=True).stdout
    pcm = np.frombuffer(raw, dtype=np.float32)
    return pcm, words


# ---------------------------------------------------------------- scenario
def main():
    out = Path(sys.argv[1]); seed = int(sys.argv[2])
    fps = int(sys.argv[sys.argv.index("--fps") + 1]) if "--fps" in sys.argv else 30
    rng = random.Random(seed)
    rec = out / "recording"; tmp = out / "_tmp"
    rec.mkdir(parents=True, exist_ok=True); tmp.mkdir(exist_ok=True)

    rows = make_rows(rng)
    # choose rows: decoy (first circle) and target (corrected) both Paid with past due, near each other
    paid_idx = [i for i, r in enumerate(rows[:14]) if r["status"] == "Paid"]
    while len(paid_idx) < 2:
        k = rng.randrange(14); rows[k]["status"] = "Paid"; paid_idx = sorted(set(paid_idx + [k]))
    decoy, target = rng.sample(paid_idx, 2)
    # misformatted amount far down the list
    mis = rng.randint(24, 34)
    a = rows[mis]["amount"]; whole = int(a)
    rows[mis]["amount_text"] = f"${whole // 10:,}.{whole % 10}{int(round(a * 100)) % 100:02d}"[:12]
    rows[mis]["amount_text"] = "$" + f"{whole:,}".replace(",", "")[:-1] + "," + f"{whole:,}".replace(",", "")[-1] + f".{int(round(a*100))%100:02d}"
    overdue_rows = [r for r in rows if r["status"] == "Overdue"]
    total_all = sum(r["amount"] for r in rows)
    total_over = sum(r["amount"] for r in overdue_rows)
    err_code = f"E-{rng.randint(1000, 9999)}"
    field = rng.choice(["dueDate", "paidAt", "currency", "customerId"])
    line_no = rng.randint(20, 140); col_no = rng.randint(5, 40)
    fn_name = rng.choice(["formatStatus", "renderBadge", "statusFor", "toLabel"])

    # terminal log
    tl = [("> ledgerline@2.4.1 dev", (200, 200, 205)), ("> vite --port 5173", (200, 200, 205)), ("", (0, 0, 0)),
          ("  VITE v6.2.0  ready in 412 ms", (120, 200, 140)), ("  ➜  Local:   http://localhost:5173/", (200, 200, 205))]
    for k in range(18):
        tl.append((f"14:3{rng.randint(0, 2)}:{rng.randint(10, 59)} [hmr] update /src/invoices/{rng.choice(['Table', 'Row', 'Filters', 'Summary'])}.tsx", (150, 150, 160)))
    err_line_index = len(tl)
    err_text = f"TypeError: Cannot read properties of undefined (reading '{field}')"
    tl += [(err_text, (240, 110, 110)),
           (f"    at {fn_name} (src/invoices/status.ts:{line_no}:{col_no})", (240, 110, 110)),
           ("    at InvoiceRow (src/invoices/Row.tsx:31:9)", (240, 110, 110)),
           ("    at renderWithHooks (node_modules/react-dom/cjs/react-dom.development.js:16305:18)", (160, 100, 100))]
    for k in range(6):
        tl.append((f"14:33:{rng.randint(10, 59)} [hmr] update /src/invoices/Summary.tsx", (150, 150, 160)))

    # ---- utterances (start time, text)
    U = [(0.6, "Okay, so this is the invoices page in Ledgerline."),
         (4.0, "This one here is showing paid, but it was never paid."),
         (8.6, "No, sorry, not that one. This one."),
         (12.4, "It should say overdue."),
         (15.4, "Then when I click this filter, look at the total at the top. It changes, and it doesn't add up."),
         (22.5, "Also, did you see that? Something flashed up in the corner for a second. What was that?"),
         (28.5, "And if I scroll down, this one, the amount is formatted wrong."),
         (35.5, "And in the terminal I get this error every time I open the page."),
         (41.5, "Can you fix those things?")]
    if "--vague" in sys.argv:   # same screen, voice that leans on the screen
        U = [(0.6, "Okay."),
             (4.0, "So this one's wrong."),
             (8.6, "No, not that. This."),
             (15.4, "And then this. Look at that number."),
             (28.5, "And this one too."),
             (35.5, "And this keeps happening."),
             (41.5, "Can you sort all of that out?")]
    sr = 22050
    dur = 46.0
    audio = np.zeros(int(dur * sr) + sr, dtype=np.float32)
    words = []
    for i, (t0, text) in enumerate(U):
        pcm, ws = synth(text, i, tmp)
        s = int(t0 * sr); audio[s:s + len(pcm)] += pcm[: len(audio) - s]
        ends = [w[1] for w in ws[1:]] + [len(pcm) / sr]
        for (wt, st), en in zip(ws, ends):
            words.append(dict(word=wt, start=round(t0 + st, 3), end=round(t0 + en, 3)))
    wav = tmp / "voice.f32"; audio.tofile(wav)

    # ---- timeline of screen state
    row_center = lambda i, scroll=0: (TABLE_X + 400, TABLE_Y + i * ROW_H + ROW_H // 2 - scroll)
    tab_overdue = tab_box(2); tab_all = tab_box(0)
    flick_t = round(rng.uniform(19.6, 21.0), 2); flick_len = 0.25
    scroll_target = (mis - 8) * ROW_H
    scroll_t0, scroll_t1 = 29.5, 31.5
    term_t = 35.0

    # pointer waypoints (t, x, y)
    dx, dy = row_center(decoy); tx, ty = row_center(target)
    oxy = ((tab_overdue[0] + tab_overdue[2]) // 2, (tab_overdue[1] + tab_overdue[3]) // 2)
    axy = ((tab_all[0] + tab_all[2]) // 2, (tab_all[1] + tab_all[3]) // 2)
    mx, my = TABLE_X + 16 + 640, TABLE_Y + 8 * ROW_H + ROW_H // 2
    term_err_y = 108 + err_line_index * 19 + 8
    wp = [(0, 960, 600), (1.5, 700, 300), (3.0, 1100, 500), (4.6, dx - 360, dy + 30), (5.6, dx - 360, dy + 30),
          (6.6, dx + 380, dy - 10), (8.8, tx - 360, ty + 30), (9.8, tx - 360, ty + 30), (10.8, tx + 380, ty - 10),
          (12.6, TABLE_X + 16 + 800, ty), (15.8, 1500, 300), (16.6, *oxy), (17.6, *oxy), (18.6, 1600, 150),
          (21.5, 1620, 160), (24.0, 1700, 110), (26.5, *axy), (27.2, *axy), (28.5, 900, 700), (31.6, 900, 700),
          (32.4, mx, my), (35.0, mx + 4, my + 2), (36.0, 700, 600), (37.5, 400, term_err_y), (40.5, 900, term_err_y + 4),
          (46, 960, 700)]

    def pointer_at(t):
        for (t0, x0, y0), (t1, x1, y1) in zip(wp, wp[1:]):
            if t0 <= t <= t1:
                u = (t - t0) / max(1e-6, t1 - t0); u = u * u * (3 - 2 * u)
                return x0 + (x1 - x0) * u, y0 + (y1 - y0) * u
        return wp[-1][1:]

    # strokes: decoy circle 5.0-6.4, target circle 9.2-10.6
    def stroke(t0, t1, cx, cy):
        pts = ellipse_points(cx, cy, 440, 30, rng)
        n = len(pts)
        return dict(start=t0, end=t1, points=[(round(x, 1), round(y, 1), round(t0 + (t1 - t0) * k / (n - 1), 3)) for k, (x, y) in enumerate(pts)])
    strokes = [stroke(5.0, 6.4, *row_center(decoy)), stroke(9.2, 10.6, *row_center(target))]
    # the second stroke under "This one" plus a little arrow pointing at status
    clicks = [dict(t=17.2, x=oxy[0], y=oxy[1], button="left"), dict(t=26.9, x=axy[0], y=axy[1], button="left")]
    keys = [dict(t=34.6, keys="cmd+tab")]
    scrolls = [dict(t0=scroll_t0, t1=scroll_t1, dy=scroll_target)]
    apps = [dict(t=0, app="Safari", window="Invoices — Ledgerline"), dict(t=term_t, app="Terminal", window="ledgerline — npm run dev — 160×48")]

    # ---- prerender
    cache = {}
    def base_for(t):
        if t >= term_t:
            key = "term"
            if key not in cache:
                cache[key] = terminal_base(tl)
            return cache[key], None
        if 17.25 <= t < 26.95:
            shown, tab = overdue_rows, "Overdue"
        else:
            shown, tab = rows, "All"
        scroll = 0
        if t >= scroll_t0:
            u = min(1, (t - scroll_t0) / (scroll_t1 - scroll_t0)); u = u * u * (3 - 2 * u)
            scroll = int(scroll_target * u)
        px, py = pointer_at(t)
        hover = None
        if TABLE_X <= px <= TABLE_X + 1000 and TABLE_Y <= py <= TABLE_Y + TABLE_VIEW_H:
            hover = int((py - TABLE_Y + scroll) // ROW_H)
            if hover >= len(shown):
                hover = None
        key = (tab, scroll, hover)
        if key not in cache:
            shown_total = sum(r["amount"] for r in shown) + (rows[decoy]["amount"] if tab == "Overdue" else 0)
            img = browser_base(tab, len(shown), shown_total).copy()
            ti = table_image(shown, hover)
            crop = ti.crop((0, scroll, 1000, scroll + TABLE_VIEW_H))
            img.paste(crop, (TABLE_X, TABLE_Y))
            if len(cache) > 400:
                cache.clear()
            cache[key] = img
        return cache[key], tab

    def toast(img):
        d = ImageDraw.Draw(img)
        d.rounded_rectangle([1500, 210, 1880, 262], radius=8, fill=(190, 40, 40))
        d.text((1516, 220), f"Sync failed ({err_code})", font=font(13, bold=True), fill="white")
        d.text((1516, 240), "Retrying in 30 s", font=font(11), fill=(255, 220, 220))

    n_frames = int(dur * fps)
    vid = tmp / "video.mp4"
    ff = subprocess.Popen(["ffmpeg", "-v", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{W}x{H}",
                           "-r", str(fps), "-i", "-", "-f", "f32le", "-ar", str(sr), "-ac", "1", "-i", str(wav),
                           "-c:v", "h264_videotoolbox", "-b:v", "6M", "-pix_fmt", "yuv420p", "-c:a", "aac", "-b:a", "96k",
                           "-shortest", "-movflags", "+faststart", str(rec / "recording.mp4")], stdin=subprocess.PIPE)
    fade = 2.5
    for f in range(n_frames):
        t = f / fps
        base, tab = base_for(t)
        img = base.copy()
        if flick_t <= t < flick_t + flick_len:
            toast(img)
        d = ImageDraw.Draw(img, "RGBA")
        for s in strokes:
            if t < s["start"] or t > s["end"] + fade:
                continue
            alpha = 255 if t <= s["end"] else int(255 * (1 - (t - s["end"]) / fade))
            pts = [(x, y) for x, y, pt in s["points"] if pt <= t]
            if len(pts) > 1:
                d.line(pts, fill=BLUE + (alpha,), width=5, joint="curve")
        cursor(img, *map(int, pointer_at(t)))
        ff.stdin.write(img.tobytes())
    ff.stdin.close(); ff.wait()

    # ---- sidecars the app could capture
    ptr = [dict(t=round(f / 60, 3), x=round(pointer_at(f / 60)[0], 1), y=round(pointer_at(f / 60)[1], 1)) for f in range(int(dur * 60))]
    raw = rec / "raw"; raw.mkdir(exist_ok=True)
    json.dump(words, open(raw / "words.json", "w"), indent=0)
    json.dump(strokes, open(raw / "strokes.json", "w"))
    json.dump(ptr, open(raw / "pointer.json", "w"))
    json.dump(dict(clicks=clicks, keys=keys, scrolls=scrolls, apps=apps, screen=dict(width=W, height=H, scale=1)),
              open(raw / "events.json", "w"), indent=1)
    transcript = " ".join(u[1] for u in U)
    (raw / "transcript.txt").write_text(transcript + "\n")
    (out / "paste.txt").write_text(f"{transcript}\n\nHere's my screen recording: {tilde(rec)}\n")
    key = dict(decoy=rows[decoy] | dict(index=decoy), target=rows[target] | dict(index=target),
               total_all=round(total_all, 2), total_overdue=round(total_over, 2), overdue_total_shown=round(total_over + rows[decoy]["amount"], 2), overdue_count=len(overdue_rows),
               flicker=dict(t=flick_t, len=flick_len, text=f"Sync failed ({err_code})"),
               misformatted=rows[mis] | dict(index=mis), terminal_error=[err_text, tl[err_line_index + 1][0].strip()])
    json.dump(key, open(out / "_key.json", "w"), indent=1)
    import shutil; shutil.rmtree(tmp)
    print("ok", tilde(rec))


if __name__ == "__main__":
    main()
