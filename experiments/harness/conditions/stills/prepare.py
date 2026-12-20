import subprocess
import sys
from pathlib import Path

fixture, destination = map(Path, sys.argv[1:])
bare = Path(__file__).resolve().parents[1] / "bare" / "prepare.py"
subprocess.run([sys.executable, bare, fixture, destination], check=True)
frames = destination / "frames"
frames.mkdir()
subprocess.run([
    "ffmpeg", "-hide_banner", "-loglevel", "error", "-i", destination / "recording.mp4",
    "-vf", "fps=1/2:start_time=0:round=up", "-start_number", "0", "-q:v", "2",
    frames / "%03d.jpg",
], check=True)
lines = [f"- {int(frame.stem) * 2:.0f}s · frames/{frame.name}" for frame in sorted(frames.glob("*.jpg"))]
(destination / "README.md").write_text("# Screen recording\n\nFull-size frames sampled every two seconds.\n\n" + "\n".join(lines) + "\n")
