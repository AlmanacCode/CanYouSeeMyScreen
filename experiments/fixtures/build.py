#!/usr/bin/env python3
"""Render scripted screen captures with Pillow, Apple speech and FFmpeg."""
import argparse
from bisect import bisect_right
from functools import lru_cache
import json
from pathlib import Path
import subprocess
import tempfile
import wave

from PIL import Image, ImageDraw, ImageFont
from scenarios import SCENARIOS

ROOT = Path(__file__).resolve().parent
WIDTH, HEIGHT, FPS = 1920, 1080, 30
AUDIO_RATE = 24000
NAV = ["Overview", "Shipment queue", "Dispatch activity", "Outbound rules", "January reconciliation", "Export settings", "Worker terminal"]
COMPANIES = ["Cedar House", "Northline Press", "Fern Paper", "Studio Basin", "Harbor Goods", "Winterfield", "Oxbow Works", "Birch Supply"]
BACKGROUND = "#f3f5f7"
TEXT = "#172336"
MUTED = "#536277"
BORDER = "#dce2e9"
BLUE = "#2857c4"
WHITE = "#ffffff"


@lru_cache
def font(size, bold=False, mono=False):
    family = "Menlo.ttc" if mono else "HelveticaNeue.ttc"
    return ImageFont.truetype(f"/System/Library/Fonts/{family}", size, index=1 if bold else 0)


def label(draw, x, y, value, size=16, color=TEXT, bold=False, mono=False):
    draw.text((x, y), value, fill=color, font=font(size, bold, mono), anchor="lt")


def button(draw, x, y, width, value, primary=False):
    draw.rounded_rectangle((x, y, x + width, y + 36), radius=6,
                           fill=BLUE if primary else WHITE, outline=BLUE if primary else BORDER)
    draw.text((x + width / 2, y + 19), value, font=font(14), anchor="mm", fill=WHITE if primary else TEXT)


def base(page):
    title, view = page["page"], page["view"]
    terminal = view == "terminal"
    image = Image.new("RGB", (WIDTH, HEIGHT), BACKGROUND)
    d = ImageDraw.Draw(image)
    d.rectangle((0, 0, WIDTH, 25), fill="#152236")
    label(d, 15, 5, "◆   Terminal    Shell    Edit    View    Window    Help" if terminal else
          "◆   Browser    File    Edit    View    History    Bookmarks    Window    Help", 13, WHITE)
    label(d, 1712, 5, "Wi-Fi     92%     Tue  10:42", 13, WHITE)
    d.rectangle((0, 26, WIDTH, 69), fill="#dfe5ed" if not terminal else "#252c3b")
    for i, color in enumerate(("#f26e67", "#efb94d", "#61bb68")):
        d.ellipse((14 + i * 20, 42, 25 + i * 20, 53), fill=color)
    if terminal:
        label(d, 795, 41, "exports  —  zsh  —  192×56", 15, "#ccd3df")
        return image
    for i, tab in enumerate((title, "Support inbox", "Release checklist")):
        x = 89 + i * 212
        d.rounded_rectangle((x, 32, x + 206, 70), radius=9, fill=WHITE if i == 0 else "#d1d9e6")
        label(d, x + 14, 43, tab, 14)
        label(d, x + 184, 43, "×", 14, MUTED)
    d.rectangle((0, 70, WIDTH, 114), fill=WHITE)
    label(d, 19, 85, "←     →     ⟳", 16, MUTED)
    d.rounded_rectangle((120, 76, 1850, 105), radius=13, fill="#edf1f6")
    label(d, 137, 84, "◈   console.fieldwork.example / " + title.lower().replace(" ", "-"), 14, MUTED)
    d.rectangle((0, 115, WIDTH, 163), fill=WHITE, outline=BORDER)
    label(d, 24, 129, "◈  Fieldwork", 20, BLUE, True)
    label(d, 297, 132, "Operations  /  " + title, 15, MUTED)
    label(d, 1591, 132, "EU Operations     •     Sandbox workspace", 15, MUTED)
    left = 80 if page.get("collapsed") else 264
    d.rectangle((0, 164, left - 1, HEIGHT), fill="#17263a")
    label(d, 22, 181, "OPS" if left == 80 else "OPERATIONS WORKSPACE", 12, "#9baec6", True)
    for index, nav in enumerate(NAV):
        y = 202 + index * 32
        if nav == title:
            d.rounded_rectangle((11, y - 5, left - 16, y + 22), radius=5, fill="#304d77")
        label(d, 26, y, ("◈  " + nav) if left > 80 else "◈", 14, "#eef3fa" if nav == title else "#b9c8dc")
    label(d, 27, 1007, "Production sandbox" if left > 80 else "◉", 13, "#9baec6")
    return image


def title_area(d, x, title, subtitle):
    label(d, x, 208, title, 36, bold=True)
    label(d, x, 263, subtitle, 17, MUTED)


def table(d, page):
    x = 110 if page.get("collapsed") else 308
    right = 1830
    activity = page["page"] == "Dispatch activity"
    title_area(d, x, page["page"], "Track fulfillment, delivery and warehouse activity for your team.")
    for offset, name, number in [(0, "Open shipments", "1,248"), (251, "In transit", "684"), (502, "Delivery exceptions", "17")]:
        d.rounded_rectangle((x + offset, 300, x + offset + 224, 384), radius=8, fill=WHITE, outline=BORDER)
        label(d, x + offset + 16, 313, name, 14, MUTED)
        label(d, x + offset + 16, 341, number, 25, bold=True)
    button(d, 1518, 345, 119, page.get("filter_name", "All statuses"))
    button(d, 1652, 345, 114, "Bulk archive")
    button(d, 1777, 345, 52, "CSV")
    d.rectangle((x, 415, right, 457), fill="#e7edf5", outline=BORDER)
    offsets = (24, 164, 384, 533, 731, 900, 1052, 1235)
    headers = ("Shipment", "Recipient", "Warehouse", "Service", "Delivery status", "Created", "Updated", "Owner")
    if activity:
        headers = ("Event", "Recipient", "Warehouse", "Action", "Result", "Started", "Updated", "Owner")
    for offset, heading in zip(offsets, headers):
        label(d, x + offset, 432, heading, 14, MUTED, True)
    for i in range(52):
        y = 461 + 32 * i
        d.rectangle((x, y, right, y + 31), fill=WHITE if i % 2 == 0 else "#f9fbfd", outline="#e6ecf2")
        company = COMPANIES[i % len(COMPANIES)]
        status = ["Delivered", "In transit", "Processing", "Ready to ship", "Exception"][i % 5]
        fields = (
            f"SH-{1044 + i}", company, ["Dock 4", "East Annex", "West Depot", "Dock 2"][i % 4],
            ["Ground", "Priority", "Parcel", "Ground"][i % 4], status, f"Jan {31 - i % 22}, 09:{i % 60:02}",
            f"10:{(i * 3 + 12) % 60:02} AM", ["Ops East", "Ops West", "Fulfillment"][i % 3],
        )
        if activity:
            fields = (f"EV-{8211 - i}", *fields[1:3], ["Export", "Retry", "Manual check"][i % 3],
                      ["Finished", "Scheduled", "Finished", "Skipped"][i % 4], *fields[5:])
        for offset, value in zip(offsets, fields):
            label(d, x + offset, y + 8, value, 14, "#137157" if offset == 731 else TEXT)
        label(d, 1781, y + 7, "•••", 15, MUTED)


def rules(d, page):
    title_area(d, 308, "Outbound rules", "Route shipment events to the systems that depend on them.")
    if page.get("footer_code"):
        label(d, 1445, 990, "Build", 11, MUTED, mono=True)
        label(d, 1510, 990, page["footer_code"], 11, TEXT, mono=True)
    button(d, 1385, 228, 92, "Cancel")
    button(d, 1489, 228, 122, "Test delivery")
    button(d, 1622, 228, 114, "Save rule", True)
    for i, (name, desc, value) in enumerate([
        ("Rule name", "Use a name that's easy to find in the activity log.", "Send warehouse dispatch notice"),
        ("Trigger", "The rule runs when this shipment event occurs.", "Shipment dispatched"),
        ("Destination", "Origin for the receiving endpoint.", "https://dispatch.example/warehouse/events"),
        ("Retry policy", "Failed deliveries are queued for a later attempt.", "Back off after 3 failures"),
        ("Owner", "This team receives notification of failed deliveries.", "Warehouse Operations"),
    ]):
        y = 321 + i * 125
        d.rounded_rectangle((308, y, 1735, y + 105), radius=7, fill=WHITE, outline=BORDER)
        label(d, 336, y + 17, name, 20, bold=True)
        label(d, 336, y + 51, desc, 14, MUTED)
        d.rounded_rectangle((1062, y + 28, 1690, y + 72), radius=5, outline=BORDER)
        label(d, 1080, y + 42, value, 15)


def settings(d):
    title_area(d, 308, "Export settings", "Workspace defaults for scheduled and manual shipment exports.")
    d.rounded_rectangle((308, 322, 1750, 884), radius=8, fill=WHITE, outline=BORDER)
    label(d, 346, 360, "Shipment export options", 23, bold=True)
    rows = [
        ("Send export receipts", "Send a receipt to the operations inbox when an export completes.", True),
        ("Include tracking links", "Add a tracking URL to each exported shipment record.", True),
        ("Use warehouse timezone", "Write local warehouse timestamps in the exported file.", False),
        ("Redact recipient notes", "Omit delivery notes and packing instructions from shared exports.", False),
        ("Include audit reference", "Write the export audit reference in the final column.", True),
    ]
    for i, (name, desc, on) in enumerate(rows):
        y = 461 + 92 * i
        d.line((345, y - 42, 1708, y - 42), fill=BORDER)
        label(d, 358, y - 19, name, 19, bold=True)
        label(d, 358, y + 11, desc, 15, MUTED)
        d.rounded_rectangle((1642, y - 13, 1687, y + 13), radius=13, fill=BLUE if on else "#a5afbd")
        offset = 21 if on else 2
        d.ellipse((1643 + offset, y - 10, 1663 + offset, y + 10), fill=WHITE)
    button(d, 1600, 910, 150, "Save defaults", True)


def comparison(d):
    for i, (section, amount) in enumerate([("Posted ledger", "$48,719.42"), ("Export ledger", "$48,179.42")]):
        offset = i * 1030
        title_area(d, 308, "January reconciliation", "Reporting period    Jan 1 – Jan 31    ·    Settlement currency    USD")
        label(d, 321, 342 + offset, section, 28, bold=True)
        d.rectangle((308, 393 + offset, 1819, 437 + offset), fill="#e7edf5", outline=BORDER)
        for x, value in [(332, "Settlement component"), (759, "Account"), (1127, "Period"), (1514, "Amount (USD)")]:
            label(d, x, 408 + offset, value, 15, MUTED, True)
        for row, (name, balance) in enumerate([
            ("Gross collection", "$54,876.50"), ("Sales tax withheld", "−$2,132.00"),
            ("Fees and adjustments", "−$4,025.08"), ("Net settlement", amount),
            ("Pending reconciliation", "$1,016.90"), ("Prior period reserve", "$8,111.02"),
            ("Closing reserve", "$9,127.92"),
        ]):
            y = 442 + row * 43 + offset
            d.rectangle((308, y, 1819, y + 42), fill=WHITE, outline=BORDER)
            for x, value in [(332, name), (759, "Domestic transfers"), (1127, "January"), (1514, balance)]:
                label(d, x, y + 13, value, 16, bold=row == 3)
        label(d, 321, 786 + offset, "Ledger note", 18, bold=True)
        label(d, 321, 821 + offset, "Amounts include posted adjustments through period end.", 16, MUTED)


def terminal(d):
    d.rectangle((0, 70, WIDTH, HEIGHT), fill="#151c28")
    lines = [
        "ops@build-runner exports % pwd",
        "/opt/fieldwork/jobs",
        "ops@build-runner exports % ls -1",
        "README.md       fixtures        requirements.txt",
        "Dockerfile      jobs            snapshots",
        "ops@build-runner exports % python -m jobs.export_returns --region eu --batch B-2098",
        "[10:41:52.006] INFO  jobs.export_returns  Loading batch B-2098",
        "[10:41:52.035] INFO  jobs.config          Using workspace defaults from /etc/fieldwork/export.toml",
        "[10:41:52.079] INFO  jobs.storage         Fetched 312 rows for region eu",
        "[10:41:52.081] INFO  jobs.validation      Accepted manifest 2026-01-31-EU",
        "[10:41:52.101] DEBUG jobs.encoder         Encoding shipment return summary",
        "[10:41:52.106] ERROR jobs.export_returns Export aborted",
        "Traceback (most recent call last):",
        '  File "jobs/export_returns.py", line 208, in main',
        "    records = build_export(batch, defaults=defaults)",
        '  File "jobs/export_returns.py", line 163, in build_export',
        "    return [normalize_row(row) for row in batch.rows]",
        '  File "jobs/normalizer.py", line 84, in normalize_row',
        '    warehouse = lookup_warehouse(row["warehouse_code"])',
        '  File "jobs/warehouse.py", line 117, in lookup_warehouse',
        '    raise ValueError(f"unknown warehouse code {code!r} in returns_export")',
        "ValueError: unknown warehouse code 'EU-17' in returns_export",
        "[10:41:52.109] INFO  jobs.export_returns  Closing export connection",
        "ops@build-runner exports % ▋",
    ]
    for index, value in enumerate(lines):
        y = 248 + index * 17
        label(d, 300, y, value, size=12, color="#a4d1ad" if value.startswith("ops@") else "#d9e2f1", mono=True)
    d.line((270, 82, 270, HEIGHT), fill="#354055")
    label(d, 21, 105, "SESSIONS", 13, "#8494ac", True)
    for index, name in enumerate(["exports", "queue-worker", "db replica", "front-end"]):
        label(d, 30, 147 + index * 34, "▸  " + name, 15, "#c3d1e4")


def render_page(page):
    image = base(page)
    content = Image.new("RGB", (WIDTH, 2400), BACKGROUND)
    draw = ImageDraw.Draw(content)
    view = page["view"]
    if view == "table":
        table(draw, page)
    elif view == "buttons":
        rules(draw, page)
    elif view == "settings":
        settings(draw)
    elif view == "compare":
        comparison(draw)
    else:
        terminal(ImageDraw.Draw(image))
    return image, content


def ease(t, sequence):
    if not sequence:
        return (0,)
    index = bisect_right([point[0] for point in sequence], t)
    if index == 0:
        return sequence[0][1:]
    if index == len(sequence):
        return sequence[-1][1:]
    left, right = sequence[index - 1], sequence[index]
    mix = (t - left[0]) / (right[0] - left[0])
    mix = mix * mix * (3 - 2 * mix)
    return tuple(round(a + (b - a) * mix) for a, b in zip(left[1:], right[1:]))


def speech(story, target, temp, speech_bin, voice):
    words = []
    audio = bytearray(story["duration"] * AUDIO_RATE * 2)
    end_sample = 0
    for index, (start, line) in enumerate(story["voice"]):
        source = temp / f"line-{index}.txt"
        source.write_text(line)
        wav = source.with_suffix(".wav")
        markers = subprocess.check_output([speech_bin, source, wav, voice], text=True).splitlines()
        _, sample_rate, bytes_per_frame = next(item.split() for item in markers if item.startswith("format "))
        scale = float(sample_rate) * int(bytes_per_frame)
        pcm = subprocess.check_output(["ffmpeg", "-v", "error", "-i", wav, "-ar", str(AUDIO_RATE),
                                       "-ac", "1", "-f", "s16le", "-"])
        sample = round(start * AUDIO_RATE)
        if sample < end_sample or sample * 2 + len(pcm) > len(audio):
            raise ValueError(f"Voice cue overlaps or extends beyond recording: {line}")
        audio[sample * 2:sample * 2 + len(pcm)] = pcm
        end_sample = sample + len(pcm) // 2
        entries = [list(map(int, item.split())) for item in markers if item.startswith("1 ")]
        if not entries:
            raise ValueError(f"No speech markers for {line}")
        utf16 = line.encode("utf-16-le")
        for word_index, (_, location, length, byte_offset) in enumerate(entries):
            end = entries[word_index + 1][-1] / scale if word_index + 1 < len(entries) else len(pcm) / (2 * AUDIO_RATE)
            words.append({"word": utf16[location * 2:(location + length) * 2].decode("utf-16-le"),
                          "start": round(start + byte_offset / scale, 4), "end": round(start + end, 4)})
    with wave.open(str(target), "wb") as output:
        output.setparams((1, 2, AUDIO_RATE, 0, "NONE", "not compressed"))
        output.writeframes(audio)
    return words


def capture(story, target, audio):
    pages = [render_page(page) for page in story["pages"]]
    changes = [page["t"] for page in story["pages"]]
    strokes = []
    for start, color, points in story["drawings"]:
        duration = min(1.05, max(0.30, len(points) * 0.03))
        strokes.append({"start": start, "end": start + duration, "visible_until": start + duration + 4.25,
                        "color": color, "points": [
                            {"t": round(start + i * duration / (len(points) - 1), 4), "x": x, "y": y}
                            for i, (x, y) in enumerate(points)
                        ]})
    pointer = []
    stage = None
    canvas = None
    command = [
        "ffmpeg", "-hide_banner", "-loglevel", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgb24",
        "-s", f"{WIDTH}x{HEIGHT}", "-r", str(FPS), "-i", "-", "-i", audio, "-c:v", "h264_videotoolbox",
        "-b:v", "4M", "-pix_fmt", "yuv420p", "-c:a", "aac", "-b:a", "96k", "-movflags", "+faststart", target,
    ]
    with subprocess.Popen(command, stdin=subprocess.PIPE) as encoder:
        for frame in range(story["duration"] * FPS):
            t = frame / FPS
            index = bisect_right(changes, t) - 1
            offset, = ease(t, story["scroll"])
            if (index, offset) != stage:
                stage = index, offset
                base_image, content = pages[index]
                canvas = base_image.copy()
                page = story["pages"][index]
                left = 80 if page.get("collapsed") else 264
                if page["view"] != "terminal":
                    canvas.paste(content.crop((left, 164 + offset, WIDTH, HEIGHT + offset)), (left, 164))
                if page.get("menu"):
                    x, y = page["menu"]
                    ui = ImageDraw.Draw(canvas)
                    ui.rounded_rectangle((x + 4, y + 6, x + 228, y + 145), radius=8, fill="#d2d9e3")
                    ui.rounded_rectangle((x, y, x + 224, y + 138), radius=8, fill=WHITE, outline=BORDER)
                    for n, value in enumerate(["Open shipment", "Copy tracking link", "Print packing slip"]):
                        label(ui, x + 16, y + 15 + 40 * n, value, 16)
            image = canvas.copy()
            d = ImageDraw.Draw(image)
            for stroke in strokes:
                if stroke["start"] <= t < stroke["visible_until"]:
                    visible = [(point["x"], point["y"]) for point in stroke["points"] if point["t"] <= t]
                    if len(visible) > 1:
                        d.line(visible, fill=stroke["color"], width=5, joint="curve")
            x, y = ease(t, story["pointer"])
            pointer.append({"t": round(t, 4), "x": x, "y": y})
            for click_t, click_x, click_y in story["clicks"]:
                if 0 <= t - click_t < .19:
                    d.ellipse((click_x - 12, click_y - 12, click_x + 12, click_y + 12), outline="#718aff", width=2)
            d.polygon([(x, y), (x + 2, y + 20), (x + 7, y + 15), (x + 12, y + 22),
                       (x + 15, y + 20), (x + 10, y + 13), (x + 17, y + 12)], fill="#0e1117", outline=WHITE, width=2)
            encoder.stdin.write(image.tobytes())
        encoder.stdin.close()
        if encoder.wait():
            raise RuntimeError(f"FFmpeg failed for {target}")
    return pointer, strokes


def generate(name, speech_bin, temp, voice):
    story = SCENARIOS[name]
    target = ROOT / name
    target.mkdir(exist_ok=True)
    audio = target / "audio.wav"
    words = speech(story, audio, temp, speech_bin, voice)
    pointer, strokes = capture(story, target / "recording.mp4", audio)
    foreground = []
    for i, page in enumerate(story["pages"]):
        if i > 0 and page["page"] == story["pages"][i - 1]["page"]:
            continue
        if foreground:
            foreground[-1]["end"] = page["t"]
        foreground.append({"start": page["t"], "end": story["duration"], "page": page["page"],
                           "app": "Terminal" if page["view"] == "terminal" else "Browser"})
    (target / "truth.json").write_text(json.dumps({
        "schema_version": 1, "duration": story["duration"],
        "screen": {"width": WIDTH, "height": HEIGHT, "fps": FPS}, "words": words, "strokes": strokes,
        "pointer": pointer, "clicks": [{"t": t, "x": x, "y": y, "button": "left"} for t, x, y in story["clicks"]],
        "keys": [{"t": t, "key": key} for t, key in story["keys"]],
        "foreground": foreground,
        "scroll": [{"t": t, "y": offset} for t, offset in story["scroll"]],
    }, indent=2) + "\n")
    transcript = " ".join(text for _, text in story["voice"])
    (target / "task.md").write_text(
        f"{transcript}\n\nHere's my screen recording:\n./experiments/fixtures/{name}\n"
    )
    (target / "questions.json").write_text(json.dumps([
        {"id": "overall" if index == 0 else f"q{index}", "question": question, "answer": answer}
        for index, (question, answer) in enumerate(story["questions"])
    ], indent=2) + "\n")
    print(name, flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("fixtures", nargs="*", metavar="FIXTURE")
    parser.add_argument("--voice", default="com.apple.voice.compact.en-US.Samantha")
    args = parser.parse_args()
    with tempfile.TemporaryDirectory(prefix="screen-render-") as working:
        temp = Path(working)
        speech_bin = temp / "speech"
        subprocess.run(["swiftc", ROOT / "speech.swift", "-o", speech_bin], check=True)
        for name in args.fixtures or SCENARIOS:
            generate(name, speech_bin, temp, args.voice)


if __name__ == "__main__":
    main()
