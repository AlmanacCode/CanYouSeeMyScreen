import shutil
import sys
from pathlib import Path

fixture, destination = map(Path, sys.argv[1:])
destination.mkdir()
shutil.copyfile(fixture / "recording.mp4", destination / "recording.mp4")
transcript = (fixture / "task.md").read_text().split("\n\nHere's my screen recording:\n")[0]
(destination / "transcript.txt").write_text(transcript + "\n")
