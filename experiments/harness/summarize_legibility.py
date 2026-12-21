#!/usr/bin/env python3
"""Generate the legibility report from saved instrumented reader trials."""
import argparse
from collections import Counter
import json
from pathlib import Path
import re

import image_probe
import matrix

NAMES = {
    "claude-sonnet-5-5": "Sonnet 5.5", "claude-opus-5-5": "Opus 5.5",
    "gpt-6.3-astra": "Astra 6.3", "gpt-6.2-sol": "Sol 6.2",
    "gemini-4-neon-high": "Neon High",
}
SIZES = {
    "1080": "1920×1080 PNG", "1440": "2560×1440 PNG", "mac": "3024×1964 PNG",
    "4k": "3840×2160 PNG", "4k-crops": "828×384 crop of 4K", "tall": "1440×4200 PNG",
    "jpeg-paired": "2560×1440 JPEG q88",
}


def summarize(rows):
    by_key = {(row["model"], row["image"]): row for row in rows}
    lines = [
        "# Image legibility through the native CLI readers", "",
        "Tested on Claude Code 2.1.352, Codex CLI 0.179.0 and Antigravity CLI 1.5.32. "
        "Each cell is one fresh read with two randomized strings at each of six sizes. "
        "The minimum is the smallest capital height where both strings were exact. "
        "Payload sizes come from decoding the client’s tool response. Antigravity’s ACP "
        "trace exposes the media type and omits the pixel dimensions.", "",
        "| Reader | Original image | Payload size | Minimum px | Exact | Misread | Omitted |",
        "| --- | --- | --- | ---: | ---: | ---: | ---: |",
    ]
    for model, name in NAMES.items():
        for key, chart in SIZES.items():
            row = by_key[model, key]
            exact = Counter(value["cap_height"] for value in row["scores"].values() if value["grade"] == "exact")
            counts = Counter(entry["grade"] for entry in row["scores"].values())
            minimum = min((size for size, count in exact.items() if count == 2), default="—")
            dims = " / ".join("×".join(map(str, shape)) for shape in row["reader_dimensions"]) or "—"
            outcomes = [counts["exact"], counts["misread"], counts["omitted"]]
            if row["timed_out"] or row["returncode"]:
                outcomes = ["—", "—", "—"]
                dims += " (timed out)" if row["timed_out"] else " (error)"
            cells = [name, chart, dims, minimum, *outcomes]
            lines.append("| " + " | ".join(map(str, cells)) + " |")
    lines += [
        "", "## Contact sheets and pointer occlusion", "",
        "Tested. The 2×2 and 3×3 sheets use a 1920×1080 canvas and the same strings "
        "as the single frame. A confident error is an incorrect string marked sure. "
        "An omitted string is missing or explicitly marked unreadable. The paired crop adds "
        "the same box from two seconds before the pointer covered the code.", "",
        "| Reader | Single exact | 2×2 exact / confident errors / omitted | 3×3 exact / confident errors / omitted | Occluded | Earlier crop paired |",
        "| --- | ---: | --- | --- | --- | --- |",
    ]
    for model, name in NAMES.items():
        def grid(key):
            row = by_key[model, key]
            if row["timed_out"] or row["returncode"]:
                return "timed out" if row["timed_out"] else "error"
            scores = row["scores"].values()
            return " / ".join(map(str, [
                sum(s["grade"] == "exact" for s in scores),
                sum(s["grade"] == "misread" and s["confidence"] == "sure" for s in scores),
                sum(s["grade"] == "omitted" for s in scores),
            ]))
        single = sum(s["grade"] == "exact" for s in by_key[model, "single-conf"]["scores"].values())
        def pointer(key):
            row = by_key[model, key]
            return "timed out" if row["timed_out"] else row["scores"]["A1"]["grade"]
        cells = [name, f"{single}/12", grid("grid2"), grid("grid3"), pointer("occluded"), pointer("occluded-pair")]
        lines.append("| " + " | ".join(cells) + " |")
    lines += [
        "", "## What to save", "",
        "- **Native 1080p PNGs.** Both Claude readers passed 2560×1440 unchanged and "
        "returned 2576×1449 from the 4K input. The 1440×4200 image was reduced as well. "
        "This matches the documented 2576 px long edge and visual-token limit. [Claude Vision](https://platform.claude.com/docs/en/build-with-claude/vision)", "",
        "- **Native crops for small or covered text.** Opus omitted four strings from the 4K frame "
        "and recovered all four from pixel-preserving crops. Sonnet, Astra and Sol got all 12 "
        "from the same 4K chart. The earlier panel in a clean pair restores pixels the pointer covered.", "",
        "- **No shared 1920 px renderer ceiling.** Both Codex models returned 3840×2160 and 1440×4200 "
        "payloads at source size. That establishes a tested bound, with further model-side processing "
        "unobserved. The API documents model-family and detail-specific budgets. "
        "[OpenAI vision](https://developers.openai.com/api/docs/guides/images-vision)", "",
        "- **Neon’s raster size is unreported.** The CLI accepts the 4K source but does not report "
        "what raster the model receives. Its transcription results measure legibility on this chart. "
        "Neon read 10 of 12 strings at 1080p and 1440p and 8 at 4K. The same-pixel 4K crop "
        "did not recover a symbol missed on the full frame, while the earlier unoccluded crop "
        "recovered the build code. These trials do not establish a fixed Antigravity CLI resize limit.", "",
        "- **Use grids for choosing a moment.** Downscaling alone introduced wrong strings on every "
        "tested reader. The 2560×1440 JPEG q88 uses the same pixels and content as the PNG before "
        "compression. Retain PNG for exact text.", "",
        "These are favorable charts with high contrast, a single font and sparse text. "
        "A separate read at each size prevents the model from reusing a string it read in a crop. "
        "The slower Neon runs retried timed-out chart reads with a 170-second limit. "
        "Those deadlines are specific to the image calibration.", "",
        "[Generator](../../../experiments/harness/image_probe.py) · "
        "[Per-string rows](../../../experiments/image-legibility/results.jsonl)",
    ]
    return "\n".join(lines) + "\n"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("raw", type=Path)
    parser.add_argument("report", type=Path)
    parser.add_argument("rows", type=Path)
    args = parser.parse_args()
    rows = []
    for path in sorted(args.raw.glob("*/result.json")):
        row = json.loads(path.read_text())
        row["reader_dimensions"] = image_probe.media_dimensions(
            [path.with_name("reader.jsonl"), path.with_name("session.jsonl")]
        )
        row["trace"] = matrix.public_row(row["trace"])
        rows.append(row)
    report = summarize(rows)
    data = "".join(matrix.redact(json.dumps(row, ensure_ascii=False)) + "\n" for row in rows)
    sanitized = re.sub(r"(?:/private)?/var/folders/[^/\s]+/[^/\s]+/T/cysms-image-[a-z0-9_]+", "/tmp/image-trial", data)
    args.rows.write_text(sanitized)
    args.report.write_text(report)


if __name__ == "__main__":
    main()
