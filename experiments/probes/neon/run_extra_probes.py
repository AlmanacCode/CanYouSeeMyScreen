#!/usr/bin/env python3
"""Extra empirical probes:
1. Image size ceiling probe (4K 3840x2160 image vs 1920x1080 vs 1280x720 vs crop) with blind random codes.
2. Guaranteed-miss 267ms flicker test (placed at t=2.00..2.27s to avoid 1fps midpoint sampling).
3. Disk-size benchmarks for 10s, 60s, and 300s (5-min) realistic screen recordings at 1080p30 and 720p30 (H.264 & HEVC).
"""

from __future__ import annotations

import json
import secrets
import subprocess
import time
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent
PROBES = ROOT / "probes"
PROBES.mkdir(parents=True, exist_ok=True)
MONO = "/System/Library/Fonts/Menlo.ttc"


def rcode(n: int = 5) -> str:
    return "".join(secrets.choice("ABCDEFGHJKLMNPQRSTUVWXYZ23456789") for _ in range(n))


def build_4k_resolution_probe() -> None:
    """Create a 3840x2160 image with 10px, 12px, 14px, 18px, 24px text to test harness downscaling."""
    w, h = 3840, 2160
    img = Image.new("RGB", (w, h), (16, 18, 24))
    draw = ImageDraw.Draw(img)
    truth = {}
    y = 120
    for sz in [10, 12, 14, 16, 18, 22, 28, 36]:
        code = f"{rcode(4)}-{rcode(4)}"
        truth[str(sz)] = code
        f = ImageFont.truetype(MONO, size=sz)
        draw.text((120, y), f"{sz:2d}px on 3840x2160 canvas:  SECRET={code}  line_check=ok", fill=(235, 240, 248), font=f)
        y += max(sz * 3, 90)
    img.save(PROBES / "text_4k_3840x2160.png")
    # Also save a native crop of 10px..18px from the 4K image (1100x520)
    img.crop((100, 100, 1200, 620)).save(PROBES / "text_4k_crop_native.png")
    (PROBES / "text_4k_truth.json").write_text(json.dumps(truth, indent=2))
    print("Built 4K resolution probe.")


def build_flicker_miss_probe() -> None:
    """6s 1080p@30fps video with a 267ms (8f) flash at t=2.00..2.27s (frames 60..67)."""
    w, h, fps, dur = 1920, 1080, 30, 6
    code = rcode(4)
    out = PROBES / "flicker_miss_probe.mp4"
    cmd = [
        "ffmpeg", "-y",
        "-f", "rawvideo", "-vcodec", "rawvideo", "-pix_fmt", "rgb24",
        "-s", f"{w}x{h}", "-r", str(fps), "-i", "-",
        "-c:v", "h264_videotoolbox", "-b:v", "2500k", "-pix_fmt", "yuv420p",
        "-movflags", "+faststart", str(out),
    ]
    proc = subprocess.Popen(cmd, stdin=subprocess.PIPE, stderr=subprocess.PIPE)
    assert proc.stdin is not None
    base = Image.new("RGB", (w, h), (18, 20, 26))
    f_big = ImageFont.truetype(MONO, 96)
    f_med = ImageFont.truetype(MONO, 44)
    for fi in range(fps * dur):
        img = base.copy()
        draw = ImageDraw.Draw(img)
        draw.text((80, 60), f"t={fi/fps:05.2f}s  f={fi:03d}", fill=(190, 200, 220), font=f_med)
        if 60 <= fi < 68:  # 2.00s to 2.267s (267ms)
            draw.rectangle([500, 340, 1420, 700], fill=(200, 35, 45))
            draw.text((600, 460), f"MISS {code}", fill=(255, 255, 255), font=f_big)
        proc.stdin.write(img.tobytes())
    proc.stdin.close()
    err = proc.stderr.read() if proc.stderr else b""
    proc.wait()
    if proc.returncode != 0:
        raise RuntimeError(err.decode())
    (PROBES / "flicker_miss_truth.json").write_text(json.dumps({"start_s": 2.0, "dur_ms": 267, "code": code}))
    print("Built flicker miss probe.")


def benchmark_disk_sizes() -> None:
    """Measure realistic screen-recording file sizes for 10s, 60s, and 300s (5m) using rec_40s_raw as realistic content."""
    src_mp4 = ROOT / "rec_40s_raw" / "recording.mp4"
    src_m4a = ROOT / "rec_40s_raw" / "audio.m4a"
    bench_dir = PROBES / "disk_bench"
    bench_dir.mkdir(exist_ok=True)
    results = []

    # Use realistic screen-capture encoders:
    # 1) H.264 VBR quality-based (VideoToolbox -q:v 55 ~ typical ScreenCaptureKit screen recording)
    # 2) HEVC VBR quality-based (VideoToolbox -q:v 55 ~ modern macOS HEVC ScreenCaptureKit)
    # 3) H.264 CRF 24 libx264 (software baseline)
    for dur in [10, 60, 300]:
        for res_name, scale in [("1080p30", "1920:1080"), ("720p30", "1280:720")]:
            for enc_name, v_args in [
                ("hevc_vt_q55", ["-c:v", "hevc_videotoolbox", "-q:v", "55", "-tag:v", "hvc1"]),
                ("h264_vt_q55", ["-c:v", "h264_videotoolbox", "-q:v", "55"]),
            ]:
                out = bench_dir / f"bench_{dur}s_{res_name}_{enc_name}.mp4"
                cmd = [
                    "ffmpeg", "-y",
                    "-stream_loop", "-1", "-i", str(src_mp4),
                    "-t", str(dur),
                    "-vf", f"scale={scale}",
                    *v_args,
                    "-pix_fmt", "yuv420p",
                    "-c:a", "aac", "-b:a", "64k", "-ac", "1",
                    "-movflags", "+faststart",
                    str(out),
                ]
                t0 = time.time()
                subprocess.run(cmd, check=True, capture_output=True)
                elapsed = time.time() - t0
                sz = out.stat().st_size
                results.append({
                    "duration_s": dur,
                    "resolution": res_name,
                    "encoder": enc_name,
                    "bytes": sz,
                    "mb": round(sz / (1024 * 1024), 2),
                    "encode_s": round(elapsed, 2),
                })

    # Also measure standalone audio sizes (AAC 64kbps mono vs Opus 32kbps mono)
    audio_results = []
    for dur in [10, 60, 300]:
        for codec, ext, args in [
            ("aac_64k_mono", "m4a", ["-c:a", "aac", "-b:a", "64k", "-ac", "1"]),
            ("opus_32k_mono", "opus", ["-c:a", "libopus", "-b:a", "32k", "-ac", "1"]),
        ]:
            out = bench_dir / f"audio_{dur}s_{codec}.{ext}"
            subprocess.run([
                "ffmpeg", "-y", "-stream_loop", "-1", "-i", str(src_m4a),
                "-t", str(dur), *args, str(out)
            ], check=True, capture_output=True)
            audio_results.append({
                "duration_s": dur,
                "codec": codec,
                "bytes": out.stat().st_size,
                "kb": round(out.stat().st_size / 1024, 1),
            })

    summary = {"video": results, "audio": audio_results}
    (PROBES / "disk_bench_results.json").write_text(json.dumps(summary, indent=2))
    print(json.dumps(summary, indent=2))


if __name__ == "__main__":
    build_4k_resolution_probe()
    build_flicker_miss_probe()
    benchmark_disk_sizes()
