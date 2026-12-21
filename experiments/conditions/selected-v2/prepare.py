"""Save readable frames for captured events and detected transient changes."""
import json
from pathlib import Path
import shutil
import sys

from initial_bundle import grab, visual_changes

NEON = Path(__file__).resolve().parents[2] / "probes" / "neon"
sys.path.insert(0, str(NEON))
from pack_recording import detect_dwells


def prepare(source, destination):
    destination.mkdir()
    movie = destination / "recording.mp4"
    shutil.copyfile(source / movie.name, movie)
    shutil.copyfile(source / "audio.wav", destination / "audio.wav")
    raw = json.loads((source / "truth.json").read_text())
    duration = raw["duration"]
    data = {key: raw[key] for key in ("duration", "screen", "words", "foreground", "clicks", "strokes")}
    data["pointer"] = raw["pointer"][::3]
    data["motion"] = visual_changes(movie, raw["screen"]["fps"])
    scrolls = [{"start": before["t"], "end": after["t"], "x": 1500, "y": 600}
               for before, after in zip(raw["scroll"], raw["scroll"][1:]) if before["y"] != after["y"]]
    data["dwells"] = detect_dwells([[p["t"], p["x"], p["y"]] for p in data["pointer"]],
                                  data["clicks"], scrolls, data["strokes"])
    data["dwells"] = [dwell for dwell in data["dwells"] if dwell["end"] - dwell["start"] < 18][:18]
    (destination / "events.json").write_text(json.dumps(data, separators=(",", ":")) + "\n")
    transcript = (source / "task.md").read_text().split("\n\nHere's my screen recording:", 1)[0]
    (destination / "transcript.txt").write_text(transcript + "\n")
    moments = [
        (stroke["end"] + .05, "completed drawing", 0) for stroke in data["strokes"]
    ] + [
        (click["t"] + .25, "after click", 1) for click in data["clicks"]
    ] + [
        (item["start"] + .1, "window shown", 3) for item in data["foreground"]
    ]
    for before, after in zip(data["motion"], data["motion"][1:]):
        if .18 < after["t"] - before["t"] < .5:
            moments.extend([
                (before["t"] - .09, "before brief change", 2),
                ((before["t"] + after["t"])/2, "during brief change", 1),
                (after["t"] + .14, "after brief change", 2),
            ])
    if raw["scroll"]:
        for (before, after) in zip(raw["scroll"], raw["scroll"][1:]):
            if before["y"] != after["y"]:
                moments.append((after["t"] + .10, "after scroll", 3))
    moments += [(p["t"] + .03, "screen change", 4) for p in data["motion"]]
    moments.extend([(0, "start", 1), (duration - .3, "end", 4)])
    selected = {}
    for second, reason, priority in sorted(moments, key=lambda candidate: (candidate[2], candidate[0])):
        second = max(0, min(second, duration-.05))
        if any(abs(second-t) < .2 for t in selected):
            continue
        selected[second] = reason
        if len(selected) == (8 if duration < 65 else 12):
            break
    (destination / "frames").mkdir()
    lines = []
    for second, reason in sorted(selected.items()):
        name = f"frames/{second:07.3f}.png"
        grab(movie, second).save(destination / name)
        lines.append(f"- {second:.3f}s · {reason} · `{name}`")
    timeline = []
    sentence = []
    for word in data["words"]:
        if sentence and word["start"] - sentence[-1]["end"] > .25:
            timeline.append((sentence[0]["start"], "speech · " + " ".join(w["word"] for w in sentence)))
            sentence.clear()
        sentence.append(word)
    if sentence:
        timeline.append((sentence[0]["start"], "speech · " + " ".join(w["word"] for w in sentence)))
    for prefix, label, collection, get_time in (
        ("s", "drawing ended", data["strokes"], lambda e: e["end"]),
        ("c", "click", data["clicks"], lambda e: e["t"]),
        ("d", "pointer rest", data["dwells"], lambda e: (e["start"] + e["end"]) / 2),
        ("m", "visual change", data["motion"], lambda e: e["t"]),
    ):
        for index, event in enumerate(collection, 1):
            when = get_time(event)
            frame = min(selected, key=lambda t: abs(t-when))
            shortcut = f" · `frames/{frame:07.3f}.png`" if abs(when-frame)<.65 else ""
            timeline.append((when, f"`{prefix}{index}` · {label}" + shortcut))
    for window in data["foreground"]:
        timeline.append((window["start"], f'{window["app"]} · {window["page"]}'))
    timeline_lines = [f"- {t:.2f}s · {text}" for t, text in sorted(timeline)]
    (destination / "README.md").write_text(
        f"# Screen recording\n\n{duration} seconds · 1920×1080 · index ready\n\n"
        "Open the full-size frames for the relevant moments. Read the spoken requests in order.\n\n"
        "## Selected frames\n\n" + "\n".join(lines) + "\n\n## Timeline\n\n"
        + "\n".join(timeline_lines) + "\n\n"
        "Use `cysms frame DIR TARGET` for another moment or `cysms motion DIR START..END --strip` "
        "for a brief change. A target is a time or a named event from this timeline.\n"
    )


if __name__ == "__main__":
    prepare(*map(Path, sys.argv[1:]))
