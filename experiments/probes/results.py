"""Summarize synthetic runs without exporting private user configuration."""

import json
import re
from pathlib import Path

root = Path("/tmp/astra-eyes")
print(
    "# Pilot evidence\n\nTested. Seconds include startup. Token totals are input including cache, then output. C = Claude, A = Codex Astra, S = Codex default. Tool sequences omit Codex exec wrappers. In condition names 1 means a project skill was present. Empty Gemini responses excluded.\n\n|Run|Agent|s|In/out|Tools|Answer opening|\n|---|---|---:|---|---|---|"
)
for batch in ["probes", "model", "trial", "pairs", "frames"]:
    for line in Path("/tmp/astra-" + batch + ".out").read_text().splitlines():
        if not re.match(r"^\S+ (claude|codex) ", line):
            continue
        name, a, t = line.split()[:3]
        path = root / (name + "-" + a + ".log")
        if not path.exists():
            continue
        seq = []
        for event_line in path.read_text().splitlines():
            o = json.loads(event_line)
            i = o.get("item", {})
            if o["type"] == "item.started":
                cmd = i.get("command", "")
                label = i.get("tool", i["type"])
                if cmd:
                    label = next(
                        (
                            k
                            for k in [
                                "--help",
                                "cysms",
                                "SKILL.md",
                                "ffmpeg",
                                "timeline",
                                "ls ",
                            ]
                            if k in cmd
                        ),
                        "shell",
                    )
                if label != "exec":
                    seq.append(label.replace("video_understanding.", ""))
            if i.get("phase") == "final_answer":
                answer = i["text"]
            if o["type"] == "turn.completed":
                u = o["usage"]
                ins = u["input_tokens"]
                out = u["output_tokens"]
            if o["type"] == "assistant":
                for b in o["message"]["content"]:
                    if b["type"] == "tool_use":
                        cmd = b["input"].get("command", "")
                        seq.append(
                            next(
                                (
                                    k
                                    for k in [
                                        "--help",
                                        "cysms",
                                        "ffmpeg",
                                        "ls ",
                                        "timeline",
                                    ]
                                    if k in cmd
                                ),
                                b["name"],
                            )
                        )
            if o["type"] == "result":
                answer = o["result"]
                u = o["usage"]
                ins = sum(
                    u.get(k, 0)
                    for k in [
                        "input_tokens",
                        "cache_read_input_tokens",
                        "cache_creation_input_tokens",
                    ]
                )
                out = u["output_tokens"]
        agent = "C" if a == "claude" else ("S" if batch == "probes" else "A")
        answer = (
            answer.replace("/tmp/astra-eyes/", "…/")
            .replace("|", "/")
            .replace("\n", " ")
            .replace("**", "")
            .replace("`", "")
        )
        print(f"|{name}|{agent}|{t}|{ins}/{out}|{' '.join(seq)}|{answer[:85]}|")
