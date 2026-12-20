from pathlib import Path
import subprocess
import sys

folder = Path(__file__).resolve().parent
subprocess.run(
    [
        sys.executable,
        folder.parents[1] / "probes/stage.py",
        folder.name.split("-")[1],
        *sys.argv[1:],
    ],
    check=True,
)
