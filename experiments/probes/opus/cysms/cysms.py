#!/usr/bin/env python3
"""cysms prototype: help an agent read a Can You See My Screen? recording.

  cysms prepare REC          what the app would run when recording stops:
                             writes README.md, overview.png, data/moments.json
  cysms [REC]                print the timeline (README body). REC defaults to newest.
  cysms look REC WHEN [WHERE] one sharp image of a moment or time, text in it
        WHEN: 12.4 | m3 | s1 (drawing 1) | c1 (click 1) | f1 (flash 1) | x1 (change 1)
              join with + to stack the same area at several times: 13+21
        WHERE: full | x,y,w,h | auto (default: drawing, click or pointer area)
  cysms strip REC T0 T1 [WHERE] [--every S]  one region over time, labelled
  cysms find REC "TEXT"      times where TEXT is on screen (OCR)

Images go to REC/look/. Every command prints the image path and the text read
from it, so the agent can decide whether to open the image at all.
"""
import bisect, json, math, os, re, subprocess, sys, tempfile
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(os.path.expanduser("~/Movies/CanYouSeeMyScreen"))
OCR = Path(__file__).resolve().parent / "ocr"
if not OCR.exists():  # built on first use from ocr.swift beside this file
    subprocess.run(["swiftc", "-O", str(OCR.with_suffix(".swift")), "-o", str(OCR)], check=True)
LABEL = ImageFont.truetype("/System/Library/Fonts/Menlo.ttc", 18)
MAX_SIDE = 1920            # the smallest image limit measured across readers (Neon: 1920; Claude Code: 2576)
DEICTIC = {"this", "that", "here", "there", "these", "those"}


# ------------------------------------------------------------------ io
class Rec:
    def __init__(self, path):
        self.dir = Path(path).expanduser().resolve()
        if self.dir.is_file():
            self.dir = self.dir.parent
        self.video = self.dir / "recording.mp4"
        self.data = self.dir / ("data" if (self.dir / "data").exists() else "raw")
        j = lambda n, d=None: json.load(open(self.data / n)) if (self.data / n).exists() else d
        self.words = j("words.json", [])
        self.strokes = j("strokes.json", [])
        self.pointer = j("pointer.json", [])
        ev = j("events.json", {})
        self.clicks, self.keys = ev.get("clicks", []), ev.get("keys", [])
        self.scrolls, self.apps = ev.get("scrolls", []), ev.get("apps", [])
        tp = self.data / "transcript.txt"
        self.transcript = tp.read_text().strip() if tp.exists() else " ".join(w["word"] for w in self.words)
        p = json.loads(subprocess.run(["ffprobe", "-v", "error", "-select_streams", "v:0", "-show_entries",
                                       "stream=width,height,r_frame_rate:format=duration", "-of", "json",
                                       str(self.video)], capture_output=True, text=True).stdout)
        s = p["streams"][0]
        self.W, self.H = s["width"], s["height"]
        n, d = s["r_frame_rate"].split("/"); self.fps = float(n) / float(d)
        self.dur = float(p["format"]["duration"])
        self.out = self.dir / "look"; self.out.mkdir(exist_ok=True)

    def frame(self, t):
        t = max(0, min(self.dur - 1 / self.fps, t))
        raw = subprocess.run(["ffmpeg", "-v", "error", "-ss", f"{t:.3f}", "-i", str(self.video), "-frames:v", "1",
                              "-f", "rawvideo", "-pix_fmt", "rgb24", "-"], capture_output=True).stdout
        if len(raw) < self.W * self.H * 3:
            return self.frame(t - 0.5)
        return Image.frombytes("RGB", (self.W, self.H), raw)

    def small_frames(self, w=192):
        h = int(self.H * w / self.W)
        raw = subprocess.run(["ffmpeg", "-v", "error", "-i", str(self.video), "-vf", f"scale={w}:{h}:flags=area",
                              "-f", "rawvideo", "-pix_fmt", "gray", "-"], capture_output=True).stdout
        a = np.frombuffer(raw, np.uint8).reshape(-1, h, w).astype(np.int16)
        return a, w / self.W

    def pointer_at(self, t):
        if not self.pointer:
            return None
        if not hasattr(self, "_pt"):
            self._pt = [p["t"] for p in self.pointer]
        i = bisect.bisect_left(self._pt, t)
        if i == len(self._pt) or (i > 0 and t - self._pt[i - 1] < self._pt[i] - t):
            i -= 1
        return self.pointer[i]["x"], self.pointer[i]["y"]

    def app_at(self, t):
        cur = None
        for a in self.apps:
            if a["t"] <= t:
                cur = a
        return cur


def ocr(images):
    paths = []
    tmp = tempfile.mkdtemp(prefix="cysms_")
    for k, im in enumerate(images):
        p = f"{tmp}/{k}.png"; im.save(p); paths.append(p)
    out = subprocess.run([str(OCR)] + paths, capture_output=True, text=True).stdout.strip().split("\n")
    for p in paths:
        os.remove(p)
    os.rmdir(tmp)
    return [json.loads(l) if l else [] for l in out]


def text_in(boxes, region, pad=0, centre=False):
    x, y, w, h = region
    if centre:
        sel = [b for b in boxes if x <= b["x"] + b["w"] / 2 <= x + w and y <= b["y"] + b["h"] / 2 <= y + h]
    else:
        sel = [b for b in boxes if b["x"] + b["w"] > x - pad and b["x"] < x + w + pad and b["y"] + b["h"] > y - pad and b["y"] < y + h + pad]
    sel.sort(key=lambda b: (round((b["y"] + b["h"] / 2) / 12), b["x"]))
    lines, cur, cy = [], [], None
    for b in sel:
        yc = b["y"] + b["h"] / 2
        if cy is not None and abs(yc - cy) > 10:
            lines.append("  ".join(cur)); cur = []
        cur.append(b["t"]); cy = yc
    if cur:
        lines.append("  ".join(cur))
    return lines


def fmt(t):
    return f"{t:5.1f}s"


def box_str(b):
    return f"{int(b[0])},{int(b[1])},{int(b[2])},{int(b[3])}"


def clamp_box(b, W, H):
    x, y, w, h = b
    w, h = min(w, W), min(h, H)
    x, y = max(0, min(W - w, x)), max(0, min(H - h, y))
    return (int(x), int(y), int(w), int(h))


def stroke_box(s, pad=40):
    xs = [p[0] for p in s["points"]]; ys = [p[1] for p in s["points"]]
    return (min(xs) - pad, min(ys) - pad, max(xs) - min(xs) + 2 * pad, max(ys) - min(ys) + 2 * pad)


# ------------------------------------------------------------------ analysis
def sentences(rec):
    """Split the transcript into sentences and give each a time range from word timings."""
    sents = [s for s in re.split(r"(?<=[.!?])\s+", rec.transcript) if s.strip()]
    words = rec.words; i = 0; out = []
    norm = lambda s: re.sub(r"[^a-z0-9']", "", s.lower())
    for s in sents:
        toks = [norm(t) for t in s.split() if norm(t)]
        ws = []
        for tok in toks:
            while i < len(words) and norm(words[i]["word"]) != tok:
                i += 1
            if i < len(words):
                ws.append(words[i]); i += 1
        if ws:
            out.append(dict(text=s, start=ws[0]["start"], end=ws[-1]["end"], words=ws))
    return out


def changes(rec):
    """Find screen changes from a small grey copy of the video, ignoring the pointer and drawings.
    Returns (cuts, flashes): cuts are lasting changes, flashes are brief ones that went away."""
    a, sc = rec.small_frames()
    n, h, w = a.shape
    mask = np.ones((n, h, w), bool)
    for f in range(n):
        t = f / rec.fps
        p = rec.pointer_at(t)
        if p:
            x0, y0 = int((p[0] - 6) * sc), int((p[1] - 6) * sc)
            mask[f, max(0, y0):y0 + int(40 * sc) + 2, max(0, x0):x0 + int(30 * sc) + 2] = False
        for s in rec.strokes:
            if s["start"] - 0.1 <= t <= s["end"] + 3:
                x, y, bw, bh = stroke_box(s, 10)
                mask[f, max(0, int(y * sc)):int((y + bh) * sc) + 1, max(0, int(x * sc)):int((x + bw) * sc) + 1] = False
    diff = lambda i, j: (np.abs(a[i] - a[j]) > 18) & mask[i] & mask[j]
    cuts, flashes = [], []
    k = max(1, int(round(rec.fps * 0.6)))
    f = 1
    while f < n:
        d = diff(f, f - 1)
        if d.sum() >= 4:
            # does it come back? compare frame before change with frames up to 1 s later
            back = None
            for g in range(f + 1, min(n, f + int(rec.fps * 1.0))):
                if diff(g, f - 1).sum() < 2:
                    back = g; break
            ys, xs = np.nonzero(d)
            box = (xs.min() / sc, ys.min() / sc, (xs.max() - xs.min() + 1) / sc, (ys.max() - ys.min() + 1) / sc)
            if back:
                flashes.append(dict(start=f / rec.fps, end=back / rec.fps, box=box))
                f = back + 1; continue
            # lasting change: let it settle, merge with following frames of motion (scroll)
            g = f
            while g + 1 < n and diff(g + 1, g).sum() >= 4:
                g += 1
            dd = diff(g, f - 1); ys, xs = np.nonzero(dd) if dd.any() else (ys, xs)
            box = (xs.min() / sc, ys.min() / sc, (xs.max() - xs.min() + 1) / sc, (ys.max() - ys.min() + 1) / sc)
            cuts.append(dict(start=f / rec.fps, end=g / rec.fps, box=box, frac=round(float(dd.sum()) / dd.size, 3)))
            f = g + 1; continue
        f += 1
    def near_pointer(c, limit=100_000):
        x, y, w, h = c["box"]
        if w * h > limit:
            return False
        for tt in (c["start"] - 0.2, c["start"], c["end"]):
            p = rec.pointer_at(tt)
            if p and x - 250 < p[0] < x + w + 250 and y - 120 < p[1] < y + h + 120:
                return True
        return False
    known = [c for c in cuts if not near_pointer(c) or c["frac"] > 0.1 or
             any(s["t0"] - 0.3 <= c["start"] <= s["t1"] + 0.3 for s in rec.scrolls)]
    merged = []
    for c in known:
        if merged and c["start"] - merged[-1]["end"] < 0.3:
            m = merged[-1]; bx = m["box"]; cb = c["box"]
            x0, y0 = min(bx[0], cb[0]), min(bx[1], cb[1])
            x1, y1 = max(bx[0] + bx[2], cb[0] + cb[2]), max(bx[1] + bx[3], cb[1] + cb[3])
            m.update(end=c["end"], box=(x0, y0, x1 - x0, y1 - y0), frac=max(m["frac"], c["frac"]))
        else:
            merged.append(dict(c))
    flashes = [f for f in flashes if not near_pointer(f, 10_000)]
    return merged, flashes


def describe_cut(rec, c):
    frac = c["frac"]
    for s in rec.scrolls:
        if s["t0"] - 0.3 <= c["start"] <= s["t1"] + 0.3:
            return f"scrolled {int(s['dy'])} px"
    for a in rec.apps:
        if a["t"] and abs(a["t"] - c["start"]) < 0.5:
            return f"switched to {a['app']} ({a['window']})"
    x, y, w, h = c["box"]
    size = "most of the screen" if w * h > 0.4 * rec.W * rec.H else ("an area" if w * h > 40_000 else "a small spot")
    return f"{size} changed, {box_str(c['box'])}"


def prepare(rec):
    sents = sentences(rec)
    cuts, flashes = changes(rec)
    # frames to OCR: stroke ends, clicks (+0.4 s), flashes, deictic pointer positions, sentence ends
    want = {}
    for i, s in enumerate(rec.strokes, 1):
        want[f"s{i}"] = s["end"]
    for i, c in enumerate(rec.clicks, 1):
        want[f"c{i}"] = c["t"] + 0.5
    for i, fl in enumerate(flashes, 1):
        want[f"f{i}"] = (fl["start"] + fl["end"]) / 2
    for i, c in enumerate(cuts, 1):
        want[f"x{i}"] = c["end"] + 0.3
    for i, s in enumerate(sents, 1):
        want[f"m{i}"] = s["end"]
    # where the pointer rests after each pointing word (the screen may scroll under it first)
    busy = [(c["start"] - 0.1, c["end"] + 0.25) for c in cuts]
    rests = {}
    for i, sn in enumerate(sents):
        nxt = sents[i + 1]["start"] if i + 1 < len(sents) else rec.dur
        for k, w in enumerate(sn["words"]):
            if re.sub(r"[^a-z]", "", w["word"].lower()) not in DEICTIC:
                continue
            t0, t1 = w["start"], min(rec.dur - 0.1, max(w["start"] + 1.5, min(w["start"] + 5, nxt)))
            ts = [t0 + 0.1 * q for q in range(int((t1 - t0) / 0.1) + 1)]
            ts = [t for t in ts if not any(a <= t <= b for a, b in busy)]
            best, run = None, []
            for t in ts:
                p = rec.pointer_at(t)
                if run and (abs(p[0] - run[0][1][0]) > 8 or abs(p[1] - run[0][1][1]) > 8 or t - run[-1][0] > 0.15):
                    if not best or len(run) > len(best):
                        best = run
                    run = []
                run.append((t, p))
            if run and (not best or len(run) > len(best)):
                best = run
            if best and len(best) >= 3:
                tr = best[len(best) // 2][0]
                key = f"p{i}_{k}"
                rests[key] = dict(t=tr, a=best[0][0], b=best[-1][0], at=best[0][1])
                want[key] = tr
    # stable screens: the spans between lasting changes; OCR each once (plus flashes)
    edges = [0.0] + [c["start"] for c in cuts] + [rec.dur]
    ends = [0.0] + [c["end"] for c in cuts]
    spans = [(ends[k] + 0.2, edges[k + 1]) for k in range(len(edges) - 1) if edges[k + 1] - ends[k] > 0.3]
    for k, (a, b) in enumerate(spans):
        want[f"screen{k}"] = (a + b) / 2
    keys = list(want)
    frames = [rec.frame(want[k]) for k in keys]
    boxes = dict(zip(keys, ocr(frames)))
    fr = dict(zip(keys, frames))

    def owner(t):
        best = min(range(len(sents)), key=lambda k: 0 if sents[k]["start"] <= t <= sents[k]["end"] else
                   min(abs(t - sents[k]["start"]), abs(t - sents[k]["end"])))
        return best
    moments = []
    for i, s in enumerate(sents, 1):
        m = dict(id=f"m{i}", start=round(s["start"], 2), end=round(s["end"], 2), said=s["text"], events=[])
        mine = lambda t, _i=i - 1: owner(t) == _i
        app = rec.app_at(s["start"])
        m["app"] = f"{app['app']}: {app['window']}" if app else None
        for j, st in enumerate(rec.strokes, 1):
            if mine(st["start"]):
                b = clamp_box(stroke_box(st), rec.W, rec.H)
                m["events"].append(dict(kind="drawing", id=f"s{j}", t=st["start"], end=st["end"], box=b,
                                        text=text_in(boxes[f"s{j}"], stroke_box(st, 0), centre=True)))
        for j, c in enumerate(rec.clicks, 1):
            if mine(c["t"]):
                b = clamp_box((c["x"] - 150, c["y"] - 40, 300, 80), rec.W, rec.H)
                m["events"].append(dict(kind="click", id=f"c{j}", t=c["t"], at=(c["x"], c["y"]),
                                        text=text_in(boxes[f"c{j}"], (c["x"] - 60, c["y"] - 12, 120, 24))))
        for k in rec.keys:
            if mine(k["t"]):
                m["events"].append(dict(kind="keys", t=k["t"], keys=k["keys"]))
        for j, c in enumerate(cuts, 1):
            if mine(c["start"]):
                m["events"].append(dict(kind="change", id=f"x{j}", t=c["start"], end=c["end"], what=describe_cut(rec, c)))
        # pointer: where it rested after each pointing word
        for k, w in enumerate(s["words"]):
            r = rests.get(f"p{i - 1}_{k}")
            if r:
                p = r["at"]
                near = text_in(boxes[f"p{i - 1}_{k}"], (p[0] - 250, p[1] - 6, 700, 24))
                m["events"].append(dict(kind="pointer", t=w["start"], word=w["word"], at=(int(p[0]), int(p[1])),
                                        rest=(round(r["a"], 1), round(r["b"], 1)), text=near[:1]))
        m["events"].sort(key=lambda e: e["t"])
        moments.append(m)
    unspoken = []
    for j, fl in enumerate(flashes, 1):
        x, y, w, h = fl["box"]
        unspoken.append(dict(kind="flash", id=f"f{j}", t=round(fl["start"], 2), end=round(fl["end"], 2),
                             box=clamp_box((x - 10, y - 10, w + 20, h + 20), rec.W, rec.H),
                             text=text_in(boxes[f"f{j}"], fl["box"], 4)))
    data = dict(duration=rec.dur, size=[rec.W, rec.H], fps=rec.fps, moments=moments, flashes=unspoken,
                cuts=[dict(id=f"x{j}", start=round(c["start"], 2), end=round(c["end"], 2), what=describe_cut(rec, c))
                      for j, c in enumerate(cuts, 1)])
    screens = [dict(start=round(a, 2), end=round(b, 2), lines=text_in(boxes[f"screen{k}"], (0, 0, rec.W, rec.H)))
               for k, (a, b) in enumerate(spans)]
    screens += [dict(start=f["t"], end=f["end"], lines=f["text"]) for f in unspoken]
    (rec.data / "screens.json").write_text(json.dumps(sorted(screens, key=lambda x: x["start"]), indent=0))
    (rec.data / "moments.json").write_text(json.dumps(data, indent=1))
    overview(rec, data)
    (rec.dir / "README.md").write_text(readme(rec, data))
    return data


def overview(rec, data):
    """One image: a labelled frame for each moment, plus any flash. Story, not small text."""
    items = []
    for m in data["moments"]:
        t = m["end"]
        for e in m["events"]:
            if e["kind"] == "drawing":
                t = e["end"]
        items.append((m["id"], t, m["said"][:60]))
    for f in data["flashes"]:
        items.append((f["id"], (f["t"] + f["end"]) / 2, "brief flash, not mentioned by time"))
    items.sort(key=lambda x: x[1])
    cols = 3 if len(items) > 4 else 2
    tw = MAX_SIDE // cols; th = int(tw * rec.H / rec.W)
    rows = math.ceil(len(items) / cols)
    sheet = Image.new("RGB", (cols * tw, rows * (th + 30)), (20, 20, 24))
    d = ImageDraw.Draw(sheet)
    for k, (mid, t, cap) in enumerate(items):
        im = rec.frame(t).resize((tw - 6, th - 6), Image.LANCZOS)
        x, y = (k % cols) * tw, (k // cols) * (th + 30)
        sheet.paste(im, (x + 3, y + 30))
        d.text((x + 8, y + 5), f"{mid}  {t:.1f}s  {cap}", font=LABEL, fill=(240, 240, 240))
    sheet.save(rec.dir / "overview.png")


def tilde(p):
    h = os.path.expanduser("~")
    return "~" + str(p)[len(h):] if str(p).startswith(h) else str(p)


def readme(rec, data):
    rd = tilde(rec.dir)
    L = [f"# Screen recording, {rec.dur:.0f} seconds", "",
         "The person recorded their screen and voice to show you something. They may have drawn on the screen",
         "to point at things. Drawings are only hints: what they say and what the screen does carry the request.", "",
         "Files: `recording.mp4` (screen, drawings, pointer and voice), `overview.png` (one frame per moment, for the",
         "story; text in it is too small to read), `data/` (word timings, drawings, pointer, clicks, keys, moments).", "",
         "To read text, look at one moment at full size:", "",
         f"    cysms look {rd} m2          # or a time (12.4), a drawing (s1), a click (c1), a flash (f1)",
         f"    cysms strip {rd} 20 22      # one area over time, to catch something brief",
         f"    cysms find {rd} \"Error\"     # when some text was on screen", "",
         "Without cysms: `ffmpeg -ss 12.4 -i recording.mp4 -frames:v 1 frame.png`, then crop to the box given below.",
         "Boxes are x,y,width,height in video pixels. Text marked \"read by OCR\" can be wrong: check the image before quoting it.", "",
         "## What was said, and what happened", ""]
    for m in data["moments"]:
        L.append(f"**{m['id']}  {m['start']:.1f}–{m['end']:.1f}s**  \"{m['said']}\"")
        for e in m["events"]:
            if e["kind"] == "drawing":
                L.append(f"- {e['t']:.1f}s drew {e['id']} around {box_str(e['box'])}. Under it (read by OCR): {' / '.join(e['text']) or 'no text'}")
            elif e["kind"] == "click":
                L.append(f"- {e['t']:.1f}s clicked {e['id']} at {e['at'][0]:.0f},{e['at'][1]:.0f} on: {' / '.join(e['text']) or 'no text'}")
            elif e["kind"] == "keys":
                L.append(f"- {e['t']:.1f}s pressed {e['keys']}")
            elif e["kind"] == "change":
                L.append(f"- {e['t']:.1f}s {e['what']} ({e['id']})")
            elif e["kind"] == "pointer":
                L.append(f"- {e['t']:.1f}s said \"{e['word']}\"; pointer then rested at {e['at'][0]},{e['at'][1]}"
                         f" ({e['rest'][0]:.1f}–{e['rest'][1]:.1f}s)" + (f", on: {e['text'][0]}" if e["text"] else ""))
        L.append("")
    if data["flashes"]:
        L += ["## Brief changes nobody pointed at", ""]
        for f in data["flashes"]:
            L.append(f"- **{f['id']}** {f['t']:.2f}–{f['end']:.2f}s at {box_str(f['box'])}: {' / '.join(f['text']) or 'no text read'}")
        L.append("")
    apps = " → ".join(dict.fromkeys(a["app"] for a in rec.apps)) or "unknown"
    L += [f"Apps on screen: {apps}. Screen {rec.W}×{rec.H}, {rec.fps:.0f} fps.", ""]
    return "\n".join(L)


# ------------------------------------------------------------------ look / strip / find
def resolve_when(rec, when):
    data = json.loads((rec.data / "moments.json").read_text())
    w = when.lower()
    if re.fullmatch(r"[\d.]+", w):
        return float(w), None
    if w[0] == "s":
        s = rec.strokes[int(w[1:]) - 1]; return s["end"], ("stroke", s)
    if w[0] == "c":
        c = rec.clicks[int(w[1:]) - 1]; return c["t"] + 0.5, ("click", c)
    if w[0] == "f":
        f = data["flashes"][int(w[1:]) - 1]; return (f["t"] + f["end"]) / 2, ("box", f["box"])
    if w[0] == "x":
        c = data["cuts"][int(w[1:]) - 1]; return c["end"] + 0.3, None
    if w[0] == "m":
        m = data["moments"][int(w[1:]) - 1]
        for e in m["events"]:
            if e["kind"] == "drawing":
                return e["end"], ("stroke", rec.strokes[int(e["id"][1:]) - 1])
        for e in m["events"]:
            if e["kind"] == "click":
                return e["t"] + 0.5, ("click", rec.clicks[int(e["id"][1:]) - 1])
        # settled frame: sentence end, pointer where it rested
        t = m["end"] + 0.2
        p = rec.pointer_at(t)
        return t, ("point", (int(p[0]), int(p[1]))) if p else None
    raise SystemExit(f"cysms: '{when}' is not a time, moment (m3), drawing (s1), click (c1), flash (f1) or change (x1)")


def region_for(rec, t, hint, where):
    if where and where != "auto":
        if where == "full":
            return (0, 0, rec.W, rec.H)
        return clamp_box(tuple(int(v) for v in where.split(",")), rec.W, rec.H)
    if hint:
        kind, v = hint
        if kind == "stroke":
            return clamp_box(stroke_box(v, 120), rec.W, rec.H)
        if kind == "click":
            return clamp_box((v["x"] - 450, v["y"] - 200, 900, 400), rec.W, rec.H)
        if kind == "box":
            x, y, w, h = v; return clamp_box((x - 200, y - 100, w + 400, h + 200), rec.W, rec.H)
        if kind == "point":
            return clamp_box((v[0] - 700, v[1] - 150, 1200, 300), rec.W, rec.H)
    p = rec.pointer_at(t)
    return clamp_box((p[0] - 600, p[1] - 250, 1200, 500), rec.W, rec.H) if p else (0, 0, rec.W, rec.H)


def covered(rec, t, box):
    """True if the pointer or a visible drawing sits on the box at time t."""
    x, y, w, h = box
    p = rec.pointer_at(t)
    if p and p[0] + 20 > x and p[0] - 2 < x + w and p[1] + 28 > y and p[1] - 2 < y + h:
        return True
    for s in rec.strokes:
        if s["start"] <= t <= s["end"] + 2.6:
            sx, sy, sw, sh = stroke_box(s, 6)
            if sx < x + w and sx + sw > x and sy < y + h and sy + sh > y:
                return True
    return False


def clean_time(rec, t, box, avoid_before=None):
    """Nearest time to t when neither pointer nor drawing covers box and the box looks the same."""
    ref = np.asarray(rec.frame(t).crop((box[0], box[1], box[0] + box[2], box[1] + box[3])).convert("L"), np.int16)
    for dt in [x / 10 for x in range(1, 40)]:
        for c in (t - dt, t + dt):
            if c < 0 or c > rec.dur or covered(rec, c, box):
                continue
            im = np.asarray(rec.frame(c).crop((box[0], box[1], box[0] + box[2], box[1] + box[3])).convert("L"), np.int16)
            same = (np.abs(im - ref) > 30).mean()
            if same < 0.03:          # only the pointer or drawing differs
                return c
    return None


def labelled(img, text):
    bar = Image.new("RGB", (img.width, 30), (20, 20, 24))
    ImageDraw.Draw(bar).text((8, 5), text, font=LABEL, fill=(240, 240, 240))
    out = Image.new("RGB", (img.width, img.height + 30)); out.paste(bar, (0, 0)); out.paste(img, (0, 30))
    return out


def look(rec, when, where=None):
    if "+" in when:
        return compare(rec, when.split("+"), where)
    t, hint = resolve_when(rec, when)
    box = region_for(rec, t, hint, where)
    x, y, w, h = box
    focus = box
    if hint and hint[0] == "point":
        focus = clamp_box((hint[1][0] - 200, hint[1][1] - 24, 300, 30), rec.W, rec.H)
    elif hint and hint[0] == "click":
        focus = clamp_box((hint[1]["x"] - 100, hint[1]["y"] - 25, 200, 50), rec.W, rec.H)
    elif hint and hint[0] == "stroke":
        focus = clamp_box(stroke_box(hint[1], 0), rec.W, rec.H)
    panels = [(t, "as seen")]
    if covered(rec, t, focus):
        ct = clean_time(rec, t, focus)
        if ct is not None:
            panels.append((ct, "without pointer or drawing"))
    imgs = [rec.frame(pt).crop((x, y, x + w, y + h)) for pt, _ in panels]
    scale = min(1.0, MAX_SIDE / w, MAX_SIDE / (sum(im.height + 30 for im in imgs)))
    out = []
    for (pt, cap), im in zip(panels, imgs):
        if scale < 1:
            im = im.resize((int(w * scale), int(h * scale)), Image.LANCZOS)
        out.append(labelled(im, f"{pt:.2f}s  {cap}  box {box_str(box)}"))
    sheet = Image.new("RGB", (max(o.width for o in out), sum(o.height for o in out)), (20, 20, 24))
    yy = 0
    for o in out:
        sheet.paste(o, (0, yy)); yy += o.height
    name = rec.out / f"look_{when}_{box_str(box).replace(',', '-')}.png"
    sheet.save(name)
    text = text_in(ocr([imgs[-1]])[0], (0, 0, w, h))
    print(f"{name}")
    print(f"time {panels[0][0]:.2f}s" + (f", clean copy from {panels[1][0]:.2f}s" if len(panels) > 1 else "") +
          f", box {box_str(box)}, shown at {scale:.0%}" + ("" if scale >= 0.75 else "  (small text may misread: narrow the box)"))
    print("text (read by OCR, may be wrong):")
    for l in text:
        print("  " + l)


def compare(rec, whens, where):
    """The same area at several times, stacked, so two states can be read side by side."""
    ts = [resolve_when(rec, w) for w in whens]
    box = region_for(rec, ts[0][0], ts[0][1], where)
    x, y, w, h = box
    scale = min(1.0, MAX_SIDE / w, MAX_SIDE / (len(ts) * (h + 30)))
    out, texts = [], []
    for wn, (t, _) in zip(whens, ts):
        im = rec.frame(t).crop((x, y, x + w, y + h))
        texts.append((wn, t, text_in(ocr([im])[0], (0, 0, w, h))))
        if scale < 1:
            im = im.resize((int(w * scale), int(h * scale)), Image.LANCZOS)
        out.append(labelled(im, f"{wn} = {t:.2f}s  box {box_str(box)}"))
    sheet = Image.new("RGB", (out[0].width, sum(o.height for o in out)))
    yy = 0
    for o in out:
        sheet.paste(o, (0, yy)); yy += o.height
    name = rec.out / f"compare_{'+'.join(whens)}_{box_str(box).replace(',', '-')}.png"
    sheet.save(name)
    print(name)
    print(f"{len(ts)} times stacked, box {box_str(box)}, shown at {scale:.0%}")
    for wn, t, lines in texts:
        print(f"{wn} ({t:.2f}s), read by OCR:")
        for l in lines[:12]:
            print("  " + l)


def strip(rec, t0, t1, where=None, every=None):
    t0, t1 = float(t0), float(t1)
    box = region_for(rec, t0, None, where) if where else (0, 0, rec.W, rec.H)
    x, y, w, h = box
    # keep native size: choose columns so the sheet stays under MAX_SIDE wide
    cols = max(1, MAX_SIDE // w)
    max_tiles = cols * max(1, MAX_SIDE // (h + 30))
    if every is None:
        every = max(1 / rec.fps, (t1 - t0) / max_tiles)
    ts = [t0 + k * every for k in range(int((t1 - t0) / every) + 1)][:max_tiles]
    scale = 1.0
    if w > MAX_SIDE:
        scale = MAX_SIDE / w; cols = 1
    tiles = []
    for t in ts:
        im = rec.frame(t).crop((x, y, x + w, y + h))
        if scale < 1:
            im = im.resize((int(w * scale), int(h * scale)), Image.LANCZOS)
        tiles.append(labelled(im, f"{t:.2f}s"))
    tw, th = tiles[0].size
    rows = math.ceil(len(tiles) / cols)
    sheet = Image.new("RGB", (min(cols, len(tiles)) * tw, rows * th), (20, 20, 24))
    for k, im in enumerate(tiles):
        sheet.paste(im, ((k % cols) * tw, (k // cols) * th))
    name = rec.out / f"strip_{t0:.1f}-{t1:.1f}_{box_str(box).replace(',', '-')}.png"
    sheet.save(name)
    print(name)
    print(f"{len(tiles)} frames every {every:.2f}s from {t0:.2f}s, box {box_str(box)}, shown at {scale:.0%}")
    if len(ts) * every < t1 - t0 - 1e-6:
        print(f"note: stopped at {ts[-1]:.2f}s to keep text readable; run again from there")


def find(rec, needle):
    sj = rec.data / "screens.json"
    if not sj.exists():
        prepare(rec)
    hits = 0
    for sc in json.loads(sj.read_text()):
        found = [l for l in sc["lines"] if needle.lower() in l.lower()]
        if found:
            hits += 1
            print(f"{sc['start']:.1f}–{sc['end']:.1f}s: " + " | ".join(found[:3]))
    if not hits:
        print(f"'{needle}' was not read on any screen. OCR misses small or blurred text and text seen only while scrolling;"
              " try `look` or `strip`.")


def newest():
    recs = sorted([p for p in ROOT.glob("*") if p.is_dir()], key=lambda p: p.stat().st_mtime)
    if not recs:
        raise SystemExit("cysms: no recordings in ~/Movies/CanYouSeeMyScreen")
    return recs[-1]


def main(argv):
    if not argv or argv[0] in ("-h", "--help"):
        if not argv:
            rec = Rec(newest())
        else:
            print(__doc__); return
    cmd = argv[0] if argv else ""
    if cmd == "prepare":
        rec = Rec(argv[1]); prepare(rec); print(rec.dir / "README.md")
    elif cmd == "look":
        look(Rec(argv[1]), argv[2], argv[3] if len(argv) > 3 else None)
    elif cmd == "strip":
        rest = argv[4:]; every = None
        if "--every" in rest:
            i = rest.index("--every"); every = float(rest[i + 1]); rest = rest[:i] + rest[i + 2:]
        strip(Rec(argv[1]), argv[2], argv[3], rest[0] if rest else None, every)
    elif cmd == "find":
        find(Rec(argv[1]), argv[2])
    else:
        rec = Rec(argv[0]) if argv else Rec(newest())
        if not (rec.data / "moments.json").exists():
            prepare(rec)
        print((rec.dir / "README.md").read_text())


if __name__ == "__main__":
    main(sys.argv[1:])
