"""Report presentation times from the spike-only ScreenCaptureKit streams."""

from pathlib import Path
import numpy as np

d = Path(".build")
events = dict(line.split() for line in (d / "events").read_text().splitlines())
for name in ("ink", "native", "external"):
    stamps = np.loadtxt(d / (name + ".times"), ndmin=1)
    if name == "ink":
        images = np.memmap(
            d / "ink.bgra", dtype="uint8", mode="r", shape=(len(stamps), 740, 800, 4)
        )
        start = float(events["ink"])
        latency = []
        for i in np.where((stamps > start + 0.08) & (stamps < start + 0.63))[0]:
            # Our input travels 420 points in 640 ms. Remove the 5.292 pt round cap.
            xs = np.where(images[i, 244:394, :, 3] > 127)[1]
            if len(xs):
                latency.append(
                    (stamps[i] - start - (xs.max() + 0.5 - 195.292) * 0.64 / 420) * 1000
                )
        print(
            "ink samples",
            len(latency),
            "age median/p95 (ms)",
            np.percentile(latency, [50, 95]),
        )
        print("max alpha at top", images[:, :60, :, 3].max())
    for key in (
        ["drop"]
        if name == "external"
        else ["record", "open", "transform", "warp", "ink"]
        if name == "native"
        else []
    ):
        t = float(events[key])
        segment = stamps[
            (stamps >= t) & (stamps < t + (0.64 if key == "ink" else 0.32))
        ]
        if len(segment) > 1:
            print(
                key, len(segment), "max gap ms", round(max(np.diff(segment)) * 1000, 2)
            )
import json

ref = json.load(open("frames/colours.json"))
stamps = np.loadtxt(d / "ink.times", ndmin=1)
for i, r in enumerate(ref):
    t = float(events["color" + str(i)]) + 0.14
    j = np.searchsorted(stamps, t) - 1
    rgb = images[j, 320, 400, :3][::-1].astype(int)
    target = r["stroke"]["chrome"]
    print("capture", i, rgb, "delta", rgb - target)
    assert images[j, 320, 400, 3] == 255, "sampled a fading stroke"
    assert max(abs(rgb - target)) <= 1, "unexpected colour conversion"
assert not images[:, :60, :, 3].any(), "indicator leaked into the ink stream"
