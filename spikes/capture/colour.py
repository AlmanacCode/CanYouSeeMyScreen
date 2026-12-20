#!/usr/bin/env python3
"""Compare managed movie, PNG and screenshot colours with explicitly authored patches."""
import argparse
import array
import itertools
import json
import math
import pathlib
import subprocess
import tempfile

HERE = pathlib.Path(__file__).resolve().parent
SRGB_XYZ = ((.4124564, .3575761, .1804375), (.2126729, .7151522, .0721750), (.0193339, .1191920, .9503041))
P3_XYZ = ((.48657095, .26566769, .19821729), (.22897456, .69173852, .07928691), (0, .04511338, 1.04394437))
XYZ_SRGB = ((3.2404542, -1.5371385, -.4985314), (-.9692660, 1.8760108, .0415560), (.0556434, -.2040259, 1.0572252))


def multiply(matrix, vector):
    return [sum(a * b for a, b in zip(row, vector)) for row in matrix]


def linear(rgb):
    return [v / 12.92 if v <= .04045 else ((v + .055) / 1.055) ** 2.4 for v in (x / 255 for x in rgb)]


def srgb(xyz):
    values = [min(1, max(0, x)) for x in multiply(XYZ_SRGB, xyz)]
    return [255 * (12.92 * x if x <= .0031308 else 1.055 * x ** (1 / 2.4) - .055) for x in values]


def lab(xyz):
    def f(t):
        return t ** (1 / 3) if t > .008856 else 7.787 * t + 16 / 116
    x, y, z = [f(value / white) for value, white in zip(xyz, (.95047, 1, 1.08883))]
    return [116 * y - 16, 500 * (x - y), 200 * (y - z)]


def delta(rgb, expected, matrix=SRGB_XYZ):
    return round(math.dist(lab(multiply(matrix, linear(rgb))), lab(multiply(matrix, linear(expected)))), 2)


def rgb_delta(rgb, expected):
    return [round(a - b, 1) for a, b in zip(rgb, expected)]


def independent_flat_samples(path, info, data):
    """Decode Y'CbCr with FFmpeg, then apply the tagged matrix and transfer explicitly."""
    if info.get("color_space") != "bt709" or info.get("color_range") not in ("tv", "pc"):
        return None
    if info.get("pix_fmt") not in ("yuv420p", "yuvj420p", "yuv420p10le"):
        return None
    width, height = info["width"], info["height"]
    depth = 10 if info["pix_fmt"].endswith("10le") else 8
    pixel_format = info["pix_fmt"]
    raw = subprocess.check_output(
        ["ffmpeg", "-v", "error", "-i", path, "-ss", str(data["stillSeconds"]), "-frames:v", "1",
         "-pix_fmt", pixel_format, "-f", "rawvideo", "-"], timeout=8)
    pixels = array.array("H" if depth == 10 else "B")
    pixels.frombytes(raw)
    if len(pixels) < width * height * 3 // 2:
        return None
    source_aspect = data["sourceAspect"]
    fitted_width = min(width, height * source_aspect)
    fitted_height = min(height, width / source_aspect)
    span = fitted_width * (0.32 if data["rightStripe"] else 1)
    left = (width - fitted_width) / 2 + (fitted_width * 0.68 if data["rightStripe"] else 0)
    top = (height - fitted_height) / 2
    full = info["color_range"] == "pc"
    factor = 1 << (depth - 8)
    matrix = P3_XYZ if info.get("color_primaries") == "smpte432" else SRGB_XYZ

    def decode(x, y):
        index = y * width + x
        uv = (y // 2) * (width // 2) + (x // 2)
        luma, cb, cr = pixels[index], pixels[width * height + uv], pixels[width * height * 5 // 4 + uv]
        denominator = (1 << depth) - 1
        luma = luma / denominator if full else (luma / factor - 16) / 219
        cb = (cb - 128 * factor) / (denominator if full else 224 * factor)
        cr = (cr - 128 * factor) / (denominator if full else 224 * factor)
        red, blue = luma + 1.5748 * cr, luma + 1.8556 * cb
        green = (luma - .2126 * red - .0722 * blue) / .7152
        rgb = [min(1, max(0, component)) for component in (red, green, blue)]
        if info.get("color_transfer") == "bt709":
            components = [c / 4.5 if c < .081 else ((c + .099) / 1.099) ** (1 / .45) for c in rgb]
        else:
            components = linear([x * 255 for x in rgb])
        return srgb(multiply(matrix, components))

    results = []
    for i in range(len(data["intended"])):
        cx = int(left + (i % 6 * 2 + 1) * span / 12)
        cy = int(top + (i // 6 * 2 + 1) * fitted_height / 8)
        samples = [decode(cx + dx * max(1, int(span / 96)), cy + dy * max(1, int(fitted_height / 64)))
                   for dx, dy in itertools.product(range(-2, 3), repeat=2)]
        results.append([sorted(component)[12] for component in zip(*samples)])
    return results


def measure(binary, root, color, codec, sample_range, main10, display):
    flags = ["--hevc"] if codec == "hevc" else []
    if main10:
        flags.append("--main10")
    if display is not None:
        flags += ["--display", str(display)]
    row = {"settings": [color, codec, sample_range, main10, display]}
    try:
        result = subprocess.run(
            [binary, "color-probe", "--output", root, "--color", color, "--range", sample_range, *flags],
            capture_output=True, text=True, check=True, timeout=18)
        data = json.loads(result.stdout.strip().splitlines()[-1])
        path = data.pop("path")
        meta = subprocess.check_output(
            ["ffprobe", "-v", "error", "-select_streams", "v:0", "-show_streams", "-of", "json", path], text=True)
    except subprocess.CalledProcessError as error:
        row["error"] = error.stderr.strip().replace(root, "$TMP")
        return row
    except subprocess.TimeoutExpired:
        row["error"] = "timeout"
        return row
    row.update(firstMs=data["firstMs"], stopMs=data["stopMs"], bytes=pathlib.Path(path).stat().st_size)
    info = json.loads(meta)["streams"][0]
    row["tags"] = {key: info.get(key) for key in
                   ("profile", "pix_fmt", "color_primaries", "color_transfer", "color_space", "color_range")}
    row["pngProfile"] = data["png"]["profile"]
    try:
        independent = independent_flat_samples(path, info, data)
    except (subprocess.CalledProcessError, subprocess.TimeoutExpired):
        independent = None
    row["patches"] = {}
    for i, name in enumerate(data["names"]):
        is_patch = i < len(data["intended"])
        wide = data["wide"][i] if is_patch else False
        authored = data["intended"][i] if is_patch else data["intended"][8]
        expected = srgb(multiply(P3_XYZ, linear(authored))) if wide else authored
        entry = {"expected": [round(x, 1) for x in expected]}
        for label in ("movie", "png", "screenshot"):
            if label in data:
                actual = data[label]["values"][i]
                entry[label] = {"rgb": actual, "deltaRGB": rgb_delta(actual, expected), "de": delta(actual, expected)}
        if independent is not None and is_patch:
            raw_sample = independent[i]
            entry["ffmpeg"] = {"rgb": [round(x, 2) for x in raw_sample],
                               "deltaRGB": rgb_delta(raw_sample, expected), "de": delta(raw_sample, expected)}
        if wide:
            entry["movieP3DE"] = delta(data["movieP3"]["values"][i], authored, P3_XYZ)
        row["patches"][name] = entry
    return row


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--displays", nargs="+", type=int, help="also show the card on these displays for live capture")
    parser.add_argument("--assert-live", action="store_true", help="fail unless live flat sRGB patches stay within Delta E 4")
    parser.add_argument("--assert-codec", choices=("h264", "hevc"), default="h264")
    args = parser.parse_args()
    if args.assert_live and not args.displays:
        parser.error("--assert-live requires display IDs")
    subprocess.run(["swift", "build", "-c", "release"], cwd=HERE, check=True)
    binary = HERE / ".build/release/capture-spike"
    cases = [(color, codec, "rgb", False, None)
             for color, codec in itertools.product(("srgb", "709", "p3"), ("h264", "hevc"))]
    cases += [("709", "hevc", use_range, depth, None)
              for use_range, depth in itertools.product(("rgb", "full", "video", "444"), (False, True))
              if (use_range, depth) != ("rgb", False) and (use_range, depth) != ("444", True)]
    cases.append(("srgb", "hevc", "422", False, None))
    cases += [("709", "h264", use_range, False, None) for use_range in ("full", "video", "444")]
    live_cases = [("srgb", args.assert_codec, "rgb", False)] if args.assert_live else [
        (color, codec, "rgb", False) for color, codec in itertools.product(("srgb", "709", "p3"), ("h264", "hevc"))
    ] + [("srgb", "hevc", use_range, depth) for use_range, depth in (
        ("rgb", True), ("full", False), ("video", False), ("full", True), ("video", True)
    )]
    cases += [(*case, display) for display, case in itertools.product(args.displays or [], live_cases)]
    valid = True
    with tempfile.TemporaryDirectory(prefix="capture-colour-") as root:
        for case in cases:
            row = measure(binary, root, *case)
            print(json.dumps(row), flush=True)
            if args.assert_live and case[-1] is not None:
                patches = row.get("patches", {})
                tags = row.get("tags", {})
                valid &= ("srgb" in row.get("pngProfile", "").lower() and tags.get("color_primaries") == "bt709"
                          and tags.get("color_transfer") == "iec61966-2-1"
                          and tags.get("color_space") == "bt709" and tags.get("color_range") == "tv")
                valid &= bool(patches) and all(
                    label in patch and patch[label]["de"] <= 4
                    for name, patch in patches.items()
                    if not name.startswith(("P3", "line"))
                    for label in ("png", "screenshot")
                )
    return 0 if valid else 1


if __name__ == "__main__":
    raise SystemExit(main())
