#!/usr/bin/env python3
"""Separate simultaneous stream starts from an ad hoc CLI rebuild."""
from concurrent.futures import ThreadPoolExecutor
import json
import pathlib
import re
import shutil
import subprocess
import tempfile
import threading

from benchmark import HERE, run

IDENTIFIER = "com.almanac.research.capture-cli"


def build(extra=()):
    subprocess.run(["swift", "build", "-c", "release", *extra], cwd=HERE, check=True)
    return HERE / ".build/release/capture-spike"


def install(binary, destination):
    staging = destination.with_suffix(".next")
    shutil.copy2(binary, staging)
    subprocess.run(["codesign", "--force", "--sign", "-", "--identifier", IDENTIFIER, str(staging)], check=True)
    staging.replace(destination)
    details = subprocess.run(["codesign", "-d", "--verbose=4", str(destination)], check=True,
                             text=True, capture_output=True).stderr
    return re.search(r"^CDHash=(\w+)$", details, re.MULTILINE)[1]


def preflight(exe):
    response = subprocess.check_output([exe, "permissions"], text=True, timeout=10)
    return response.splitlines()[0]


def main():
    with tempfile.TemporaryDirectory(prefix="capture-launch-matrix-") as directory:
        root = pathlib.Path(directory)
        exe = root / "CaptureCLI"
        hash_a = install(build(), exe)
        print(json.dumps({"phase": "initial", "cdhash": hash_a, "preflight": preflight(exe)}), flush=True)
        for i in range(6):
            run(exe, directory, f"same-binary sequential {i + 1}", 2)

        with ThreadPoolExecutor(max_workers=2) as pool:
            for i in range(3):
                barrier = threading.Barrier(2)

                def concurrent(tag):
                    barrier.wait()
                    return run(exe, directory, f"same-binary pair {i + 1}.{tag}", 2)

                one = pool.submit(concurrent, 1)
                two = pool.submit(concurrent, 2)
                one.result()
                two.result()

        marker = root / "variant"
        marker.write_bytes(b"same identifier, rebuilt executable")
        extra = [item for argument in ("-sectcreate", "__TEXT", "__capturetest", str(marker))
                 for item in ("-Xlinker", argument)]
        hash_b = install(build(extra), exe)
        if hash_a == hash_b:
            raise RuntimeError("the rebuilt code signature hash did not change")
        print(json.dumps({"phase": "rebuilt", "cdhash": hash_b, "preflight": preflight(exe)}), flush=True)
        for i in range(6):
            run(exe, directory, f"rebuilt same-path sequential {i + 1}", 2)


if __name__ == "__main__":
    main()
