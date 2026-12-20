#!/usr/bin/env python3
"""Compare decoded first-frame luma to the Swift chart before compression."""
import argparse
import itertools
import json
import pathlib
import re
import subprocess
import tempfile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--multi-frame", action="store_true", help="repeat OCR on six corresponding frames")
parser.add_argument("--srgb", action="store_true", help="also exercise HEVC Main 4:2:2 with sRGB at 8 Mb/s")
args = parser.parse_args()
HERE = pathlib.Path(__file__).resolve().parent
subprocess.run(["swift", "build", "-c", "release"], cwd=HERE, check=True)
binary = HERE / ".build/release/capture-spike"
with tempfile.TemporaryDirectory(prefix="capture-quality-") as root:
    cases = list(itertools.product(("h264", "hevc"), (2, 4, 8, 12)))
    if args.srgb:
        cases = [("h264",8), ("hevc",8), ("hevc422",8)]
    for codec, bitrate in cases:
        flags = ["--hevc"] if codec.startswith("hevc") else []
        if args.srgb:
            flags += ["--color", "srgb"]
        if codec == "hevc422":
            flags += ["--range", "422"]
        result = subprocess.check_output(
            [binary, "synthetic", "--seconds", "5", "--output", root, "--reference",
             "--bitrate", str(bitrate * 1_000_000), *flags], text=True)
        row = json.loads(result)
        video = pathlib.Path(row["path"])
        metric = subprocess.run(
            ["ffmpeg", "-hide_banner", "-i", str(video), "-i", str(video.with_name("reference.png")),
             "-filter_complex",
             "[0:v]scale=in_range=tv:out_range=pc,format=gray[a];[1:v]format=gray[b];[a][b]ssim",
             "-frames:v", "1", "-f", "null", "-"], check=True, text=True, capture_output=True)
        ssim = re.search(r"All:([\d.]+)", metric.stderr)[1]
        decoded = video.with_name("decoded.png")
        subprocess.run(["ffmpeg", "-v", "error", "-i", str(video), "-frames:v", "1", str(decoded)], check=True)
        source_count = subprocess.check_output(
            [binary, "text-probe", "--input", video.with_name("reference.png")], text=True).strip()
        decoded_count = subprocess.check_output(
            [binary, "text-probe", "--input", decoded], text=True).strip()
        reads = [int(decoded_count)]
        if args.multi_frame:
            for t in (".1", ".3", ".63", "1.5", "2.8"):
                subprocess.run(["ffmpeg", "-y", "-v", "error", "-ss", "0" + t if t.startswith(".") else t,
                                "-i", str(video), "-frames:v", "1", str(decoded)], check=True)
                reads.append(int(subprocess.check_output([binary,"text-probe","--input",decoded],text=True)))
        print(f"{codec} {bitrate} Mb/s | {row['bytes'] * 12 / 1e6:.2f} MB/min | SSIM {ssim} | "
              f"OCR first frame {decoded_count}/{source_count} | decoded frame counts {reads} total {sum(reads)}", flush=True)
