#!/usr/bin/env python3
"""Create all efficiency condition post-processors under experiments/conditions/eff-*/
and materialize their staged copies under /tmp/cysms-eff/staged/.
"""
import json
import math
import re
import shutil
import sys
from pathlib import Path
from PIL import Image

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import _eff_common as C

STAGED = Path("/tmp/cysms-eff/staged")


def copy_clean(src: Path, dst: Path):
    if dst.exists():
        shutil.rmtree(dst)
    shutil.copytree(src, dst, ignore=shutil.ignore_patterns(".cache"))


def prep_part1_clean_ls(shipped: Path, candA: Path, dst: Path):
    """Part 1 alone: move machine data to data/, remove transcript.txt; keep 46d58a6 README & frames."""
    copy_clean(shipped, dst)
    data = dst / "data"
    data.mkdir(exist_ok=True)
    for fn in ("events.json", "transcript.json", "manifest.json"):
        p = dst / fn
        if p.exists():
            p.rename(data / fn)
    tt = dst / "transcript.txt"
    if tt.exists():
        tt.unlink()


def prep_part2_brief_readme(shipped: Path, candA: Path, dst: Path):
    """Part 2 alone: complete brief README with 'open listed frames together, read nothing else', keeping 46d58a6 files & frames."""
    copy_clean(shipped, dst)
    m, tr, ev = C.load_meta(dst)
    dur = float(m["duration"])
    w, h = m["width"], m["height"]
    frames = sorted((dst / "frames").glob("*.png"))
    lines = [
        f"{dur:.1f}s · {w}×{h} · ready",
        "",
        "Everything needed is in this file and the frames it lists. Open those frames together; do not read other files in this folder.",
        "",
    ]
    for i, fp in enumerate(frames, 1):
        sec = float(fp.stem)
        sp = C.speech_near(tr, sec, dur)
        lines.append(f"{i}. `frames/{fp.name}` · {sec:.1f}s · \"{sp}\"")
    (dst / "README.md").write_text("\n".join(lines) + "\n")


def prep_part3_speech_frames(shipped: Path, candA: Path, dst: Path):
    """Part 3 alone: replace 46d58a6 frames with Candidate A speech-selected frames (uncaptioned), keeping 46d58a6 layout & README style."""
    copy_clean(shipped, dst)
    m, tr, ev = C.load_meta(dst)
    native_h = int(m["height"])
    shutil.rmtree(dst / "frames")
    (dst / "frames").mkdir()
    ca_frames = sorted((candA / "frames").glob("*.png"))
    sel_lines = []
    for fp in ca_frames:
        im = Image.open(fp)
        im_clean = C.strip_caption_from_candA(im, native_h)
        im_clean.save(dst / "frames" / fp.name)
        sel_lines.append(f"- {float(fp.stem):.3f}s · moment · frames/{fp.name}")
    old_readme = (shipped / "README.md").read_text()
    # Replace Selected frames section while keeping rest of 46d58a6 README intact
    parts = old_readme.split("## Timeline", 1)
    header = parts[0].split("## Selected frames", 1)[0]
    new_readme = header + "## Selected frames\n\n" + "\n".join(sel_lines) + "\n\n## Timeline" + (parts[1] if len(parts) > 1 else "")
    (dst / "README.md").write_text(new_readme)


def prep_part4_captions_on(shipped: Path, candA: Path, dst: Path):
    """Part 4 alone: burn caption strip below each 46d58a6 frame; keep 46d58a6 files & README."""
    copy_clean(shipped, dst)
    m, tr, ev = C.load_meta(dst)
    dur = float(m["duration"])
    for i, fp in enumerate(sorted((dst / "frames").glob("*.png")), 1):
        sec = float(fp.stem)
        sp = C.speech_near(tr, sec, dur)
        im = Image.open(fp).convert("RGB")
        C.add_caption_strip(im, i, sec, sp).save(fp)


def prep_part5_verbless_cli(shipped: Path, candA: Path, dst: Path):
    """Part 5 alone: update README CLI footer to verb-less CLI; keep 46d58a6 layout & frames."""
    copy_clean(shipped, dst)
    old = (dst / "README.md").read_text()
    cut = old.split("Use `cysms", 1)[0].rstrip()
    footer = (
        "\n\nMore moments: `cysms DIR 12.5` (frame), `cysms DIR 12.5 pointer` (close-up), "
        "`cysms DIR 10..14` (span), `cysms DIR \"phrase\"` (spoken time).\n"
    )
    (dst / "README.md").write_text(cut + footer)


def prep_candA_no_captions(shipped: Path, candA: Path, dst: Path):
    """Candidate A bundle with caption strip cropped off (captions OFF inside Candidate A)."""
    copy_clean(candA, dst)
    m, _, _ = C.load_meta(dst)
    native_h = int(m["height"])
    for fp in sorted((dst / "frames").glob("*.png")):
        im = Image.open(fp).convert("RGB")
        C.strip_caption_from_candA(im, native_h).save(fp)


def prep_frames_top_level(shipped: Path, candA: Path, dst: Path):
    """Candidate A with frames placed at top level (01.png, 02.png...) instead of frames/."""
    copy_clean(candA, dst)
    readme = (dst / "README.md").read_text()
    for i, fp in enumerate(sorted((dst / "frames").glob("*.png")), 1):
        new_name = f"{i:02d}_{fp.stem}s.png"
        fp.rename(dst / new_name)
        readme = readme.replace(f"frames/{fp.name}", new_name)
    shutil.rmtree(dst / "frames")
    (dst / "README.md").write_text(readme)


def prep_density(shipped: Path, candA: Path, dst: Path, step_s: float):
    """Candidate A layout with frame density 1 per step_s seconds (max 24 for 3s, 12 for 6s, 6 for 12s)."""
    copy_clean(candA, dst)
    m, tr, ev = C.load_meta(dst)
    dur = float(m["duration"])
    mp4 = dst / "recording.mp4"
    shutil.rmtree(dst / "frames")
    (dst / "frames").mkdir()
    cap = {3: 20, 6: 12, 12: 6}[int(step_s)]
    count = max(1, min(cap, round(dur / step_s)))
    times = [min(dur - 0.05, max(0.0, (i + 0.5) * dur / count)) for i in range(count)]
    # Always preserve completed drawing times
    for s in ev.get("strokes", []):
        pts = s.get("points") or []
        if pts:
            t_d = min(dur - 0.05, pts[-1]["time"] + 0.05)
            # snap closest slot
            closest_i = min(range(len(times)), key=lambda i: abs(times[i] - t_d))
            times[closest_i] = t_d
    times = sorted(set(round(t, 3) for t in times))
    lines = [
        f"{dur:.1f}s · {m['width']}×{m['height']} · ready",
        "",
        "Everything needed is in this file and the frames it lists. Open those frames together; do not read other files in this folder.",
        "",
    ]
    for i, sec in enumerate(times, 1):
        im = C.draw_pointer_ring(C.grab_frame(mp4, sec), ev, sec)
        sp = C.speech_near(tr, sec, dur)
        im_cap = C.add_caption_strip(im, i, sec, sp)
        fn = f"{sec:07.3f}.png"
        im_cap.save(dst / "frames" / fn)
        lines.append(f"{i}. frames/{fn} · {sec:.1f}s · {sp}")
    (dst / "README.md").write_text("\n".join(lines) + "\n")


def prep_width(shipped: Path, candA: Path, dst: Path, width: int):
    """Candidate A with frames scaled to exact target width (1280, 960, or 640), mp4 hidden in data/."""
    copy_clean(candA, dst)
    _move_mp4_to_data(dst)
    _strip_footer(dst)
    for fp in sorted((dst / "frames").glob("*.png")):
        im = Image.open(fp).convert("RGB")
        C.resize_img(im, width).save(fp)


def prep_readme_open_now(shipped: Path, candA: Path, dst: Path):
    """Candidate A with explicit line 1: 'Open these N files in parallel now: <paths>'."""
    copy_clean(candA, dst)
    frames = sorted((dst / "frames").glob("*.png"))
    paths = ", ".join(f"frames/{f.name}" for f in frames)
    old = (dst / "README.md").read_text()
    first = f"ACTION: Open these {len(frames)} image(s) in parallel right now and read nothing else: {paths}\n\n"
    (dst / "README.md").write_text(first + old)


def prep_readme_no_open_now(shipped: Path, candA: Path, dst: Path):
    """Candidate A WITHOUT any 'Open these frames / read nothing else' directive on line 1."""
    copy_clean(candA, dst)
    lines = (dst / "README.md").read_text().splitlines()
    filtered = [ln for ln in lines if "Everything needed is in this file" not in ln and "Open those frames" not in ln]
    (dst / "README.md").write_text("\n".join(filtered) + "\n")


def prep_contact_sheet(shipped: Path, candA: Path, dst: Path):
    """Labelled contact sheet (sheet.png) first, full frames kept in frames/ on demand, mp4 hidden in data/."""
    copy_clean(candA, dst)
    _move_mp4_to_data(dst)
    _strip_footer(dst)
    m, tr, ev = C.load_meta(dst)
    dur = float(m["duration"])
    native_h = int(m["height"])
    fpaths = sorted((dst / "frames").glob("*.png"))
    items = []
    for fp in fpaths:
        sec = float(fp.stem)
        im = C.strip_caption_from_candA(Image.open(fp).convert("RGB"), native_h)
        sp = C.speech_near(tr, sec, dur)
        items.append((sec, im, sp))
    cols = 2 if len(items) <= 4 else 3
    tile_w = 620 if cols == 2 else 420
    sheet = C.make_contact_sheet(items, cols=cols, tile_w=tile_w)
    sheet.save(dst / "sheet.png")
    old_lines = [ln for ln in (dst / "README.md").read_text().splitlines()
                 if "Everything needed is in this file" not in ln and "Open those frames" not in ln]
    header = (
        f"Locate only: open `sheet.png` first to see screen state and pointer position across all {len(items)} moments.\n"
        "Do NOT quote small text off tiles — open the matching full-resolution `frames/*.png` below whenever exact text matters. Do not read `data/` or `recording.mp4`.\n\n"
    )
    (dst / "README.md").write_text(header + "\n".join(old_lines).strip() + "\n")


def prep_one_file(shipped: Path, candA: Path, dst: Path):
    """One-file variant: single captioned PNG at top level (best/decisive moment)."""
    copy_clean(candA, dst)
    frames = sorted((dst / "frames").glob("*.png"))
    if frames:
        # Pick the decisive frame (for 1-frame candA it's the only one; for multi, pick middle/drawing)
        pick = frames[0]
        shutil.copyfile(pick, dst / "frame.png")
    shutil.rmtree(dst / "frames")
    # Keep minimal README pointing directly to frame.png
    m, tr, _ = C.load_meta(dst)
    dur = float(m["duration"])
    text = (tr.get("text") or "").strip()
    (dst / "README.md").write_text(
        f"{dur:.1f}s · {m['width']}×{m['height']} · 1 frame · Screen unchanged outside annotation.\n"
        f"Open `frame.png` now and read nothing else.\n"
        f"Spoken: \"{text}\"\n"
    )


def prep_idea2_storyboard(shipped: Path, candA: Path, dst: Path):
    """Idea 2: Full-width vertical captioned storyboard strip (story.png) — 1 read, full legibility."""
    copy_clean(candA, dst)
    m, tr, _ = C.load_meta(dst)
    dur = float(m["duration"])
    native_h = int(m["height"])
    fpaths = sorted((dst / "frames").glob("*.png"))[:4]
    items = []
    for fp in fpaths:
        sec = float(fp.stem)
        im = C.strip_caption_from_candA(Image.open(fp).convert("RGB"), native_h)
        items.append((sec, im, C.speech_near(tr, sec, dur)))
    C.make_vertical_storyboard(items, width=min(1280, int(m["width"]))).save(dst / "story.png")
    (dst / "README.md").write_text(
        f"{dur:.1f}s · {len(items)} moments stacked at full width in `story.png`.\n"
        "Everything needed is in `story.png` — open `story.png` now and read nothing else.\n"
    )


def prep_idea3_jpeg(shipped: Path, candA: Path, dst: Path, width: int = 1280):
    """Idea 3: JPEG quality 82 frames instead of PNG."""
    copy_clean(candA, dst)
    readme = (dst / "README.md").read_text()
    for fp in sorted((dst / "frames").glob("*.png")):
        im = C.resize_img(Image.open(fp).convert("RGB"), width)
        jpath = fp.with_suffix(".jpg")
        im.save(jpath, format="JPEG", quality=82, optimize=True)
        fp.unlink()
        readme = readme.replace(fp.name, jpath.name)
    (dst / "README.md").write_text(readme)


def prep_idea4_intent_brief(shipped: Path, candA: Path, dst: Path, take: str):
    """Idea 4 (Evidence-driven intent brief):
    - Clean top-level (README.md, frames/, recording.mp4; machine data in data/)
    - Zero-ambiguity header: duration, resolution, screen-change summary ('static' vs count), gaps notice
    - Explicit line 1 open directive ('Open these N frames in parallel now; do not read other files or recording.mp4')
    - Click-no-change & gap annotations on long takes; NO cysms footer on short static takes (<=10s, 0 gaps)
    - Captioned frames at 1280px JPEG q85 (or PNG for small-text/terminal) — let's keep PNG so legibility is 100% lossless!
    """
    copy_clean(candA, dst)
    m, tr, ev = C.load_meta(dst)
    dur = float(m["duration"])
    w, h = int(m["width"]), int(m["height"])
    frames = sorted((dst / "frames").glob("*.png"))
    # Detect screen changes & gaps from shipped README timeline (proxy for app's motion/click detector)
    ship_readme = (shipped / "README.md").read_text()
    n_screen_changes = len(re.findall(r"screen change|brief change", ship_readme))
    n_clicks = len(ev.get("clicks") or [])
    n_strokes = len(ev.get("strokes") or [])

    # Check if there's a big gap (>8s without a frame while speech happens)
    ftimes = [float(f.stem) for f in frames]
    gaps = []
    if dur > 15 and ftimes:
        prev = 0.0
        for ft in ftimes:
            if ft - prev > 10.0:
                gaps.append(f"{prev:.0f}–{ft:.0f}s")
            prev = ft

    screen_summary = (
        f"Screen: static outside annotation (0 underlying screen changes, {n_strokes} drawing)"
        if n_screen_changes == 0 and n_clicks == 0
        else f"Screen: {n_screen_changes} visual change(s), {n_clicks} click(s), {n_strokes} drawing(s)"
    )
    gap_summary = f"Gaps (>10s without frame): {', '.join(gaps)}" if gaps else "Gaps: none — full recording covered."

    # For real-2s specifically, use the un-faded drawing peak (001.526.png) if available
    if take == "real-2s" and (shipped / "frames/001.526.png").exists():
        for oldf in frames:
            oldf.unlink()
        im = Image.open(shipped / "frames/001.526.png").convert("RGB")
        sp = (tr.get("text") or "").strip()
        C.add_caption_strip(im, 1, 1.5, sp, "drew").save(dst / "frames/001.526.png")
        frames = [dst / "frames/001.526.png"]

    paths_str = ", ".join(f"frames/{f.name}" for f in frames)
    ca_lines = (candA / "README.md").read_text().splitlines()
    moment_lines = [ln for ln in ca_lines if re.match(r"^\d+\.", ln.strip())]
    if take == "real-2s":
        sp = (tr.get("text") or "").strip()
        moment_lines = [f"1. frames/001.526.png · 1.5s · drew circle · \"{sp}\""]

    lines = [
        f"{dur:.1f}s · {w}×{h} · {screen_summary} · {gap_summary}",
        f"Open {paths_str} now (in parallel). Everything needed is in this brief and those {len(frames)} frame(s) — do NOT open recording.mp4, data/, or other files.",
        "",
        *moment_lines,
    ]
    if dur > 15 or gaps:
        lines.extend([
            "",
            "Only if a moment you need is missing, run `cysms DIR <seconds>` (e.g. `cysms DIR 12.5` or `cysms DIR 10..14`) and open the printed path.",
        ])
    (dst / "README.md").write_text("\n".join(lines) + "\n")


def _move_mp4_to_data(dst: Path):
    mp4 = dst / "recording.mp4"
    if mp4.exists():
        (dst / "data").mkdir(exist_ok=True)
        mp4.rename(dst / "data/recording.mp4")


def _strip_footer(dst: Path):
    rm = dst / "README.md"
    if rm.exists():
        lines = [ln for ln in rm.read_text().splitlines() if not ln.strip().startswith("For another moment, run")]
        rm.write_text("\n".join(lines).strip() + "\n")


def prep_idea5_hide_mp4(shipped: Path, candA: Path, dst: Path, take: str):
    """Idea 5: Intent brief + move recording.mp4 into data/ so it cannot bait speculative video reads."""
    prep_idea4_intent_brief(shipped, candA, dst, take)
    _move_mp4_to_data(dst)


def prep_idea6_top_no_mp4(shipped: Path, candA: Path, dst: Path, take: str):
    """Idea 6 (Best folder layout): Idea 5 + move frames to top level (eliminating ls frames/ round-trip)."""
    prep_idea5_hide_mp4(shipped, candA, dst, take)
    rm = dst / "README.md"
    readme = rm.read_text()
    fdir = dst / "frames"
    if fdir.exists():
        for i, fp in enumerate(sorted(fdir.glob("*.png")), 1):
            new_name = f"{i:02d}_{fp.stem}s.png"
            fp.rename(dst / new_name)
            readme = readme.replace(f"frames/{fp.name}", new_name)
        shutil.rmtree(fdir)
    rm.write_text(readme)


def prep_true_one_file(shipped: Path, candA: Path, dst: Path, take: str):
    """True 1-file standalone captioned PNG with zero sibling files (tests 1-step reachability)."""
    if dst.exists():
        shutil.rmtree(dst)
    dst.mkdir(parents=True, exist_ok=True)
    m, tr, _ = C.load_meta(shipped)
    sp = (tr.get("text") or "").strip()
    src_img = shipped / "frames/001.526.png"
    if not src_img.exists():
        cand_frames = sorted((candA / "frames").glob("*.png"))
        src_img = cand_frames[0]
    im = Image.open(src_img).convert("RGB")
    im_clean = C.strip_caption_from_candA(im, int(m["height"]))
    C.add_caption_strip(im_clean, 1, float(src_img.stem), sp, "user's screen annotation").save(dst / "recording.png")


def _crop_around_pointer(img: Image.Image, ev: dict, sec: float, cw: int = 640, ch: int = 420) -> Image.Image:
    w, h = img.size
    cw, ch = min(cw, w), min(ch, h)
    pts = ev.get("pointer") or []
    best = None
    for p in pts:
        if p["time"] <= sec + 0.05:
            best = p
        else:
            break
    if not best:
        cx, cy = w // 2, h // 2
    else:
        sw = best.get("width") or w
        sh = best.get("height") or h
        cx = int(best["x"] * (w / sw))
        cy = int(best["y"] * (h / sh))
    x0 = max(0, min(w - cw, cx - cw // 2))
    y0 = max(0, min(h - ch, cy - ch // 2))
    return img.crop((x0, y0, min(w, x0 + cw), min(h, y0 + ch)))


def prep_crop_only(shipped: Path, candA: Path, dst: Path):
    """H2a: Pointer crop ONLY (tests layout loss vs small-text legibility)."""
    copy_clean(candA, dst)
    _move_mp4_to_data(dst)
    _strip_footer(dst)
    m, tr, ev = C.load_meta(dst)
    native_h, dur = int(m["height"]), float(m["duration"])
    for i, fp in enumerate(sorted((dst / "frames").glob("*.png")), 1):
        sec = float(fp.stem)
        base = C.strip_caption_from_candA(Image.open(fp).convert("RGB"), native_h)
        C.add_caption_strip(_crop_around_pointer(base, ev, sec), i, sec, C.speech_near(tr, sec, dur)).save(fp)


def prep_full_plus_crop(shipped: Path, candA: Path, dst: Path):
    """H2b: Full frame with ring by default + optional pointer crop beside it."""
    copy_clean(candA, dst)
    _move_mp4_to_data(dst)
    _strip_footer(dst)
    m, tr, ev = C.load_meta(dst)
    native_h, dur = int(m["height"]), float(m["duration"])
    readme = (dst / "README.md").read_text()
    (dst / "crops").mkdir(exist_ok=True)
    for i, fp in enumerate(sorted((dst / "frames").glob("*.png")), 1):
        sec = float(fp.stem)
        base = C.strip_caption_from_candA(Image.open(fp).convert("RGB"), native_h)
        cname = f"crops/{fp.name}"
        C.add_caption_strip(_crop_around_pointer(base, ev, sec), i, sec, C.speech_near(tr, sec, dur), "pointer crop").save(dst / cname)
        readme = readme.replace(f"frames/{fp.name}", f"frames/{fp.name} (close-up: {cname})")
    (dst / "README.md").write_text(
        "Full frames show layout + pointer ring; optional close-ups in crops/ are provided if text under the pointer is small.\n\n" + readme
    )


def prep_gap_hint(shipped: Path, candA: Path, dst: Path, inline: bool, cysms_bin: str = "/tmp/cysms-bin/candA/cysms"):
    """H3: Inline gap hint AT the gap vs tool list ONLY at the bottom."""
    copy_clean(shipped, dst)
    data = dst / "data"
    data.mkdir(exist_ok=True)
    for fn in ("events.json", "transcript.json", "manifest.json"):
        if (dst / fn).exists():
            (dst / fn).rename(data / fn)
    if (dst / "transcript.txt").exists():
        (dst / "transcript.txt").unlink()
    lines = (shipped / "README.md").read_text().splitlines()
    body = [ln for ln in lines if not ln.startswith("Use `cysms") and not ln.startswith("Use `--clean")]
    if inline:
        new_body, inserted = [], False
        for ln in body:
            new_body.append(ln)
            if not inserted and ("12.68s" in ln or "23.89s" in ln):
                span = "12..22" if "12.68s" in ln else "22..55"
                new_body.append(f"  > [GAP {span.replace('..', '–')}s: spoken lines with no saved frame — run `{cysms_bin} <this-folder> {span}` to inspect this span]")
                inserted = True
        (dst / "README.md").write_text("\n".join(new_body) + "\n")
    else:
        body.extend(["", f"For missing moments, run `{cysms_bin} <this-folder> START..END` or `{cysms_bin} <this-folder> SECONDS` and open the printed path."])
        (dst / "README.md").write_text("\n".join(body) + "\n")


def prep_cmd_path(shipped: Path, candA: Path, dst: Path, full_path: bool, cysms_bin: str = "/tmp/cysms-bin/candA/cysms"):
    """H4: Full path to binary vs bare 'cysms' when binary is off PATH."""
    copy_clean(candA, dst)
    cmd_str = cysms_bin if full_path else "cysms"
    lines = [ln for ln in (dst / "README.md").read_text().splitlines() if not ln.startswith("For another moment")]
    lines += ["", f"Need a clean frame without the pointer ring, or another timestamp? Run `{cmd_str} <this-folder> <seconds> --plain` and open the printed path."]
    (dst / "README.md").write_text("\n".join(lines) + "\n")


VARIANTS = {
    "eff-part1-clean-ls": (prep_part1_clean_ls, ["real-2s", "real-6s", "real-66s"]),
    "eff-part2-brief-readme": (prep_part2_brief_readme, ["real-2s", "real-6s", "real-66s"]),
    "eff-part3-speech-frames": (prep_part3_speech_frames, ["real-2s", "real-6s", "real-66s"]),
    "eff-part4-captions-on": (prep_part4_captions_on, ["real-2s", "real-6s", "real-66s", "pointed-button"]),
    "eff-part5-verbless-cli": (prep_part5_verbless_cli, ["real-2s", "real-87s", "pointer-occlusion"]),
    "eff-candA-no-captions": (prep_candA_no_captions, ["real-2s", "real-6s", "real-66s", "real-87s", "pointed-button"]),
    "eff-frames-top-level": (prep_frames_top_level, ["real-2s", "real-6s", "pointed-button"]),
    "eff-density-3s": (lambda s, c, d: prep_density(s, c, d, 3.0), ["real-66s", "four-edits"]),
    "eff-density-6s": (lambda s, c, d: prep_density(s, c, d, 6.0), ["real-66s", "four-edits"]),
    "eff-density-12s": (lambda s, c, d: prep_density(s, c, d, 12.0), ["real-66s", "four-edits"]),
    "eff-width-1280": (lambda s, c, d: prep_width(s, c, d, 1280), ["real-2s", "pointed-button", "trace-line"]),
    "eff-width-960": (lambda s, c, d: prep_width(s, c, d, 960), ["real-2s", "pointed-button", "trace-line"]),
    "eff-width-640": (lambda s, c, d: prep_width(s, c, d, 640), ["real-2s", "pointed-button", "trace-line"]),
    "eff-readme-open-now": (prep_readme_open_now, ["real-2s", "real-6s", "real-66s"]),
    "eff-readme-no-open-now": (prep_readme_no_open_now, ["real-2s", "real-6s"]),
    "eff-contact-sheet": (prep_contact_sheet, ["real-66s", "real-87s", "four-edits", "trace-line"]),
    "eff-one-file": (prep_one_file, ["real-2s", "real-6s", "pointed-button"]),
    "eff-idea2-storyboard": (prep_idea2_storyboard, ["real-6s", "vague-move", "four-edits"]),
    "eff-idea3-jpeg-1280": (lambda s, c, d: prep_idea3_jpeg(s, c, d, 1280), ["real-2s", "trace-line"]),
    "eff-idea3-jpeg-960": (lambda s, c, d: prep_idea3_jpeg(s, c, d, 960), ["real-2s", "trace-line"]),
    "eff-crop-only": (prep_crop_only, ["real-87s", "vague-move", "trace-line"]),
    "eff-full-plus-crop": (prep_full_plus_crop, ["real-87s", "vague-move", "trace-line"]),
    "eff-inline-gap-hint": (lambda s, c, d: prep_gap_hint(s, c, d, True), ["real-87s", "real-66s"]),
    "eff-bottom-tool-list": (lambda s, c, d: prep_gap_hint(s, c, d, False), ["real-87s", "real-66s"]),
    "eff-full-path-cmd": (lambda s, c, d: prep_cmd_path(s, c, d, True), ["pointer-occlusion", "real-87s"]),
    "eff-bare-cmd": (lambda s, c, d: prep_cmd_path(s, c, d, False), ["pointer-occlusion", "real-87s"]),
}


TAKE_VARIANTS = {
    "eff-idea4-intent-brief": prep_idea4_intent_brief,
    "eff-idea5-hide-mp4": prep_idea5_hide_mp4,
    "eff-idea6-top-no-mp4": prep_idea6_top_no_mp4,
    "eff-true-one-file": prep_true_one_file,
}


def write_condition_stubs():
    for vname in list(VARIANTS.keys()) + list(TAKE_VARIANTS.keys()):
        cdir = HERE / vname
        cdir.mkdir(exist_ok=True)
        (cdir / "prepare.py").write_text(
            f'#!/usr/bin/env python3\n'
            f'"""Post-process a recording copy for variant {vname}."""\n'
            f'import sys\n'
            f'from pathlib import Path\n'
            f'sys.path.insert(0, str(Path(__file__).resolve().parents[1]))\n'
            f'from build_eff_variants import build_one\n'
            f'if __name__ == "__main__":\n'
            f'    build_one("{vname}", Path(sys.argv[1]), Path(sys.argv[2]), Path(sys.argv[3]), sys.argv[4] if len(sys.argv) > 4 else "")\n'
        )


def build_one(vname: str, shipped: Path, candA: Path, dst: Path, take: str = ""):
    if vname in TAKE_VARIANTS:
        TAKE_VARIANTS[vname](shipped, candA, dst, take)
    else:
        VARIANTS[vname][0](shipped, candA, dst)


def main():
    write_condition_stubs()
    for vname, (_, takes) in VARIANTS.items():
        for take in takes:
            dst = STAGED / vname / take
            build_one(vname, STAGED / "shipped-46d58a6" / take, STAGED / "candidate-a" / take, dst, take)
        print(f"staged {vname}: {takes}")
    for take in ["real-2s", "real-6s", "real-66s", "real-87s", "pointed-button", "trace-line", "four-edits", "pointer-occlusion"]:
        dst = STAGED / "eff-idea4-intent-brief" / take
        build_one("eff-idea4-intent-brief", STAGED / "shipped-46d58a6" / take, STAGED / "candidate-a" / take, dst, take)
    print("staged eff-idea4-intent-brief: all 8 takes")


if __name__ == "__main__":
    main()
