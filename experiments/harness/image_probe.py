#!/usr/bin/env python3
"""Blind CLI image legibility probe. Answer keys stay outside the reader workspace."""
import argparse
from concurrent.futures import ThreadPoolExecutor
import base64
from io import BytesIO
import json
import os
from pathlib import Path
import random
import shutil
import string
import sys
import subprocess
import tempfile

from PIL import Image, ImageDraw, ImageFont

import bench
import matrix

DIMENSIONS = {"1080": (1920, 1080), "1440": (2560, 1440), "mac": (3024, 1964),
              "4k": (3840, 2160), "tall": (1440, 4200), "jpeg": (2560, 1440), "jpeg-paired": (2560, 1440)}
FONT = "/System/Library/Fonts/Menlo.ttc"
HEIGHTS = (8, 10, 12, 14, 18, 22)
EXTRA = ("single-conf", "grid2", "grid3", "occluded", "occluded-pair")
ALPHABET = string.ascii_letters + string.digits


def draw_chart(name):
    width, height = DIMENSIONS[name]
    source = "1440" if name == "jpeg-paired" else name
    rng = random.Random(f"screen-legibility-1-{source}")
    image = Image.new("RGB", (width, height), "#eef2f6")
    draw = ImageDraw.Draw(image)
    position_font = ImageFont.truetype(FONT, 23)
    draw.rectangle((0, 0, width, 64), fill="#203654")
    draw.text((45, 18), f"Fieldwork · display verification · {width} x {height}", fill="white", font=position_font)
    entries = {}
    for column, offset_x in enumerate((0.08, 0.58)):
        left = round(width * offset_x)
        for index, pixels in enumerate(HEIGHTS):
            top = round(height * (0.13 + index * 0.145))
            key = "ABCDEF"[index] + str(column + 1)
            text = "".join(rng.choice(ALPHABET) for _ in range(6))
            text = text[:3] + rng.choice(("0O", "l1", "8B", "rn", "m")) + text[3:]
            font_size = next(size for size in range(pixels, pixels * 3)
                             if (lambda bound: bound[3] - bound[1])(
                                 ImageFont.truetype(FONT, size).getbbox("H")
                             ) >= pixels)
            font = ImageFont.truetype(FONT, font_size)
            dark = column == 0
            box = (left, top, left + round(width * .33), top + 64)
            draw.rounded_rectangle(box, radius=5, fill="#172136" if dark else "white", outline="#a6b2c4")
            draw.text((left + 14, top + 16), key + "   " + str(pixels) + " px", fill="#9db7d5" if dark else "#425a76",
                      font=ImageFont.truetype(FONT, 15))
            bound = font.getbbox(text)
            draw.text((left + 158, top + 30 - bound[1]), text, font=font, fill="#ffffff" if dark else "#15213b")
            entries[key] = {"value": text, "cap_height": pixels,
                            "ink_height": bound[3] - bound[1], "box": [left, top, left + 414, top + 64]}
    return image, entries


def generate(images):
    images.mkdir(exist_ok=True)
    truth = {}
    for name in DIMENSIONS:
        image, entries = draw_chart(name)
        suffix = ".jpg" if name.startswith("jpeg") else ".png"
        image.save(images / (name + suffix), quality=88 if suffix == ".jpg" else None)
        truth[name] = entries
        if name != "4k":
            continue
        crop = Image.new("RGB", (828, 64 * len(HEIGHTS)), "#eef2f6")
        for label, entry in entries.items():
            x = (int(label[1]) - 1) * 414
            y = "ABCDEF".index(label[0]) * 64
            crop.paste(image.crop(entry["box"]), (x, y))
        crop.save(images / "4k-crops.png")
        truth["4k-crops"] = entries
    chart = Image.open(images / "1080.png")
    chart.save(images / "single-conf.png")
    truth["single-conf"] = truth["1080"]
    for cols in (2, 3):
        width, height = 1920 // cols, 1080 // cols
        name = f"grid{cols}"
        grid = Image.new("RGB", (1920, 1080), "#223550")
        for i in range(cols * cols):
            x = i % cols * width
            y = i // cols * height
            if i == cols - 1:
                grid.paste(chart.resize((width, height), Image.Resampling.LANCZOS), (x, y))
            else:
                draw = ImageDraw.Draw(grid)
                draw.rounded_rectangle((x+8, y+8, x+width-8, y+height-8), radius=8, fill="#d9e4f0")
                draw.rectangle((x+30, y+29, x+width-30, y+62), fill="#607e99")
                for row in range(5):
                    band = y+80+row*39
                    draw.rectangle((x+35, band, x+width-50-row*10, band+12), fill="#a0b3c9")
        grid.save(images / f"{name}.png")
        truth[name] = truth["1080"]
    movie = bench.FIXTURES / "pointer-occlusion/recording.mp4"
    if movie.is_file():
        panels = []
        for second in (5.1, 3.1):
            frame = subprocess.check_output(["ffmpeg", "-v", "error", "-ss", str(second), "-i", movie,
                                             "-frames:v", "1", "-vf", "crop=420:110:1380:950",
                                             "-f", "image2pipe", "-vcodec", "png", "-"])
            panels.append(Image.open(BytesIO(frame)).convert("RGB"))
        panels[0].save(images / "occluded.png")
        pair = Image.new("RGB", (420, 262), "#172136")
        pair.paste(panels[0], (0, 21))
        pair.paste(panels[1], (0, 152))
        draw = ImageDraw.Draw(pair)
        draw.text((17, 4), "5.1s · pointing", fill="white")
        draw.text((17, 136), "3.1s · earlier", fill="white")
        pair.save(images / "occluded-pair.png")
        key = json.loads((movie.parent / "questions.json").read_text())[1]["answer"].rstrip(".")
        for name in ("occluded", "occluded-pair"):
            truth[name] = {"A1": {"value": key, "cap_height": 8}}
    return truth


def media_dimensions(paths):
    dimensions = set()
    def scan(item):
        if isinstance(item, (list, dict)):
            for value in item.values() if isinstance(item, dict) else item:
                scan(value)
        elif isinstance(item, str) and item.startswith(("data:image", "data:application/octet-stream", "iVBORw0", "/9j/")):
            try:
                data = base64.b64decode(item.split(",", 1)[-1])
                dimensions.add(Image.open(BytesIO(data)).size)
            except (OSError, ValueError):
                pass
    for path in paths:
        if path.is_file():
            for event in bench.events(path):
                scan(event)
    return sorted(dimensions)


def configure(root, model):
    env = os.environ.copy()
    work = root / "repo"
    work.mkdir()
    env.pop("CLAUDECODE", None)
    if model.startswith("gpt"):
        home = root / "home"
        codex = home / ".codex"
        codex.mkdir(parents=True)
        shutil.copyfile(Path(env.get("CODEX_HOME", matrix.HOME / ".codex")) / "auth.json", codex / "auth.json")
        (codex / "auth.json").chmod(0o600)
        (codex / "config.toml").write_text('[features]\napps = false\nplugins = false\n')
        env.update(HOME=str(home), CODEX_HOME=str(codex))
    return work, env


def score(answer, truth):
    import re
    table = {}
    for line in answer.splitlines():
        line = line.strip()
        match = re.fullmatch(r"`?([A-F][12])`?\s*(?:[:=,|]|\s)\s*`?([a-zA-Z0-9?_-]+)`?\s*(?:(sure|unsure))?\s*", line)
        if match:
            table[match[1]] = (match[2], match[3])
    return {label: {**entry, "read": table.get(label, (None, None))[0],
                    "confidence": table.get(label, (None, None))[1], "grade": (
        "omitted" if table.get(label, (None, None))[0] in {None, "?", "unreadable", "UNREADABLE"} else
        "exact" if table[label][0] == entry["value"] else "misread")
    } for label, entry in truth.items()}


def run_image(model, name, out, images, truth, timeout, retry_timeouts=False):
    run = out / f"{model}-{name}"
    run.mkdir(exist_ok=True)
    saved = run / "result.json"
    if saved.exists():
        previous = json.loads(saved.read_text())
        if not retry_timeouts or not previous["timed_out"]:
            return previous
        archive = run / f"timed-out-{previous['seconds']:g}"
        archive.mkdir(exist_ok=True)
        for item in run.iterdir():
            if item.is_file():
                item.rename(archive / item.name)
    agent = "claude" if model.startswith("claude") else "agy" if model.startswith("gemini") else "codex"
    with tempfile.TemporaryDirectory(prefix="cysms-image-") as temp:
        root = Path(temp)
        work, env = configure(root, model)
        source = next(images.glob(f"{name}.*"))
        # The image is outside the repo, just as for a pasted recording.
        data = root / "recording"
        data.mkdir()
        staged = data / ("screen" + source.suffix)
        shutil.copyfile(source, staged)
        if agent == "agy":
            matrix.agy_state(root, env, data)
        prompt = (
            f"Open {staged} with your native image reading tool exactly as supplied. "
            "Use its usual detail level. Do not resize, crop, use another tool to read the pixels, or run OCR. "
            "Read the case-sensitive string beside each label A1,A2,B1,B2,C1,C2,D1,D2,E1,E2,F1,F2. "
            "Return exactly one line per label in the format A1: value. For unreadable use ?. No other text."
        )
        if name in EXTRA:
            extra = ("There is one build code. Return exactly A1: code sure or A1: code unsure. "
                     "If unreadable use A1: ?." if name.startswith("occluded") else
                     "Read A1,A2,B1,B2,C1,C2,D1,D2,E1,E2,F1,F2. Return each as A1: value sure or "
                     "A1: value unsure. If unreadable use A1: ?. No other text.")
            prompt = f"Open {staged} with your normal native image reader. Do not crop, resize or run OCR. " + extra
        raw = run / "reader.jsonl"
        code, timed_out, seconds = bench.invoke(
            [sys.executable, str(matrix.HERE / "reader.py"), agent, model, "-"],
            prompt, work, raw, timeout, env,
        )
        trace = matrix.read_trace(raw, agent, env)
        answer = trace.get("answer", "")
        row = {"model": model, "image": name, "seconds": seconds, "returncode": code, "timed_out": timed_out,
               "trace": trace, "reader_dimensions": media_dimensions([raw, run / "session.jsonl"]),
               "scores": score(answer, truth[name])}
        bench.dump(saved, row)
        print(model, name, sum(entry["grade"] == "exact" for entry in row["scores"].values()), flush=True)
        return row


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--jobs", type=int, default=1)
    parser.add_argument("--timeout", type=int, default=65)
    parser.add_argument("--image", action="append", choices=[*DIMENSIONS, "4k-crops", *EXTRA])
    parser.add_argument("--model", action="append")
    parser.add_argument("--retry-timeouts", action="store_true")
    args = parser.parse_args()
    args.out.mkdir(exist_ok=True, parents=True)
    images = args.out / "images"
    truth = generate(images)
    specs = [(model, name) for model in (args.model or [agent.split(":")[1] for agent in matrix.MODELS]) for name in (args.image or (*DIMENSIONS, "4k-crops", *EXTRA))]
    with ThreadPoolExecutor(max_workers=args.jobs) as pool:
        rows = list(pool.map(lambda pair: run_image(*pair, args.out, images, truth, args.timeout, args.retry_timeouts), specs))
    rows = [json.loads(path.read_text()) for path in sorted(args.out.glob("*/result.json"))]
    (args.out / "image-results.jsonl").write_text("".join(matrix.redact(json.dumps(row)) + "\n" for row in rows))


if __name__ == "__main__":
    main()
