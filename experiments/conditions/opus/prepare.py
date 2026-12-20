"""Adapt the common capture trace to the Opus prototype's local inputs."""
import json
from pathlib import Path
import shutil
import subprocess
import sys

CLI = Path(__file__).resolve().parents[2] / "probes" / "opus" / "cysms" / "cysms.py"


def prepare(source, target):
    raw = json.loads((source / "truth.json").read_text())
    text = (source / "task.md").read_text().split("\n\nHere's my screen recording:", 1)[0]
    data = target / "data"
    data.mkdir(parents=True)
    shutil.copyfile(source / "recording.mp4", target / "recording.mp4")
    (target / "transcript.txt").write_text(text + "\n")
    (data / "transcript.txt").write_text(text + "\n")
    strokes = [
        {**stroke, "points": [[point["x"], point["y"], point["t"]] for point in stroke["points"]]}
        for stroke in raw["strokes"]
    ]
    events = {
        "clicks": raw["clicks"],
        "keys": [{"t": key["t"], "keys": key["key"]} for key in raw["keys"]],
        "scrolls": [{"t0": a["t"], "t1": b["t"], "dy": b["y"] - a["y"]}
                    for a, b in zip(raw["scroll"], raw["scroll"][1:]) if a["y"] != b["y"]],
        "apps": [{"t": app["start"], "app": app["app"], "window": app["page"]} for app in raw["foreground"]],
        "screen": {"width": raw["screen"]["width"], "height": raw["screen"]["height"], "scale": 1},
    }
    for name, value in [("words", raw["words"]), ("pointer", raw["pointer"]),
                        ("strokes", strokes), ("events", events)]:
        (data / f"{name}.json").write_text(json.dumps(value, separators=(",", ":")) + "\n")
    subprocess.run([sys.executable, CLI, "prepare", target], check=True)


if __name__ == "__main__":
    prepare(*map(Path, sys.argv[1:]))
