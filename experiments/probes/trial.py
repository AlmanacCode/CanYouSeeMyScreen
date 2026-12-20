from probe import Path, Image, ImageDraw, font, agents, run, root, sp, cf
import sys
import json
from shutil import copy
from PIL import ImageChops

base = Path(__file__).resolve().parent
questions = {
    "point": "Which exact ID did I circle?",
    "flash": "What briefly flashes between the two states? Give its exact text.",
}


def prepare(src, d, mode, words, events):
    d.mkdir(exist_ok=True, parents=True)
    copy(src, d / "screen.mp4")
    t = words + "\nEvents\n" + events + "\n"
    (d / "timeline.txt").write_text(t)
    if mode == "tool":
        return
    import fractions

    info = json.loads(
        sp.check_output(
            [
                "ffprobe",
                "-v",
                "error",
                "-select_streams",
                "v:0",
                "-show_entries",
                "stream=width,height,avg_frame_rate,duration",
                "-of",
                "json",
                str(src),
            ]
        )
    )["streams"][0]
    W, H = info["width"], info["height"]
    rate = float(fractions.Fraction(info["avg_frame_rate"]))
    duration = float(info["duration"])
    p = sp.Popen(
        [
            "ffmpeg",
            "-loglevel",
            "error",
            "-i",
            str(src),
            "-pix_fmt",
            "rgb24",
            "-f",
            "rawvideo",
            "-",
        ],
        stdout=sp.PIPE,
    )
    states = []
    last = None
    i = 0
    while b := p.stdout.read(W * H * 3):
        im = Image.frombytes("RGB", (W, H), b)
        thumb = im.convert("L").resize((480, 270))
        if (
            last is None
            or sum(ImageChops.difference(last, thumb).histogram()[32:]) > 60
        ):
            # Bound memory even during continuous motion. Keep up to three changes per quarter.
            bucket = min(3, int(i / rate * 4 / duration))
            if sum(b == bucket for _, _, b in states) < 3:
                states.append((i / rate, im, bucket))
                last = thumb
        i += 1
    assert p.wait() == 0
    states = [(s, im) for s, im, _ in states]
    if mode in ("files", "frames"):
        for s, im in states:
            im.save(d / f"{s:.3f}.png")
        return
    sheet = Image.new("RGB", (960, 290 * len(states)))
    for j, (s, im) in enumerate(states):
        sheet.paste(im.resize((480, 270)), (0, j * 290))
        # Focus the native view on the pixels that changed.
        ref = states[j - 1 if j else min(1, len(states) - 1)][1]
        left, u, r, v = ImageChops.difference(ref, im).convert("L").point(
            lambda x: 255 if x > 48 else 0
        ).getbbox() or (0, 0, W, H)
        x = min(W - 480, max(0, (left + r) // 2 - 240))
        y = min(H - 270, max(0, (u + v) // 2 - 135))
        sheet.paste(im.crop((x, y, x + 480, y + 270)), (480, j * 290))
        ImageDraw.Draw(sheet).text(
            (5, j * 290 + 270), f"{s:.3f}s    native region x={x} y={y}", "white"
        )
    if mode == "pairs":
        report = Image.new("RGB", (960, 326 * len(states)), "#18202c")
        for j, (s, _) in enumerate(states):
            tile = sheet.crop((0, j * 290, 960, j * 290 + 270))
            report.paste(tile.crop((0, 0, 480, 270)), (0, j * 326 + 42))
            report.paste(
                tile.crop((600, 67, 840, 202)).resize((480, 270)), (480, j * 326 + 42)
            )
            ImageDraw.Draw(report).text(
                (12, j * 326 + 6),
                f"{s:.3f}s    Full screen                 Detail at same time (2x)",
                "white",
                font(20),
            )
        sheet = report
    sheet.save(d / "story.png")


def trials(modes):
    jobs = []
    for mode in modes:
        for c, q in questions.items():
            for skill in (False, True):
                for a in ["claude", "codex", "gemini"]:
                    name = f"{mode}-{c}-{int(skill)}"
                    cwd = root / (name + "-" + a)
                    d = cwd / "recording"
                    prepare(
                        root / c / "screen.mp4",
                        d,
                        mode,
                        "0.000–3.000 " + q,
                        "1.167–1.967 stroke x=670 y=460 w=130 h=75"
                        if c == "point"
                        else "No pointer events.",
                    )
                    (cwd / "bin").mkdir(exist_ok=True)
                    copy(base / "cysms", cwd / "bin")
                    if skill:
                        sd = (
                            cwd
                            / (".claude" if a == "claude" else ".agents")
                            / "skills/see-my-screen"
                        )
                        sd.mkdir(exist_ok=True, parents=True)
                        copy(
                            base.parent / "conditions" / ("astra-" + mode) / "SKILL.md",
                            sd,
                        )
                    jobs.append(
                        (a, name, q + "\nHere's my screen recording:\n" + str(d), cwd)
                    )
    agents["claude"] = agents["claude"].replace("Grep", "Grep Bash(cysms:*)")
    agents["codex"] += " -m gpt-6.3-astra"
    with cf.ThreadPoolExecutor(5) as pool:
        list(pool.map(run, jobs))


if __name__ == "__main__":
    trials(sys.argv[1:])
