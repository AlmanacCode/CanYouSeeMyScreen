#!/usr/bin/env python3
"""Refined v2 recording packer (Neon design) incorporating all findings from v1 prototype testing:
- Frame-exact seeking for overview tiles
- Event-snapped overview.jpg tiles (snaps to strokes, motion spikes, window switches, dwells)
- Deduplicated pointer dwells (suppresses click/scroll overlap and pre-speech idle)
- Clause splitting on window switches, strokes, and >=0.35s post-sentence pauses
- Connected hot-region detection for motion spikes (separates transient toast from layout jump)
"""

from __future__ import annotations

import json
import math
import shutil
import subprocess
import time
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

MONO = "/System/Library/Fonts/Menlo.ttc"


def get_font(sz: int) -> ImageFont.FreeTypeFont:
    return ImageFont.truetype(MONO, size=sz)


def fmt_ts(sec: float, dec: int = 1) -> str:
    m = int(sec // 60)
    s = sec - m * 60
    return f"{m}:{s:05.2f}" if dec == 2 else f"{m}:{s:04.1f}"


def extract_frame_exact(video_path: Path, ts: float, out_w: int, out_h: int) -> Image.Image:
    """Two-stage frame-exact seek (fast coarse seek before -i, exact seek after -i)."""
    coarse = max(0.0, ts - 1.5)
    fine = ts - coarse
    cmd = [
        "ffmpeg", "-v", "error",
        "-ss", f"{coarse:.3f}", "-i", str(video_path),
        "-ss", f"{fine:.3f}",
        "-frames:v", "1", "-vf", f"scale={out_w}:{out_h}",
        "-f", "rawvideo", "-pix_fmt", "rgb24", "-",
    ]
    res = subprocess.run(cmd, check=True, capture_output=True)
    return Image.frombytes("RGB", (out_w, out_h), res.stdout)


def detect_dwells(
    pointer: list[list[float]],
    clicks: list[dict],
    scrolls: list[dict],
    strokes: list[dict],
    radius_px: float = 22.0,
    min_dur: float = 1.2,
) -> list[dict]:
    if not pointer:
        return []
    raw = []
    anchor_t, anchor_x, anchor_y = pointer[0]
    last_t = anchor_t
    xs, ys = [anchor_x], [anchor_y]
    for t, x, y in pointer[1:]:
        if math.hypot(x - anchor_x, y - anchor_y) <= radius_px:
            last_t = t
            xs.append(x)
            ys.append(y)
        else:
            if last_t - anchor_t >= min_dur:
                raw.append((anchor_t, last_t, int(sum(xs) / len(xs)), int(sum(ys) / len(ys))))
            anchor_t, anchor_x, anchor_y, last_t = t, x, y, t
            xs, ys = [x], [y]
    if last_t - anchor_t >= min_dur:
        raw.append((anchor_t, last_t, int(sum(xs) / len(xs)), int(sum(ys) / len(ys))))

    # Suppress noise dwells: initial idle at t=0, click hovers, scroll hovers, stroke overlaps
    dwells = []
    for st, en, x, y in raw:
        if st <= 0.2 and en <= 2.8:
            continue
        if any(st - 1.0 <= c["t"] <= en + 1.0 and math.hypot(x - c["x"], y - c["y"]) < 40 for c in clicks):
            continue
        if any(sc["start"] <= en and st <= sc["end"] and math.hypot(x - sc["x"], y - sc["y"]) < 40 for sc in scrolls):
            continue
        if any(s["start"] <= en and st <= s["end"] for s in strokes):
            continue
        dwells.append({
            "id": f"d{len(dwells) + 1}",
            "start": round(st, 2),
            "end": round(en, 2),
            "x": x,
            "y": y,
        })
    return dwells


def find_hottest_region(b_fr: bytes, p_fr: bytes, lw: int, lh: int, width: int, height: int) -> tuple[list[int], list[int]]:
    """Find both global changed bbox and highest-energy dense cluster (e.g., error banner vs full table shift)."""
    # Compute 16x9 block grid (each block 20x20 in 320x180) mean absolute diff
    gw, gh = 16, 9
    bw, bh = lw // gw, lh // gh
    min_x, min_y, max_x, max_y = lw, lh, 0, 0
    block_energy = [[0.0] * gw for _ in range(gh)]

    for y in range(lh):
        ro = y * lw
        by = min(gh - 1, y // bh)
        for x in range(lw):
            dv = abs(p_fr[ro + x] - b_fr[ro + x])
            if dv > 18:
                if x < min_x: min_x = x
                if x > max_x: max_x = x
                if y < min_y: min_y = y
                if y > max_y: max_y = y
            if dv > 25:
                bx = min(gw - 1, x // bw)
                block_energy[by][bx] += dv

    sx, sy = width / lw, height / lh
    full_box = [int(min_x * sx), int(min_y * sy), int((max_x + 1) * sx), int((max_y + 1) * sy)]

    # Find highest-energy block, then BFS connected neighbors with >= 35% of peak block energy
    peak_val = 0.0
    peak_rc = (0, 0)
    for r in range(gh):
        for c in range(gw):
            if block_energy[r][c] > peak_val:
                peak_val = block_energy[r][c]
                peak_rc = (r, c)

    if peak_val <= 0:
        return full_box, full_box

    thresh = peak_val * 0.35
    visited = {peak_rc}
    queue = [peak_rc]
    while queue:
        r, c = queue.pop(0)
        for dr, dc in [(-1, 0), (1, 0), (0, -1), (0, 1)]:
            nr, nc = r + dr, c + dc
            if 0 <= nr < gh and 0 <= nc < gw and (nr, nc) not in visited and block_energy[nr][nc] >= thresh:
                visited.add((nr, nc))
                queue.append((nr, nc))

    r0 = min(r for r, _ in visited)
    r1 = max(r for r, _ in visited) + 1
    c0 = min(c for _, c in visited)
    c1 = max(c for _, c in visited) + 1
    hot_box = [int(c0 * bw * sx), int(r0 * bh * sy), int(c1 * bw * sx), int(r1 * bh * sy)]
    return hot_box, full_box


def detect_motion_spikes(video_path: Path, width: int, height: int, fps: float) -> tuple[list[dict], float]:
    t0 = time.time()
    lw, lh = 320, 180
    cmd = [
        "ffmpeg", "-v", "error", "-i", str(video_path),
        "-vf", f"scale={lw}:{lh},format=gray",
        "-f", "rawvideo", "-pix_fmt", "gray", "-",
    ]
    proc = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    assert proc.stdout is not None
    fsz = lw * lh
    frames = []
    while True:
        buf = proc.stdout.read(fsz)
        if len(buf) < fsz:
            break
        frames.append(buf)
    proc.wait()
    if len(frames) < 4:
        return [], time.time() - t0

    diffs = [0.0]
    for i in range(1, len(frames)):
        a, b = frames[i - 1], frames[i]
        diffs.append(sum(abs(a[k] - b[k]) for k in range(0, fsz, 2)) / (fsz / 2) / 255.0)

    spikes = []
    i = 1
    while i < len(frames) - 1:
        if diffs[i] >= 0.008:
            baseline = frames[i - 1]
            max_look = min(len(frames) - 1, i + int(fps))
            best_return, peak_i, peak_score = None, i, diffs[i]
            for j in range(i + 1, max_look + 1):
                dist_base = sum(abs(frames[j][k] - baseline[k]) for k in range(0, fsz, 2)) / (fsz / 2) / 255.0
                if dist_base > peak_score:
                    peak_score, peak_i = dist_base, j
                if dist_base < diffs[i] * 0.25 and j > i:
                    best_return = j
                    break
            if best_return is not None and (best_return - i) <= int(fps * 1.0):
                hot_box, full_box = find_hottest_region(baseline, frames[peak_i], lw, lh, width, height)
                spikes.append({
                    "id": f"m{len(spikes) + 1}",
                    "start": round(i / fps, 2),
                    "peak": round(peak_i / fps, 2),
                    "end": round(best_return / fps, 2),
                    "duration_ms": int(round((best_return - i) / fps * 1000)),
                    "changed_bbox": hot_box,
                    "full_changed_bbox": full_box,
                    "score": round(peak_score, 4),
                })
                i = best_return + 1
                continue
        i += 1
    return spikes, time.time() - t0


def build_event_snapped_overview(video_path: Path, out_jpg: Path, events: dict, cols: int = 3, rows: int = 3) -> float:
    """Build a 1920x1080 3x3 overview JPEG whose tiles snap to key events (strokes, flickers, dwells, windows)."""
    t0 = time.time()
    dur = events["duration_s"]
    n = cols * rows
    # Start with evenly spaced anchors, then replace nearest slot with high-priority event timestamps!
    slots = [(dur * (k + 0.5) / n, "") for k in range(n)]
    priority_events = []
    for m in events.get("motion_spikes", []):
        priority_events.append((m["peak"], m["id"]))
    for s in events.get("strokes", []):
        priority_events.append((s["end"], s["id"]))
    for d in events.get("dwells", []):
        priority_events.append(((d["start"] + d["end"]) / 2.0, d["id"]))

    used_slots = set()
    for ev_t, ev_tag in priority_events:
        # Find nearest unused slot
        candidates = [(abs(slots[k][0] - ev_t), k) for k in range(n) if k not in used_slots]
        if not candidates:
            break
        _, best_k = min(candidates)
        slots[best_k] = (ev_t, ev_tag)
        used_slots.add(best_k)

    slots.sort(key=lambda x: x[0])
    tw, th = 1920 // cols, 1080 // rows
    grid = Image.new("RGB", (1920, 1080), (14, 16, 22))
    draw = ImageDraw.Draw(grid)
    f = get_font(17)
    for idx, (ts, tag) in enumerate(slots):
        tile = extract_frame_exact(video_path, ts, tw, th)
        r, c = divmod(idx, cols)
        x0, y0 = c * tw, r * th
        grid.paste(tile, (x0, y0))
        label = f"{fmt_ts(ts, 1)} [{tag}]" if tag else fmt_ts(ts, 1)
        pill_w = max(86, 12 + len(label) * 10)
        outline = (240, 100, 100) if tag.startswith("m") else ((91, 141, 239) if tag else (90, 105, 135))
        draw.rectangle([x0 + 8, y0 + 8, x0 + 8 + pill_w, y0 + 36], fill=(10, 12, 18), outline=outline, width=2 if tag else 1)
        draw.text((x0 + 15, y0 + 12), label, fill=(242, 246, 252), font=f)
    grid.save(out_jpg, "JPEG", quality=82, optimize=True)
    return time.time() - t0


def group_words_into_clauses(words: list[list], split_times: list[float]) -> list[dict]:
    if not words:
        return []
    clauses = []
    cur_start, cur_end, cur_words = words[0][0], words[0][1], [words[0][2]]
    for st, en, wd in words[1:]:
        crossed_split = any(cur_end <= sp <= st + 0.15 for sp in split_times)
        sent_end = cur_words[-1].endswith((".", "?", "!"))
        if st - cur_end >= 0.45 or crossed_split or (sent_end and (st - cur_end >= 0.15 or (en - cur_start) > 4.0)):
            clauses.append({"start": cur_start, "end": cur_end, "text": " ".join(cur_words)})
            cur_start, cur_end, cur_words = st, en, [wd]
        else:
            cur_end = en
            cur_words.append(wd)
    clauses.append({"start": cur_start, "end": cur_end, "text": " ".join(cur_words)})
    return clauses


def render_readme(events: dict, rec_name: str, mp4_bytes: int) -> str:
    dur = events["duration_s"]
    w, h, fps = events["width"], events["height"], events["fps"]
    mb = mp4_bytes / (1024 * 1024)
    video_note = "< 20 MB, direct watch OK (1 fps, low-res)" if mb < 20.0 else ">= 20 MB, use overview.jpg or `cysms clip`"

    apps = []
    for win in events.get("windows", []):
        tag = f"{win['app']} (`{win['title']}`)"
        if tag not in apps:
            apps.append(tag)
    apps_str = ", ".join(apps) if apps else "Unknown"

    sig_parts = []
    for key, label in [("strokes", "stroke"), ("clicks", "click"), ("motion_spikes", "fast flicker"), ("dwells", "pointer dwell")]:
        arr = events.get(key, [])
        if arr:
            sig_parts.append(f"{len(arr)} {label} ({', '.join(x['id'] for x in arr)})")
    if events.get("scrolls"):
        sig_parts.append(f"{len(events['scrolls'])} scroll")

    lines = [
        f"# Screen Recording — {rec_name}",
        "",
        f"- **Duration:** {fmt_ts(dur, 1)} ({dur:.1f}s) · **Video:** {w}x{h} @ {fps} fps ({mb:.1f} MB)",
        f"- **Apps:** {apps_str}",
        f"- **Signals:** {', '.join(sig_parts) if sig_parts else 'none'}",
        f"- **Files:** `overview.jpg` (3x3 event-snapped scan), `recording.mp4` ({video_note}), `audio.m4a`, `events.json`",
        f"- **Index status:** {events.get('index_status', 'complete')}",
        "",
        "## Fused Timeline",
        "",
    ]

    split_times = [w["t"] for w in events.get("windows", []) if w["t"] > 0] + [s["start"] for s in events.get("strokes", [])]
    items = []
    for win in events.get("windows", []):
        items.append((win["t"], 0, f"- **{fmt_ts(win['t'])}** `[window]` {win['app']} — `{win['title']}`"))
    for cl in group_words_into_clauses(events.get("words", []), split_times):
        items.append((cl["start"], 1, f"- **{fmt_ts(cl['start'])}–{fmt_ts(cl['end'])}** `\"`{cl['text']}`\"`"))
    for s in events.get("strokes", []):
        b = s["bbox"]
        items.append((s["start"], 2, f"  - **{fmt_ts(s['start'])}–{fmt_ts(s['end'])}** `[stroke {s['id']}]` region `({b[0]},{b[1]}..{b[2]},{b[3]})`"))
    for c in events.get("clicks", []):
        items.append((c["t"], 2, f"  - **{fmt_ts(c['t'])}** `[click {c['id']}]` {c['button']}-click at `({c['x']},{c['y']})`"))
    for m in events.get("motion_spikes", []):
        b = m["changed_bbox"]
        items.append((m["start"], 2, f"  - **{fmt_ts(m['start'], 2)}–{fmt_ts(m['end'], 2)}** `[motion {m['id']}]` {m['duration_ms']} ms spike (peak `{m['peak']:.2f}s`, hotspot `{b[0]},{b[1]}..{b[2]},{b[3]}`)"))
    for sc in events.get("scrolls", []):
        items.append((sc["start"], 2, f"  - **{fmt_ts(sc['start'])}–{fmt_ts(sc['end'])}** `[scroll]` dy={sc['dy']} at `({sc['x']},{sc['y']})`"))
    for d in events.get("dwells", []):
        items.append((d["start"], 3, f"  - **{fmt_ts(d['start'])}–{fmt_ts(d['end'])}** `[dwell {d['id']}]` pointer pauses at `({d['x']},{d['y']})`"))

    items.sort(key=lambda it: (it[0], it[1]))
    for _, _, txt in items:
        lines.append(txt)

    lines.extend([
        "",
        "## Inspect closer (`cysms`)",
        "",
        "Do not read small text from `overview.jpg` or `recording.mp4`. Fetch 1:1 PNGs with `cysms`:",
        "",
        "```sh",
        "cysms frame  <dir> s1 --focus                 # sharp 1:1 crop of stroke/click/dwell/motion id",
        "cysms frame  <dir> d3 --focus --clean         # sharp crop around pointer + clean unoccluded view",
        "cysms frame  <dir> @word:\"line 48\" --focus --clean",
        "cysms frame  <dir> 1.0 d1 --compare --focus   # one 1:1 image comparing two moments",
        "cysms motion <dir> 9.5..11.5 --strip          # before / peak / after native strip for a flicker",
        "cysms grid   <dir> 16..24                     # 3x3 contact sheet for any time range",
        "cysms clip   <dir> 0..90                      # <15 MB playable clip (for long videos)",
        "```",
        "",
    ])
    return "\n".join(lines)


def pack_from_raw(raw_dir: Path, out_dir: Path) -> None:
    if out_dir.exists():
        shutil.rmtree(out_dir)
    out_dir.mkdir(parents=True, exist_ok=True)
    shutil.copy2(raw_dir / "recording.mp4", out_dir / "recording.mp4")
    if (raw_dir / "audio.m4a").exists():
        shutil.copy2(raw_dir / "audio.m4a", out_dir / "audio.m4a")

    tel_path = raw_dir / "capture_telemetry.json"
    if tel_path.exists():
        tel = json.loads(tel_path.read_text())
        words = [[w["start"], w["end"], w["word"]] for w in tel.get("words", [])]
        pointer = [[p["t"], p["x"], p["y"]] for p in tel.get("pointer", [])]
        windows = [e for e in tel.get("events", []) if e["type"] == "window"]
        strokes, clicks, scroll_raw = [], [], []
        for e in tel.get("events", []):
            if e["type"] == "stroke":
                strokes.append({
                    "id": f"s{len(strokes) + 1}",
                    "start": e["t"],
                    "end": e["end"],
                    "color": e.get("color", "#5B8DEF"),
                    "bbox": e["bbox"],
                    "points": [[p["t"], p["x"], p["y"]] for p in e["points"]],
                })
            elif e["type"] == "click":
                clicks.append({"id": f"c{len(clicks) + 1}", "t": e["t"], "button": e["button"], "x": e["x"], "y": e["y"]})
            elif e["type"] == "scroll":
                scroll_raw.append(e)
        scrolls = []
        if scroll_raw:
            scrolls.append({
                "start": scroll_raw[0]["t"],
                "end": scroll_raw[-1]["t"],
                "dy": sum(s["dy"] for s in scroll_raw),
                "x": scroll_raw[0]["x"],
                "y": scroll_raw[0]["y"],
            })
        dur, w, h, fps = tel["duration_s"], tel["width"], tel["height"], tel["fps"]
        transcript = tel["transcript"]
    else:
        probe = json.loads(subprocess.check_output([
            "ffprobe", "-v", "error", "-show_entries", "format=duration:stream=width,height,r_frame_rate",
            "-of", "json", str(out_dir / "recording.mp4")
        ]))
        vstream = next(s for s in probe["streams"] if "width" in s)
        num, den = map(int, vstream["r_frame_rate"].split("/"))
        dur, w, h, fps = float(probe["format"]["duration"]), int(vstream["width"]), int(vstream["height"]), num / den
        words, pointer, windows, strokes, clicks, scrolls, transcript = [], [], [], [], [], [], ""

    dwells = detect_dwells(pointer, clicks, scrolls, strokes)
    spikes, spike_s = detect_motion_spikes(out_dir / "recording.mp4", w, h, fps)

    events = {
        "schema_version": 1,
        "duration_s": dur,
        "width": w,
        "height": h,
        "fps": fps,
        "video_bytes": (out_dir / "recording.mp4").stat().st_size,
        "index_status": "complete",
        "transcript": transcript,
        "words": words,
        "windows": windows,
        "strokes": strokes,
        "clicks": clicks,
        "keys": [],
        "scrolls": scrolls,
        "dwells": dwells,
        "motion_spikes": spikes,
        "pointer": pointer,
    }
    ov_s = build_event_snapped_overview(out_dir / "recording.mp4", out_dir / "overview.jpg", events)
    (out_dir / "events.json").write_text(json.dumps(events, separators=(",", ":")))
    (out_dir / "README.md").write_text(render_readme(events, out_dir.name, (out_dir / "recording.mp4").stat().st_size))

    print(f"Packed {out_dir.name}: dwells={len(dwells)} spikes={len(spikes)} (motion={spike_s:.2f}s, overview={ov_s:.2f}s)")
    for sp in spikes:
        print(f"  spike {sp['id']}: {sp['start']}..{sp['end']}s ({sp['duration_ms']}ms) hotspot={sp['changed_bbox']}")


if __name__ == "__main__":
    root = Path(__file__).resolve().parent
    pack_from_raw(root / "rec_40s_raw", root / "rec_40s_packed")
    miss_raw = root / "rec_flicker_miss_raw"
    miss_raw.mkdir(exist_ok=True)
    shutil.copy2(root / "probes" / "flicker_miss_probe.mp4", miss_raw / "recording.mp4")
    pack_from_raw(miss_raw, root / "rec_flicker_miss_packed")
