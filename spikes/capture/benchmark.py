#!/usr/bin/env python3
"""Run the encoder matrix and optional desktop capture, then refresh the measured table."""
import argparse
import itertools
import json
import pathlib
import subprocess
import tempfile
import time

HERE = pathlib.Path(__file__).resolve().parent
REPORT = HERE.parents[1] / "docs/research/capture.md"
BEGIN = "<!-- benchmark:begin -->"
END = "<!-- benchmark:end -->"


def run(binary, root, name, duration, *flags):
    kind = "synthetic" if name.startswith("synthetic") else "record"
    command = [str(binary), kind, "--output", root, "--seconds", str(duration), *flags]
    if kind == "record" and duration >= 60:
        command = ["/usr/bin/caffeinate", "-di", *command]
    row = {"name": name, "seconds": duration}
    before = set(pathlib.Path(root).iterdir())
    try:
        completed = subprocess.run(command, capture_output=True, text=True, check=True, timeout=duration + 15)
        row.update(json.loads(completed.stdout.strip().splitlines()[-1]))
        path = row.pop("path")
        start = time.monotonic()
        probe = subprocess.run(
            ["ffprobe", "-v", "error", "-show_streams", "-show_format", "-of", "json", path],
            capture_output=True, text=True, check=True, timeout=10
        )
        row["probeMs"] = (time.monotonic() - start) * 1000
        metadata = json.loads(probe.stdout)
        row["duration"] = float(metadata["format"]["duration"])
        stream = next(track for track in metadata["streams"] if track["codec_type"] == "video")
        row["keyframeDecode"] = subprocess.run(
            ["ffmpeg", "-v", "error", "-ss", str(row["duration"] * 0.9), "-i", path,
             "-map", "0:v:0", "-frames:v", "1", "-f", "framemd5", "-"],
            capture_output=True, text=True, check=True, timeout=15
        ).stdout.strip().splitlines()[-1].startswith("0,")
        row["codec"] = stream["codec_name"]
        row["framesOnDisk"] = stream.get("nb_frames")
        audio = next((track for track in metadata["streams"] if track["codec_type"] == "audio"), None)
        row["audioTracks"] = int(audio is not None)
        if audio and all(key in track for key in ("start_time", "duration") for track in (audio, stream)):
            row["audioLeadInMs"] = 1000 * (float(audio["start_time"]) - float(stream["start_time"]))
            row["audioTailOffsetMs"] = 1000 * (
                float(audio["start_time"]) + float(audio["duration"])
                - float(stream["start_time"]) - float(stream["duration"])
            )
        row["mbMinute"] = row["bytes"] * 60 / row["duration"] / 1_000_000
    except subprocess.CalledProcessError as error:
        diagnostic = error.stderr.strip().replace(root, "$TMP")
        if name == "live tap" and "Capture.CaptureError" in diagnostic and diagnostic.startswith("empty "):
            row["tapClean"] = set(pathlib.Path(root).iterdir()) == before
            if not row["tapClean"]:
                row["error"] = ["tap left a recording folder"]
        else:
            row["error"] = diagnostic.splitlines()[-1:] or [f"exit {error.returncode}"]
    except (subprocess.TimeoutExpired, KeyError, ValueError, StopIteration, IndexError) as error:
        row["error"] = [type(error).__name__]
    print(json.dumps(row), flush=True)
    return row


def table(rows):
    def cell(row, key):
        value = row.get(key, "—")
        return f"{value:.1f}" if isinstance(value, float) else str(value)

    lines = [
        "| Run | Media s | First video ms | First mic ms | Stop ms | Probe ms | MB/min | CPU ms | Peak MiB | Tail decoded |",
        "|---|---:|---:|---:|---:|---:|---:|---:|---:|---|"
    ]
    columns = ("duration", "firstFrameMs", "firstMicrophoneMs", "stopMs", "probeMs",
               "mbMinute", "processCpuMs", "peakRSSMiB", "keyframeDecode")
    for row in rows:
        name = row["name"].replace("|", "/")
        if "error" in row:
            reason = " ".join(row["error"]).replace("|", "/")
            lines.append(f"| {name} | {row['seconds']} requested | {reason} | — | — | — | — | — | — | — |")
        elif row.get("tapClean"):
            lines.append(f"| {name} | {row['seconds']} requested | No recording folder | — | — | — | — | — | — | — |")
        else:
            lines.append("| " + " | ".join([name, *(cell(row, key) for key in columns)]) + " |")
    return "\n".join(lines)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--live", action="store_true", help="include short live screen and microphone trials")
    parser.add_argument("--long-live", action="store_true", help="add 60 and 300 s live trials")
    parser.add_argument("--switch", nargs=2, metavar=("FROM", "TO"), help="display IDs for a live filter switch")
    parser.add_argument("--quick", action="store_true", help="exercise the harness with fewer runs")
    parser.add_argument("--no-write", action="store_true", help="print results without updating the report")
    options = parser.parse_args()
    subprocess.run(["swift", "build", "-c", "release"], cwd=HERE, check=True)
    binary = HERE / ".build/release/capture-spike"
    rows = []
    with tempfile.TemporaryDirectory(prefix="capture-bench-") as root:
        def trial(name, seconds, *flags):
            rows.append(run(binary, root, name, seconds, *flags))

        if options.live or options.long_live or options.switch:
            if options.live:
                for name, flags in (
                    ("live cold", ["--cold"]), ("live prepared", []),
                    ("live warm 2s", ["--warm", "2"]), ("live microphone", ["--mic"]),
                    ("live microphone warm 2s", ["--mic", "--warm", "2"]),
                    ("live fragmented", ["--fragment"]), ("live system writer", ["--native"]),
                ):
                    for _ in range(1 if options.quick else 3):
                        trial(name, 5, *flags)
                trial("live tap", 0.1)
            if options.switch:
                trial("live switch", 5, "--display", options.switch[0], "--switch", options.switch[1])
            if options.long_live:
                for duration, mode in itertools.product((60, 300), ("plain", "fragment", "native")):
                    flags = [] if mode == "plain" else ["--" + mode]
                    trial(f"live {mode} {duration}s", duration, "--mic", *flags)
        for height, fps, codec in itertools.product(
            (1080,) if options.quick else (720, 1080),
            (30,) if options.quick else (15, 30, 60),
            ("h264", "hevc")
        ):
            flags = ["--hevc"] if codec == "hevc" else []
            trial(f"synthetic {height}p{fps} {codec}", 5, "--res", str(height), "--fps", str(fps), *flags)
        for duration, fragment in itertools.product((5,) if options.quick else (5, 60, 300), (False, True)):
            mode = "fragmented" if fragment else "plain"
            trial(f"synthetic {mode} {duration}s", duration, *(["--fragment"] if fragment else []))
        trial("synthetic static 60s", 60, "--static")

    rendered = table(rows)
    if not options.no_write:
        before, rest = REPORT.read_text().split(BEGIN, 1)
        _, after = rest.split(END, 1)
        REPORT.write_text(f"{before}{BEGIN}\n{rendered}\n{END}{after}")
    return int(any("error" in row for row in rows))


if __name__ == "__main__":
    raise SystemExit(main())
