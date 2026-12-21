"""Read exact video frames and detect large changes on a small grayscale copy."""
import subprocess

from PIL import Image
from io import BytesIO


def ffmpeg(*args):
    return subprocess.check_output(["ffmpeg", "-v", "error", *args])


def grab(movie, second):
    return Image.open(BytesIO(ffmpeg("-ss", str(second), "-i", movie, "-frames:v", "1",
                                      "-f", "image2pipe", "-vcodec", "png", "-"))).convert("RGB")


def visual_changes(movie, fps):
    w, h = 120, 68
    frames = ffmpeg("-i", movie, "-vf", f"scale={w}:{h},format=gray", "-f", "rawvideo", "-")
    size = w * h
    previous = frames[:size]
    peaks = []
    for index in range(1, len(frames) // size):
        current = frames[index * size:(index + 1) * size]
        delta = sum(abs(a - b) > 25 for a, b in zip(current, previous))
        if delta > size * 0.025:
            peaks.append({"t": index / fps, "score": delta})
        previous = current
    selected = []
    for x in sorted(peaks, key=lambda p: -p["score"]):
        if all(abs(p["t"] - x["t"]) > .20 for p in selected):
            selected.append(x)
        if len(selected) == 14:
            break
    return sorted(selected, key=lambda p: p["t"])


