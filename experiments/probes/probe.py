from pathlib import Path
import subprocess as sp
import time
import concurrent.futures as cf
import os
from PIL import Image, ImageDraw, ImageFont

root = Path("/tmp/astra-eyes")
root.mkdir(exist_ok=True)


def font(n):
    return ImageFont.truetype("/System/Library/Fonts/SFNSMono.ttf", n)


def build():
    for j, name in enumerate(["full", "half", "crop"]):
        import random

        rng = random.Random(j)
        im = Image.new("RGB", (1920, 1080), "white")
        for i, n in enumerate([24, 18, 14, 12, 10, 8, 6]):
            code = "".join(rng.choices("ABCDEFGHJKLMNPQRSTUVWXYZ23456789", k=6))
            print(name, n, code)
            ImageDraw.Draw(im).text((800, 400 + i * 40), code, "black", font(n))
        [im, im.resize((960, 540)), im.crop((760, 360, 1120, 720))][j].save(
            root / (name + ".png")
        )
    sp.run(["say", "-o", str(root / "voice.aiff"), "Violet train"])
    for case in ["point", "flash"]:
        d = root / case
        d.mkdir(exist_ok=True)
        p = sp.Popen(
            [
                "ffmpeg",
                "-loglevel",
                "error",
                "-y",
                "-f",
                "rawvideo",
                "-pix_fmt",
                "rgb24",
                "-s",
                "1920x1080",
                "-r",
                "30",
                "-i",
                "-",
                "-i",
                str(root / "voice.aiff"),
                "-pix_fmt",
                "yuv420p",
                "-c:v",
                "libx264",
                "-c:a",
                "aac",
                str(d / "screen.mp4"),
            ],
            stdin=sp.PIPE,
        )
        for i in range(90):
            im = Image.new("RGB", (1920, 1080), "white")
            a = ImageDraw.Draw(im)
            a.text((90, 70), "Account settings", "black", font(48))
            if case == "point":
                for k, t in enumerate(["XR-748", "XR-784", "XR-847"]):
                    a.text((700, 400 + 90 * k), t, "black", font(14))
                if 35 <= i < 59:
                    a.ellipse((670, 460, 800, 535), outline="red", width=6)
            else:
                a.text(
                    (690, 490),
                    "RETRY 42" if 37 <= i < 40 else ("Saving" if i < 40 else "Saved"),
                    "black",
                    font(72),
                )
                a.text((690, 600), "job K2F8", "black", font(12))
            p.stdin.write(im.tobytes())
        p.stdin.close()
        assert p.wait() == 0


agents = {
    "codex": "codex exec --skip-git-repo-check --ephemeral --json -s read-only",
    "claude": "claude -p --verbose --output-format stream-json --allowedTools Read Glob Grep --",
    "gemini": "gemini -o stream-json -p",
}


def run(x):
    a, name, prompt, cwd = x
    start = time.monotonic()
    try:
        r = sp.run(
            agents[a].split() + [prompt],
            cwd=cwd,
            env=dict(os.environ, PATH=str(cwd) + "/bin:" + os.environ["PATH"]),
            capture_output=True,
            timeout=125,
        )
        (root / (name + "-" + a + ".log")).write_bytes(r.stdout)
        print(
            name,
            a,
            round(time.monotonic() - start, 1),
            r.returncode,
            r.stdout[-350:],
            r.stderr[-180:],
            flush=True,
        )
    except sp.TimeoutExpired:
        print(name, a, "timeout", flush=True)


if __name__ == "__main__":
    build()
    with cf.ThreadPoolExecutor(5) as pool:
        list(
            pool.map(
                run,
                [
                    (
                        a,
                        n,
                        (
                            "What flashes between statuses, what tiny job code and what spoken words? Report how you viewed it.\n"
                            if n == "video"
                            else "Read only this image once using your image viewer without transformations. Return the seven strings top down, ? if unsure.\n"
                        )
                        + str(
                            root / ("flash/screen.mp4" if n == "video" else n + ".png")
                        ),
                        root,
                    )
                    for n in ["video", "full", "half", "crop"]
                    for a in agents
                ],
            )
        )
