"""Shared post-processing utilities for efficiency condition variants.
All operations work strictly on COPIES under /tmp; never mutate originals.
"""
import json
import math
import re
import shutil
import subprocess
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

STAGED = Path("/tmp/cysms-eff/staged")
DEICTIC_RE = re.compile(r"\b(this|that|here|there|these|those)\b", re.IGNORECASE)


def _font(size: int, bold: bool = False):
    try:
        return ImageFont.truetype("/System/Library/Fonts/HelveticaNeue.ttc", size, index=1 if bold else 0)
    except Exception:
        return ImageFont.load_default()


def load_meta(src: Path):
    m_path = src / "manifest.json" if (src / "manifest.json").exists() else src / "data/manifest.json"
    t_path = src / "transcript.json" if (src / "transcript.json").exists() else src / "data/transcript.json"
    e_path = src / "events.json" if (src / "events.json").exists() else src / "data/events.json"
    return (
        json.loads(m_path.read_text()),
        json.loads(t_path.read_text()),
        json.loads(e_path.read_text()),
    )


def grab_frame(mp4: Path, sec: float) -> Image.Image:
    raw = subprocess.check_output([
        "ffmpeg", "-v", "error", "-ss", f"{max(0.0, sec):.3f}", "-i", str(mp4),
        "-frames:v", "1", "-f", "image2pipe", "-vcodec", "png", "-",
    ])
    from io import BytesIO
    return Image.open(BytesIO(raw)).convert("RGB")


def draw_pointer_ring(img: Image.Image, ev: dict, sec: float):
    pts = ev.get("pointer") or []
    if not pts:
        return img
    # Last pointer position <= sec
    best = None
    for p in pts:
        if p["time"] <= sec + 0.05:
            best = p
        else:
            break
    if not best:
        return img
    w, h = img.size
    sw = best.get("width") or w
    sh = best.get("height") or h
    px = best["x"] * (w / sw)
    py = best["y"] * (h / sh)
    out = img.copy()
    d = ImageDraw.Draw(out)
    r = max(14, int(w * 0.014))
    d.ellipse((px - r - 2, py - r - 2, px + r + 2, py + r + 2), outline=(0, 0, 0), width=4)
    d.ellipse((px - r, py - r, px + r, py + r), outline=(255, 255, 255), width=3)
    return out


def add_caption_strip(img: Image.Image, moment_num: int, sec: float, speech: str, action: str = "") -> Image.Image:
    w, h = img.size
    bar_h = max(44, int(w * 0.042))
    out = Image.new("RGB", (w, h + bar_h), (18, 20, 24))
    out.paste(img, (0, 0))
    d = ImageDraw.Draw(out)
    f_meta = _font(max(14, int(bar_h * 0.36)), bold=True)
    f_body = _font(max(15, int(bar_h * 0.38)), bold=False)
    tag = f"#{moment_num}  {sec:.1f}s" + (f"  [{action}]" if action else "")
    d.text((16, bar_h // 2 + h), tag, fill=(140, 190, 255), font=f_meta, anchor="lm")
    meta_w = int(d.textlength(tag, font=f_meta)) + 34
    text = (speech or "").strip()
    if len(text) > 110:
        text = text[:107] + "..."
    d.text((meta_w, bar_h // 2 + h), text, fill=(242, 244, 248), font=f_body, anchor="lm")
    return out


def speech_near(tr: dict, sec: float, duration: float) -> str:
    words = tr.get("words") or []
    if not words:
        return (tr.get("text") or "").strip()
    # Group into sentences
    sents = []
    cur = []
    for i, w in enumerate(words):
        cur.append(w)
        last = (i + 1 == len(words))
        gap = (words[i + 1]["start"] - w["end"]) if not last else 0.0
        punct = bool(w["text"] and w["text"][-1] in ".?!。？！")
        if last or gap > 0.8 or punct or len(cur) >= 35:
            sents.append((cur[0]["start"], cur[-1]["end"], " ".join(x["text"] for x in cur)))
            cur = []
    best = min(sents, key=lambda s: max(0.0, s[0] - sec, sec - s[1]))
    return best[2]


def resize_img(img: Image.Image, target_w: int) -> Image.Image:
    w, h = img.size
    if w <= target_w:
        return img
    new_h = max(1, round(h * (target_w / w)))
    return img.resize((target_w, new_h), Image.Resampling.LANCZOS)


def strip_caption_from_candA(img: Image.Image, native_h: int) -> Image.Image:
    w, h = img.size
    if h > native_h:
        return img.crop((0, 0, w, native_h))
    return img


def make_contact_sheet(frames: list[tuple[float, Image.Image, str]], cols: int = 3, tile_w: int = 426) -> Image.Image:
    if not frames:
        return Image.new("RGB", (640, 360), (20, 20, 20))
    n = len(frames)
    cols = min(cols, n)
    rows = math.ceil(n / cols)
    # Compute tile aspect from first frame
    w0, h0 = frames[0][1].size
    tile_h = round(h0 * (tile_w / w0))
    cap_h = 34
    pad = 8
    sheet_w = cols * tile_w + (cols + 1) * pad
    sheet_h = rows * (tile_h + cap_h) + (rows + 1) * pad
    sheet = Image.new("RGB", (sheet_w, sheet_h), (16, 18, 22))
    d = ImageDraw.Draw(sheet)
    f = _font(13, bold=True)
    for idx, (sec, im, label) in enumerate(frames):
        r, c = divmod(idx, cols)
        x = pad + c * (tile_w + pad)
        y = pad + r * (tile_h + cap_h + pad)
        thumb = im.resize((tile_w, tile_h), Image.Resampling.LANCZOS)
        sheet.paste(thumb, (x, y))
        txt = f"#{idx+1} {sec:.1f}s {label}"[:52]
        d.text((x + 4, y + tile_h + cap_h // 2), txt, fill=(235, 240, 248), font=f, anchor="lm")
    return sheet


def make_vertical_storyboard(frames: list[tuple[float, Image.Image, str]], width: int = 1280) -> Image.Image:
    panels = []
    for idx, (sec, im, label) in enumerate(frames, 1):
        im_r = resize_img(im, width)
        panels.append(add_caption_strip(im_r, idx, sec, label))
    total_h = sum(p.height for p in panels) + max(0, len(panels) - 1) * 6
    out = Image.new("RGB", (width, total_h), (10, 12, 16))
    y = 0
    for p in panels:
        out.paste(p, (0, y))
        y += p.height + 6
    return out
