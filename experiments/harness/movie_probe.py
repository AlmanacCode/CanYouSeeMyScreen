#!/usr/bin/env python3
"""Test Antigravity CLI native movie reading with video as the only staged asset."""
import argparse
import json
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

import bench
import matrix


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    args.out.mkdir(parents=True, exist_ok=True)
    model = "gemini-4-neon-high"
    fixture = bench.FIXTURES / "hands-free-review/recording.mp4"
    rows = []
    for case, length in [("flash-12s", None), ("flash-12s-unlisted", None), ("shorter-50s", 50), ("larger-72s", 72), ("whole-195s", None)]:
        run = args.out / case
        run.mkdir(exist_ok=True)
        saved = run / "result.json"
        if saved.exists():
            rows.append(json.loads(saved.read_text()))
            continue
        with tempfile.TemporaryDirectory(prefix="cysms-movie-") as folder:
            root = Path(folder)
            work = root / "repo"
            work.mkdir()
            staged = root / "recording"
            staged.mkdir()
            movie = staged / "recording.mp4"
            if case.startswith("flash-12s"):
                source = matrix.EXPERIMENTS / "probes/neon/probes/flicker_probe.mp4"
                shutil.copyfile(source, movie)
            elif length:
                subprocess.run(["ffmpeg", "-v", "error", "-i", fixture, "-t", str(length), "-c", "copy", movie], check=True)
            else:
                shutil.copyfile(fixture, movie)
            env = matrix.trial_env()
            matrix.agy_state(root, env, staged)
            if case.endswith("unlisted"):
                env.pop("CYSMS_RECORDING_DIR")
            request = (
                "List the stamped frame numbers and flash codes you can read. List the exact three spoken code words, "
                "and the tiny footer text if readable." if case.startswith("flash-12s") else
                "Report which pages are visibly open and quote the first spoken sentence. Say explicitly if the video is unavailable."
            )
            prompt = (
                f"Read the movie at {movie} with the native read_file tool only. "
                f"Do not extract frames or use a shell or any other tool. {request}"
            )
            raw = run / "reader.jsonl"
            code, timed_out, seconds = bench.invoke(
                [sys.executable, str(matrix.HERE / "reader.py"), "agy", model, "-"],
                prompt, work, raw, 75, env,
            )
            row = {"case": case, "model": model, "size_bytes": movie.stat().st_size, "seconds": seconds,
                   "timeout": timed_out, "returncode": code, **matrix.read_trace(raw, "agy", env)}
            bench.dump(saved, row)
            rows.append(row)
            print(case, row["size_bytes"], row["status"], flush=True)
    (args.out / "movie-results.jsonl").write_text("".join(matrix.redact(json.dumps(row)) + "\n" for row in rows))


if __name__ == "__main__":
    main()
