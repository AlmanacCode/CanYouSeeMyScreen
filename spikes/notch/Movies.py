"""Resample the timestamped BGRA files for viewing. Use raw sources for measurement."""

from pathlib import Path
from PIL import Image
from bisect import bisect_right
from subprocess import Popen, PIPE

d = Path(".build")
start = float((d / "native.times").read_text().splitlines()[0])
end = float((d / "native.times").read_text().splitlines()[-1])
for key, w, h, fps in [
    ("native", 800, 740, 120),
    ("external", 400, 260, 60),
    ("ink", 800, 740, 120),
]:
    stamps = list(map(float, (d / (key + ".times")).read_text().splitlines()))
    args = [
        "ffmpeg",
        "-loglevel",
        "error",
        "-y",
        "-f",
        "rawvideo",
        "-pix_fmt",
        "rgb24",
        "-s",
        f"{w}x{h}",
        "-r",
        str(fps),
        "-i",
        "-",
        "-vf",
        "scale=out_color_matrix=bt709,format=yuv420p",
        "-colorspace",
        "bt709",
        "-color_primaries",
        "bt709",
        "-color_trc",
        "iec61966-2-1",
        "-c:v",
        "libx264",
        "-preset",
        "veryfast",
        "-crf",
        "13",
        "-movflags",
        "+faststart",
        "frames/" + key + ".mp4",
    ]
    with (d / (key + ".bgra")).open("rb") as raw, Popen(args, stdin=PIPE) as proc:
        last = None
        for i in range(round((end - start) * fps)):
            idx = max(0, bisect_right(stamps, start + i / fps) - 1)
            if idx != last:
                n = w * h * 4
                raw.seek(idx * n)
                image = Image.frombytes(
                    "RGBa", (w, h), raw.read(n), "raw", "BGRa"
                ).convert("RGBA")
                pixels = (
                    Image.alpha_composite(
                        Image.new("RGBA", image.size, "#334d66"), image
                    )
                    .convert("RGB")
                    .tobytes()
                )
                last = idx
            proc.stdin.write(pixels)
        proc.stdin.close()
        assert proc.wait() == 0
