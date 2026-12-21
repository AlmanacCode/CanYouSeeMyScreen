"""Adapt bench capture telemetry to Neon's original packer and CLI."""
import json
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

PROBE = Path(__file__).resolve().parents[2] / "probes" / "neon"
sys.path.insert(0, str(PROBE))
from pack_recording import pack_from_raw


def prepare(source, target):
    truth = json.loads((source / "truth.json").read_text())
    transcript = (source / "task.md").read_text().split("\n\nHere's my screen recording:", 1)[0]
    with tempfile.TemporaryDirectory(prefix="neon-raw-") as name:
        raw = Path(name)
        shutil.copyfile(source / "recording.mp4", raw / "recording.mp4")
        subprocess.run(["ffmpeg", "-v", "error", "-i", raw / "recording.mp4",
                        "-vn", "-ac", "1", "-b:a", "64k", raw / "audio.m4a"], check=True)
        events = [{"type": "window", "t": f["start"], "app": f["app"], "title": f["page"]}
                  for f in truth["foreground"]]
        events.extend({"type": "click", **click} for click in truth["clicks"])
        for stroke in truth["strokes"]:
            xs = [p["x"] for p in stroke["points"]]
            ys = [p["y"] for p in stroke["points"]]
            events.append({"type": "stroke", "t": stroke["start"], "bbox": [min(xs), min(ys), max(xs), max(ys)],
                           **stroke})
        for before, after in zip(truth["scroll"], truth["scroll"][1:]):
            delta = after["y"] - before["y"]
            if delta:
                events.append({"type": "scroll", "t": before["t"], "dy": delta, "x": 1500, "y": 600})
                events.append({"type": "scroll", "t": after["t"], "dy": 0, "x": 1500, "y": 600})
        (raw / "capture_telemetry.json").write_text(json.dumps({
            "duration_s": truth["duration"], "transcript": transcript, **truth["screen"],
            "pointer": truth["pointer"][::3], "words": truth["words"],
            "events": sorted(events, key=lambda e: e["t"]),
        }))
        pack_from_raw(raw, target)
    readme = target / "README.md"
    readme.write_text(readme.read_text().replace('"\x60', '"').replace('\x60"', '"'))
    (target / "transcript.txt").write_text(transcript + "\n")


if __name__ == "__main__":
    prepare(*map(Path, sys.argv[1:]))
