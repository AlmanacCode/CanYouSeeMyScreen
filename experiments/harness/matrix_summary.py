#!/usr/bin/env python3
"""Summarize accuracy, visual reads and approval costs from published matrix rows."""
import argparse
from collections import Counter, defaultdict
import json
from pathlib import Path
from statistics import median


def med(items):
    values = [value for value in items if isinstance(value, (int, float))]
    return f"{median(values):.1f}" if values else "—"


def grades(group):
    counts = Counter(row.get("grade") for row in group)
    return " / ".join(str(counts[key]) for key in ("right", "partly right", "wrong", None))


def cells(group):
    return [
        grades(group),
        med([r.get("seconds") for r in group]),
        med([r.get("identified_at_seconds") for r in group]),
        med([r.get("input_tokens") for r in group]) + " / " + med([r.get("output_tokens") for r in group]),
        med([len(r.get("calls", [])) for r in group]),
        med([len(r.get("approvals", [])) for r in group]),
        med([r.get("first_visual_read_seconds") for r in group]),
        str(sum(bool(r.get("visual_reads")) for r in group)) + "/" + str(len(group)),
        str(sum(bool(r.get("patch_matches")) for r in group)) + "/" + str(len(group)),
    ]


def summarize(rows, fields):
    groups = defaultdict(list)
    for row in rows:
        groups[tuple(row[key] for key in fields)].append(row)
    headers = [*fields, "R/P/W/U", "s", "Intent s", "Input / output", "Tools", "Approvals", "First image s", "Visual read", "Patch"]
    print("| " + " | ".join(headers) + " |")
    print("| " + " | ".join("---" for _ in headers) + " |")
    for key, group in sorted(groups.items()):
        print("| " + " | ".join([*(str(x) for x in key), *cells(group)]) + " |")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("--by", default="condition")
    parser.add_argument("--fixture", action="append")
    parser.add_argument("--condition", action="append")
    parser.add_argument("--repeat", type=int)
    parser.add_argument("--late", type=int, default=0)
    args = parser.parse_args()
    rows = [json.loads(line) for line in args.source.read_text().splitlines()]
    rows = [r for r in rows if (not args.fixture or r["fixture"] in args.fixture)
            and (not args.condition or r["condition"] in args.condition)
            and (args.repeat is None or r["repeat"] == args.repeat)
            and (r.get("late_movie_seconds", 0) == args.late)]
    summarize(rows, args.by.split(","))


if __name__ == "__main__":
    main()
