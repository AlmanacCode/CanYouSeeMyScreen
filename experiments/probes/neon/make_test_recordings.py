#!/usr/bin/env python3
"""Generate realistic synthetic test recordings and blind perception probes for Neon.

All generated files stay under experiments/probes/neon/.
No personal paths are embedded in generated artifacts.
"""

from __future__ import annotations

import json
import math
import os
import random
import secrets
import shutil
import subprocess
import tempfile
import time
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent
PROBES_DIR = ROOT / "probes"
RAW_REC_DIR = ROOT / "rec_40s_raw"
PROBES_DIR.mkdir(parents=True, exist_ok=True)
RAW_REC_DIR.mkdir(parents=True, exist_ok=True)

MONO_FONT_PATH = "/System/Library/Fonts/Menlo.ttc"
SANS_FONT_PATH = "/System/Library/Fonts/HelveticaNeue.ttc"


def get_font(size: int, mono: bool = False) -> ImageFont.FreeTypeFont:
    path = MONO_FONT_PATH if mono else SANS_FONT_PATH
    return ImageFont.truetype(path, size=size)


def rand_code(n: int = 5) -> str:
    alphabet = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
    return "".join(secrets.choice(alphabet) for _ in range(n))


def run(cmd: list[str], check: bool = True) -> subprocess.CompletedProcess:
    return subprocess.run(cmd, check=check, capture_output=True, text=True)


def say_to_wav(text: str, out_wav: Path, voice: str = "Samantha", rate: int = 185) -> float:
    """Render spoken text to 48kHz mono WAV via macOS `say` and return duration in seconds."""
    aiff = out_wav.with_suffix(".aiff")
    # Try Samantha, fall back to default system voice if unavailable
    proc = subprocess.run(["say", "-v", voice, "-r", str(rate), "-o", str(aiff), text], capture_output=True)
    if proc.returncode != 0:
        run(["say", "-r", str(rate), "-o", str(aiff), text])
    run(["ffmpeg", "-y", "-i", str(aiff), "-ar", "48000", "-ac", "1", str(out_wav)])
    aiff.unlink(missing_ok=True)
    probe = run([
        "ffprobe", "-v", "error", "-show_entries", "format=duration",
        "-of", "default=noprint_wrappers=1:nokey=1", str(out_wav)
    ])
    return float(probe.stdout.strip())


def build_text_readability_probe() -> None:
    """Build a blind 1920x1080 text readability chart + downscaled + cropped + grid versions."""
    w, h = 1920, 1080
    img = Image.new("RGB", (w, h), (15, 17, 22))
    draw = ImageDraw.Draw(img)

    # Header bar
    draw.rectangle([0, 0, w, 52], fill=(24, 27, 34))
    draw.text((24, 15), "Text Readability Probe — 1920x1080 Dark & Light Panels", fill=(230, 234, 240), font=get_font(20))

    # Left half dark UI, right half light UI
    draw.rectangle([20, 72, 945, 1055], fill=(20, 23, 30), outline=(48, 54, 68), width=1)
    draw.rectangle([975, 72, 1900, 1055], fill=(247, 248, 250), outline=(205, 210, 220), width=1)

    sizes = [8, 9, 10, 11, 12, 13, 14, 16, 18, 22, 28]
    truth = {"dark": {}, "light": {}, "dense_code": []}

    y = 100
    for sz in sizes:
        code_dark = f"{rand_code(4)}-{rand_code(3)}"
        code_light = f"{rand_code(4)}-{rand_code(3)}"
        truth["dark"][str(sz)] = code_dark
        truth["light"][str(sz)] = code_light

        f_mono = get_font(sz, mono=True)
        f_sans = get_font(sz, mono=False)

        draw.text((48, y), f"{sz:2d}px mono:", fill=(130, 142, 165), font=get_font(12, mono=True))
        draw.text((150, y), f"token={code_dark}  status=active  port={1000 + sz * 37}", fill=(232, 236, 244), font=f_mono)

        draw.text((1000, y), f"{sz:2d}px sans:", fill=(100, 110, 128), font=get_font(12, mono=True))
        draw.text((1105, y), f"key={code_light}  env=prod  quota={sz * 4}%", fill=(22, 26, 34), font=f_sans)
        y += max(sz + 24, 38)

    # Bottom dense code block (10px and 11px) on dark side to test realistic IDE text
    y_code = 650
    draw.rectangle([44, y_code - 10, 920, 1020], fill=(13, 15, 20), outline=(42, 48, 60), width=1)
    draw.text((60, y_code), "Realistic 11px IDE code block (Menlo 11px):", fill=(120, 170, 255), font=get_font(12, mono=True))
    y_code += 28
    for i in range(1, 13):
        tok = rand_code(6)
        truth["dense_code"].append({"line": i, "token": tok})
        line_str = f"{i:3d} | const handler_{i:02d} = async (req: Req) => verify('{tok}', req.headers['x-sig']);"
        draw.text((60, y_code), line_str, fill=(214, 222, 235), font=get_font(11, mono=True))
        y_code += 24

    full_path = PROBES_DIR / "text_chart_1080p.png"
    img.save(full_path)

    # Half-scale (960x540)
    img.resize((960, 540), Image.Resampling.LANCZOS).save(PROBES_DIR / "text_chart_540p.png")

    # Tight native crop of small text (8px–14px dark panel)
    crop = img.crop((40, 90, 620, 440))
    crop.save(PROBES_DIR / "text_chart_crop_small.png")

    # 3x3 contact sheet at 1920x1080 (each tile 640x360, placing the chart in the center tile)
    grid3 = Image.new("RGB", (1920, 1080), (10, 10, 12))
    tile = img.resize((640, 360), Image.Resampling.LANCZOS)
    for r in range(3):
        for c in range(3):
            grid3.paste(tile, (c * 640, r * 360))
    grid3.save(PROBES_DIR / "text_chart_grid3x3_1080p.png")

    # 2x2 contact sheet at 1920x1080 (each tile 960x540)
    grid2 = Image.new("RGB", (1920, 1080), (10, 10, 12))
    tile2 = img.resize((960, 540), Image.Resampling.LANCZOS)
    for r in range(2):
        for c in range(2):
            grid2.paste(tile2, (c * 960, r * 540))
    grid2.save(PROBES_DIR / "text_chart_grid2x2_1080p.png")

    (PROBES_DIR / "text_chart_truth.json").write_text(json.dumps(truth, indent=2))
    print("Built text readability probe.")


def build_flicker_and_audio_probe() -> None:
    """Build a 12s 1080p@30fps video with timed flashes (33ms..1500ms) + spoken secret words."""
    w, h, fps, dur = 1920, 1080, 30, 12
    total_frames = fps * dur

    # Schedule flashes at non-integer second boundaries so 1fps integer sampling may miss short ones
    flashes = [
        {"name": "1f_33ms", "start_frame": int(1.37 * fps), "len_frames": 1, "code": rand_code(4)},
        {"name": "3f_100ms", "start_frame": int(3.23 * fps), "len_frames": 3, "code": rand_code(4)},
        {"name": "8f_267ms", "start_frame": int(5.40 * fps), "len_frames": 8, "code": rand_code(4)},
        {"name": "15f_500ms", "start_frame": int(7.20 * fps), "len_frames": 15, "code": rand_code(4)},
        {"name": "30f_1000ms", "start_frame": int(9.00 * fps), "len_frames": 30, "code": rand_code(4)},
        {"name": "45f_1500ms", "start_frame": int(10.30 * fps), "len_frames": 45, "code": rand_code(4)},
    ]

    word_bank = ["cobalt", "turnip", "harbor", "velvet", "quartz", "banyan", "pelican", "thistle", "lantern", "saffron"]
    chosen_words = random.SystemRandom().sample(word_bank, 3)
    speech_text = f"Alpha word is {chosen_words[0]}. Pause. Beta word is {chosen_words[1]}. Pause. Gamma word is {chosen_words[2]}."

    wav_path = PROBES_DIR / "flicker_probe_audio.wav"
    m4a_path = PROBES_DIR / "flicker_probe_audio.m4a"
    say_to_wav(speech_text, wav_path, rate=175)
    run(["ffmpeg", "-y", "-i", str(wav_path), "-c:a", "aac", "-b:a", "96k", str(m4a_path)])

    mp4_path = PROBES_DIR / "flicker_probe.mp4"
    ff_cmd = [
        "ffmpeg", "-y",
        "-f", "rawvideo", "-vcodec", "rawvideo", "-pix_fmt", "rgb24",
        "-s", f"{w}x{h}", "-r", str(fps), "-i", "-",
        "-i", str(wav_path),
        "-c:v", "h264_videotoolbox", "-b:v", "3000k", "-pix_fmt", "yuv420p",
        "-af", "apad",
        "-c:a", "aac", "-b:a", "96k",
        "-t", str(dur), "-movflags", "+faststart",
        str(mp4_path),
    ]
    proc = subprocess.Popen(ff_cmd, stdin=subprocess.PIPE, stderr=subprocess.PIPE)
    assert proc.stdin is not None

    base = Image.new("RGB", (w, h), (18, 22, 28))
    f_big = get_font(96, mono=True)
    f_med = get_font(44, mono=True)
    f_small = get_font(12, mono=True)
    small_secret = f"TINY-12PX-{rand_code(4)}"

    for fi in range(total_frames):
        img = base.copy()
        draw = ImageDraw.Draw(img)
        t = fi / fps
        draw.text((80, 60), f"t={t:05.2f}s  frame={fi:03d}", fill=(180, 195, 220), font=f_med)
        draw.text((80, 980), f"Footer status: {small_secret}", fill=(190, 200, 215), font=f_small)

        for fl in flashes:
            if fl["start_frame"] <= fi < fl["start_frame"] + fl["len_frames"]:
                draw.rectangle([500, 340, 1420, 700], fill=(190, 36, 46), outline=(255, 220, 220), width=6)
                draw.text((610, 460), f"FLASH {fl['code']}", fill=(255, 255, 255), font=f_big)
                break

        proc.stdin.write(img.tobytes())

    proc.stdin.close()
    err = proc.stderr.read() if proc.stderr else b""
    proc.wait()
    if proc.returncode != 0:
        raise RuntimeError(f"ffmpeg failed: {err.decode()}")

    truth = {
        "flashes": flashes,
        "spoken_words": chosen_words,
        "speech_text": speech_text,
        "small_12px_secret": small_secret,
    }
    (PROBES_DIR / "flicker_probe_truth.json").write_text(json.dumps(truth, indent=2))
    print("Built flicker & audio probe.")


def draw_cursor(draw: ImageDraw.ImageDraw, x: int, y: int, clicking: bool = False) -> None:
    if clicking:
        draw.ellipse([x - 18, y - 18, x + 18, y + 18], outline=(110, 165, 255), width=3)
    pts = [(x, y), (x, y + 24), (x + 6, y + 18), (x + 12, y + 28), (x + 16, y + 26), (x + 10, y + 16), (x + 18, y + 16)]
    draw.polygon(pts, fill=(255, 255, 255), outline=(15, 15, 18))


def build_realistic_40s_recording() -> None:
    """Build a realistic 40s 1080p@30fps screen recording with voice, strokes, cursor, flicker, scroll, and telemetry."""
    w, h, fps, dur = 1920, 1080, 30, 40
    total_frames = fps * dur

    # Spoken script broken into timed segments so we have exact real word timestamps
    segments_spec = [
        (0.6, "Hey, look at this billing dashboard. First, the badge on the left card"),
        (4.8, "wait no, not the left card, the right one, API Quota, make that badge match the teal accent."),
        (9.2, "Also when I click refresh, did you see that quick flash up top? Something jumps and flashes an error for a split second."),
        (16.0, "Now let me scroll down through the invoices."),
        (20.5, "Compare the very first invoice at the top with this overdue one near the bottom. Same amount, same merchant ID, we need to dedupe them."),
        (27.5, "And over there in the code editor on line 48, this padding looks too tight next to the icon, bump it from 4 to 8."),
        (34.5, "Oh and update the tiny build label down in the bottom left footer."),
    ]

    # Render each segment via `say` and place it at its exact start time onto a 40s silent track
    tmp_dir = Path(tempfile.mkdtemp(prefix="cysms_audio_"))
    words_timeline = []
    filter_parts = []
    input_args = ["-f", "lavfi", "-t", str(dur), "-i", "anullsrc=r=48000:cl=mono"]
    mix_labels = ["[0:a]"]
    full_transcript_parts = []

    for idx, (start_s, text) in enumerate(segments_spec, start=1):
        seg_wav = tmp_dir / f"seg_{idx}.wav"
        seg_dur = say_to_wav(text, seg_wav, rate=190)
        full_transcript_parts.append(text)
        # Approximate per-word timestamps uniformly weighted by character length inside the measured segment duration
        raw_words = text.split()
        total_chars = sum(max(len(wd), 2) for wd in raw_words)
        cursor_t = start_s
        for wd in raw_words:
            wd_dur = seg_dur * (max(len(wd), 2) / total_chars)
            words_timeline.append({
                "word": wd,
                "start": round(cursor_t, 3),
                "end": round(cursor_t + wd_dur, 3),
            })
            cursor_t += wd_dur
        delay_ms = int(start_s * 1000)
        input_args.extend(["-i", str(seg_wav)])
        filter_parts.append(f"[{idx}:a]adelay={delay_ms}|{delay_ms}[a{idx}]")
        mix_labels.append(f"[a{idx}]")

    filter_complex = ";".join(filter_parts) + f";{''.join(mix_labels)}amix=inputs={len(mix_labels)}:duration=first:normalize=0[aout]"
    combined_wav = tmp_dir / "combined.wav"
    run(["ffmpeg", "-y", *input_args, "-filter_complex", filter_complex, "-map", "[aout]", "-ar", "48000", "-ac", "1", str(combined_wav)])

    audio_m4a = RAW_REC_DIR / "audio.m4a"
    run(["ffmpeg", "-y", "-i", str(combined_wav), "-c:a", "aac", "-b:a", "96k", str(audio_m4a)])

    # Pre-render the 25-row scrollable invoices table onto an offscreen canvas
    table_w = 1020
    row_h = 44
    table_h = 26 * row_h
    table_img = Image.new("RGB", (table_w, table_h), (21, 24, 31))
    tdraw = ImageDraw.Draw(table_img)
    f_row = get_font(13, mono=True)
    f_row_sm = get_font(11, mono=True)
    merchants = ["mer_9921_acme", "mer_4410_globex", "mer_7820_initech", "mer_3301_umbrella", "mer_5540_hooli"]
    for r in range(25):
        ry = r * row_h
        bg = (24, 28, 36) if r % 2 == 0 else (20, 23, 30)
        tdraw.rectangle([0, ry, table_w, ry + row_h - 1], fill=bg)
        tdraw.line([(0, ry + row_h - 1), (table_w, ry + row_h - 1)], fill=(36, 41, 52), width=1)
        inv_id = f"INV-{1041 + r}"
        if r == 0:
            amt = "$1,240.00"
            merch = "mer_8842_northwind"
            status = "Paid"
            scol = (72, 200, 155)
            note = "2026-12-01  auto-settled"
        elif r == 21:
            amt = "$1,240.00"
            merch = "mer_8842_northwind"
            status = "Overdue"
            scol = (240, 96, 96)
            note = "2026-12-01  dup-retry #2"
        else:
            amt = f"${(320 + r * 47):,}.00"
            merch = merchants[r % len(merchants)]
            status = "Paid" if r % 4 != 3 else "Pending"
            scol = (72, 200, 155) if status == "Paid" else (235, 185, 85)
            note = f"2026-12-{min(28, r + 2):02d}  standard"
        tdraw.text((16, ry + 13), inv_id, fill=(228, 233, 242), font=f_row)
        tdraw.text((140, ry + 13), merch, fill=(165, 176, 198), font=f_row_sm)
        tdraw.text((380, ry + 13), amt, fill=(235, 240, 248), font=f_row)
        tdraw.text((540, ry + 13), status, fill=scol, font=f_row)
        tdraw.text((680, ry + 14), note, fill=(130, 140, 160), font=f_row_sm)

    # Pre-render static desktop/app frame base
    base = Image.new("RGB", (w, h), (13, 15, 20))
    bdraw = ImageDraw.Draw(base)
    # macOS menu bar
    bdraw.rectangle([0, 0, w, 28], fill=(18, 20, 26))
    bdraw.text((18, 6), "Billing Console   File   Edit   View   Window", fill=(215, 220, 230), font=get_font(12))
    bdraw.text((1780, 6), "Sun Dec 20  14:30", fill=(195, 202, 214), font=get_font(12))

    # Left sidebar (0..220)
    bdraw.rectangle([0, 28, 220, h], fill=(17, 20, 27))
    bdraw.line([(220, 28), (220, h)], fill=(38, 44, 56), width=1)
    bdraw.text((22, 54), "ACME CLOUD", fill=(235, 240, 248), font=get_font(15))
    nav_items = ["Overview", "Billing & Usage", "API Keys", "Webhooks", "Team (18)", "Audit Log", "Settings"]
    for ni, item in enumerate(nav_items):
        ny = 104 + ni * 36
        if item == "Billing & Usage":
            bdraw.rectangle([12, ny - 6, 208, ny + 22], fill=(32, 42, 62))
        bdraw.text((24, ny), item, fill=(235, 240, 248) if ni == 1 else (140, 150, 170), font=get_font(13))
    # Tiny footer build string (10px!)
    bdraw.text((18, 1046), "Build 2026.12.20-f8a3c", fill=(135, 145, 165), font=get_font(10, mono=True))

    # Center dashboard area (220..1290)
    bdraw.text((248, 52), "Billing & Usage", fill=(240, 244, 250), font=get_font(22))
    # Refresh button at (1140, 50, 1255, 82)
    bdraw.rectangle([1140, 50, 1255, 82], fill=(36, 44, 60), outline=(74, 88, 118), width=1)
    bdraw.text((1168, 59), "Refresh", fill=(228, 234, 245), font=get_font(13))

    # Three metric cards: Left (Active Seats), Middle (Monthly Spend), Right (API Quota)
    cards = [
        (248, "Active Seats", "18 / 25", "72% seats", (76, 194, 170)),
        (596, "Monthly Spend", "$4,820.00", "+6.2% MoM", (94, 148, 245)),
        (944, "API Quota", "941,200 / 1M", "94% used", (235, 145, 76)),
    ]
    for cx, title, val, badge, bcol in cards:
        bdraw.rectangle([cx, 108, cx + 320, 242], fill=(22, 26, 34), outline=(44, 50, 64), width=1)
        bdraw.text((cx + 20, 126), title, fill=(145, 156, 178), font=get_font(13))
        bdraw.text((cx + 20, 156), val, fill=(242, 246, 252), font=get_font(24))
        # Badge pill
        bdraw.rectangle([cx + 20, 198, cx + 126, 224], fill=(32, 38, 50), outline=bcol, width=1)
        bdraw.text((cx + 32, 204), badge, fill=bcol, font=get_font(12, mono=True))

    # Table header above viewport
    bdraw.text((248, 272), "Recent Invoices", fill=(220, 226, 238), font=get_font(15))
    bdraw.rectangle([248, 302, 1268, 336], fill=(28, 32, 42), outline=(44, 50, 64), width=1)
    bdraw.text((264, 312), "INVOICE", fill=(140, 150, 172), font=get_font(11, mono=True))
    bdraw.text((388, 312), "MERCHANT ID", fill=(140, 150, 172), font=get_font(11, mono=True))
    bdraw.text((628, 312), "AMOUNT", fill=(140, 150, 172), font=get_font(11, mono=True))
    bdraw.text((788, 312), "STATUS", fill=(140, 150, 172), font=get_font(11, mono=True))
    bdraw.text((928, 312), "NOTES", fill=(140, 150, 172), font=get_font(11, mono=True))

    # Right-side code editor pane (1300..1920): billing_table.tsx (11px Menlo)
    bdraw.rectangle([1300, 28, 1920, h], fill=(15, 18, 24))
    bdraw.line([(1300, 28), (1300, h)], fill=(42, 48, 62), width=1)
    bdraw.rectangle([1300, 28, 1920, 64], fill=(21, 25, 33))
    bdraw.text((1320, 39), "src/components/billing_table.tsx", fill=(195, 208, 232), font=get_font(12, mono=True))
    code_lines = [
        (38, "export function InvoiceRow({ row }: Props) {"),
        (39, "  const isDup = row.note.includes('dup-retry');"),
        (40, "  const badgeColor = row.status === 'Overdue'"),
        (41, "    ? 'text-red-400' : 'text-teal-400';"),
        (42, "  return ("),
        (43, "    <div className='flex items-center h-11'>"),
        (44, "      <StatusIcon status={row.status} />"),
        (45, "      <span className='ml-3 font-mono'>"),
        (46, "        {row.invoiceId}"),
        (47, "      </span>"),
        (48, "      <div style={{ paddingLeft: 4, gap: 4 }}>"),
        (49, "        <IconBadge kind='merchant' />"),
        (50, "        <span>{row.merchantId}</span>"),
        (51, "      </div>"),
        (52, "      <span className={badgeColor}>{row.status}</span>"),
        (53, "    </div>"),
        (54, "  );"),
        (55, "}"),
    ]
    cy = 88
    f_code = get_font(11, mono=True)
    for ln, txt in code_lines:
        if ln == 48:
            bdraw.rectangle([1304, cy - 3, 1914, cy + 17], fill=(26, 33, 48))
        bdraw.text((1314, cy), f"{ln:2d}", fill=(95, 106, 128), font=f_code)
        bdraw.text((1346, cy), txt, fill=(216, 224, 238), font=f_code)
        cy += 24

    # Define motion, stroke, clicks, window switches, and flicker
    # Circle around API Quota badge (center 1017, 211, rx=66, ry=24) drawn from t=5.4s to 6.8s, fades 7.8s..8.6s
    stroke_pts = []
    for k in range(42):
        ang = -math.pi / 2 + (2 * math.pi * k / 40)
        px = int(1017 + 68 * math.cos(ang))
        py = int(211 + 26 * math.sin(ang))
        pt_t = round(5.4 + (1.4 * k / 41), 3)
        stroke_pts.append({"t": pt_t, "x": px, "y": py})

    def cursor_pos(t: float) -> tuple[int, int]:
        if t < 2.0:
            return (420, 180)
        elif t < 4.5:
            # Move to left card badge
            p = (t - 2.0) / 2.5
            return (int(420 + (320 - 420) * p), int(180 + (210 - 180) * p))
        elif t < 5.4:
            # Correction: sweep over to right card API Quota badge
            p = (t - 4.5) / 0.9
            return (int(320 + (1017 - 320) * p), int(210 + (185 - 210) * p))
        elif t < 6.8:
            # Follow circle stroke
            idx = min(len(stroke_pts) - 1, int((t - 5.4) / 1.4 * len(stroke_pts)))
            return (stroke_pts[idx]["x"], stroke_pts[idx]["y"])
        elif t < 9.0:
            # Move to Refresh button (1195, 66)
            p = (t - 6.8) / 2.2
            return (int(1017 + (1195 - 1017) * p), int(211 + (66 - 211) * p))
        elif t < 16.0:
            return (1195, 66)
        elif t < 22.0:
            # Move into table area while scrolling
            p = min(1.0, (t - 16.0) / 3.0)
            return (int(1195 + (680 - 1195) * p), int(66 + (620 - 66) * p))
        elif t < 26.5:
            # Hover near overdue row 22
            return (620, 675)
        elif t < 29.0:
            # Move to code editor line 48 (1540, 328)
            p = (t - 26.5) / 2.5
            return (int(620 + (1540 - 620) * p), int(675 + (332 - 675) * p))
        elif t < 34.5:
            return (1540, 332)
        else:
            # Move to tiny footer build string (110, 1050)
            p = min(1.0, (t - 34.5) / 2.0)
            return (int(1540 + (110 - 1540) * p), int(332 + (1050 - 332) * p))

    # Build event stream (pointer sampled at 10Hz, clicks, strokes, active app/window)
    events = []
    events.append({"t": 0.0, "type": "window", "app": "Google Chrome", "title": "Billing & Usage — ACME Cloud"})
    events.append({"t": 27.5, "type": "window", "app": "Cursor", "title": "billing_table.tsx — acme-web"})
    events.append({"t": 34.8, "type": "window", "app": "Google Chrome", "title": "Billing & Usage — ACME Cloud"})
    events.append({"t": 9.8, "type": "click", "button": "left", "x": 1195, "y": 66})
    events.append({
        "t": 5.4,
        "end": 6.8,
        "type": "stroke",
        "id": "stroke_1",
        "color": "#5B8DEF",
        "bbox": [949, 185, 1085, 237],
        "points": stroke_pts,
    })
    # Scroll events 16.5..21.5
    for st in [16.5, 17.5, 18.5, 19.5, 20.5, 21.5]:
        events.append({"t": st, "type": "scroll", "dy": -120, "x": 680, "y": 620})
    # Pointer samples at 5Hz
    pointer_samples = []
    for k in range(dur * 5):
        pt_t = round(k * 0.2, 2)
        px, py = cursor_pos(pt_t)
        pointer_samples.append({"t": pt_t, "x": px, "y": py})

    # Stream video frames to ffmpeg
    mp4_path = RAW_REC_DIR / "recording.mp4"
    ff_cmd = [
        "ffmpeg", "-y",
        "-f", "rawvideo", "-vcodec", "rawvideo", "-pix_fmt", "rgb24",
        "-s", f"{w}x{h}", "-r", str(fps), "-i", "-",
        "-i", str(combined_wav),
        "-c:v", "h264_videotoolbox", "-b:v", "2800k", "-pix_fmt", "yuv420p",
        "-c:a", "aac", "-b:a", "96k",
        "-shortest", "-movflags", "+faststart",
        str(mp4_path),
    ]
    proc = subprocess.Popen(ff_cmd, stdin=subprocess.PIPE, stderr=subprocess.PIPE)
    assert proc.stdin is not None

    flicker_start = int(10.30 * fps)
    flicker_end = flicker_start + 8  # 8 frames = 267ms
    table_vp_h = 660

    for fi in range(total_frames):
        t = fi / fps
        img = base.copy()
        draw = ImageDraw.Draw(img)

        # Scroll offset: 0 before 16.5s, smoothly scrolls to 440px between 16.5s and 21.5s
        if t < 16.5:
            scroll_y = 0
        elif t < 21.5:
            p = (t - 16.5) / 5.0
            scroll_y = int(440 * (3 * p * p - 2 * p * p * p))
        else:
            scroll_y = 440

        # Quarter-second flicker: table jumps +28px down and transient red toast flashes
        is_flicker = flicker_start <= fi < flicker_end
        y_jump = 28 if is_flicker else 0

        crop_table = table_img.crop((0, scroll_y, table_w, scroll_y + table_vp_h - y_jump))
        img.paste(crop_table, (248, 336 + y_jump))

        if is_flicker:
            draw.rectangle([760, 44, 1268, 92], fill=(175, 32, 42), outline=(255, 165, 165), width=2)
            draw.text((778, 60), "Sync timeout: shard-7b (code E4092)", fill=(255, 255, 255), font=get_font(14, mono=True))

        # Drawn twilight-blue stroke visible from 5.4s to 8.4s
        if 5.4 <= t <= 8.4:
            visible_pts = [(p["x"], p["y"]) for p in stroke_pts if p["t"] <= t]
            if len(visible_pts) >= 2:
                draw.line(visible_pts, fill=(91, 141, 239), width=4, joint="curve")

        cx, cy = cursor_pos(t)
        clicking = (9.75 <= t <= 9.95)
        draw_cursor(draw, cx, cy, clicking=clicking)

        proc.stdin.write(img.tobytes())

    proc.stdin.close()
    err = proc.stderr.read() if proc.stderr else b""
    proc.wait()
    if proc.returncode != 0:
        raise RuntimeError(f"ffmpeg failed: {err.decode()}")

    # Save raw baseline artifacts (transcript + raw capture telemetry)
    full_transcript = " ".join(full_transcript_parts)
    (RAW_REC_DIR / "transcript.txt").write_text(full_transcript + "\n")
    (RAW_REC_DIR / "capture_telemetry.json").write_text(json.dumps({
        "duration_s": dur,
        "width": w,
        "height": h,
        "fps": fps,
        "transcript": full_transcript,
        "words": words_timeline,
        "events": events,
        "pointer": pointer_samples,
    }, indent=2))

    shutil.rmtree(tmp_dir, ignore_errors=True)
    print(f"Built realistic 40s recording in {RAW_REC_DIR.name} ({mp4_path.stat().st_size} bytes).")


if __name__ == "__main__":
    t0 = time.time()
    build_text_readability_probe()
    build_flicker_and_audio_probe()
    build_realistic_40s_recording()
    print(f"Done in {time.time() - t0:.1f}s")
