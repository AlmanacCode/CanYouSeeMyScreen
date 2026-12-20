#!/usr/bin/env python3
"""Build and start a signed agent app without requesting privacy grants."""
import argparse
import json
import pathlib
import plistlib
import shutil
import subprocess
import tempfile

HERE = pathlib.Path(__file__).resolve().parent
IDENTIFIER = "com.almanac.research.capture-trial"
NAME = "Screen Capture Research"


def build_app(root):
    subprocess.run(["swift", "build", "-c", "release"], cwd=HERE, check=True)
    bundle = root / f"{NAME}.app"
    executable = bundle / "Contents/MacOS/CaptureTrial"
    executable.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy2(HERE / ".build/release/capture-spike", executable)
    with (bundle / "Contents/Info.plist").open("wb") as file:
        plistlib.dump({
            "CFBundleIdentifier": IDENTIFIER,
            "CFBundleDisplayName": NAME,
            "CFBundleName": NAME,
            "CFBundleExecutable": executable.name,
            "CFBundlePackageType": "APPL",
            "CFBundleVersion": "1",
            "CFBundleShortVersionString": "1.0",
            "LSMinimumSystemVersion": "15.0",
            "LSUIElement": True,
            "NSMicrophoneUsageDescription": "Record the microphone during the capture timing test."
        }, file)
    subprocess.run(["codesign", "--force", "--sign", "-", str(bundle)], check=True)
    subprocess.run(["codesign", "--verify", "--strict", str(bundle)], check=True)
    return bundle


def run(root, reuse=False):
    root.mkdir(parents=True, exist_ok=True)
    bundle = root / f'{NAME}.app' if reuse else build_app(root)
    subprocess.run(["open", "-n", "-W", "-a", str(bundle), "--args", "bundle-trial", str(root)], check=True)
    report = root / "bundle-results.jsonl"
    rows = [json.loads(line) for line in report.read_text().splitlines()]
    for row in rows:
        print(json.dumps(row))
    if rows[-1]["phase"] == "blocked":
        return 2
    return int(rows[-1].get("failures", 1) != 0)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=pathlib.Path, help="retain the signed app and report in this directory")
    parser.add_argument("--reuse", action="store_true", help="reuse the exact signed bundle in --output")
    opts = parser.parse_args()
    if opts.output:
        raise SystemExit(run(opts.output.resolve(), opts.reuse))
    if opts.reuse:
        parser.error("--reuse requires --output")
    with tempfile.TemporaryDirectory(prefix="capture-bundle-") as directory:
        raise SystemExit(run(pathlib.Path(directory)))
