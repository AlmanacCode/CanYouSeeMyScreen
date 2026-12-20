"""Adapt public recording data. Never inspect the questions or answer key."""

import sys
import json
from pathlib import Path
from trial import prepare

mode, source, target = sys.argv[1:]
src, d = Path(source), Path(target)
text = (src / "task.md").read_text().split("\n\nHere's my screen recording:\n")[0]
events = []
if (src / "truth.json").exists():
    data = json.loads((src / "truth.json").read_text())
    for key in ["words", "clicks", "strokes", "scroll", "pointer"]:
        items = data[key]
        if key == "pointer":
            items = items[:: max(1, len(items) // 90)]
        events.append(key + " " + json.dumps(items, separators=(",", ":")))
prepare(
    src / "recording.mp4",
    d,
    mode,
    text,
    "\n".join(events) or "No event stream supplied.",
)
(d / "transcript.txt").write_text(text + "\n")
