# Screen-reading test bench

Claude and Codex got all six overall answers right. Both could produce the
images they needed from bare MP4s. Gemini failed before answering because
authentication was unavailable. These first trials cover three short
fixtures and one question per fixture.

## Run it

From the repository root:

```sh
batch=$(mktemp -d)
python3 experiments/harness/bench.py \
  --agent claude:claude-opus-5-5 --agent codex:gpt-6.2-sol --agent gemini \
  --fixture pointed-button --fixture misplaced-menu --fixture trace-line \
  --condition bare --condition stills --jobs 6 --timeout 100 --out "$batch"
```

Add `--resume` and reuse the output directory to skip completed rows. Each
run saves the prompt, provider events, stderr, tool paths and commands
reported by the provider, final answer, token usage and the separate grading
call. The batch also writes `results.jsonl` and `summary.md`. The first
batch artifacts are in `/tmp/screen-bench-verified-0vew_n86/` on the test
machine. Codex's six reported rows come from a second execution with session
logging enabled to recover image-read arguments. Resuming the combined
batch rebuilt its summary from all 18 saved rows.

`bare` stages only the MP4 and text transcript. `stills` adds full-size JPEG
frames every two seconds and an index. Both give the agent the same user
paste and overall question. The fixed grader was Codex `gpt-6.2-sol`.
Alternative questions and the paste-only mode are documented in the
[harness README](../../../experiments/harness/README.md).

## Fixtures

| Fixture | Length | What the agent needs to recover |
| --- | ---: | --- |
| `pointed-button` | 8 s | A blue circle identifies the button to enlarge. |
| `misplaced-menu` | 20 s | A row click opens the menu far from its anchor. There is no drawing. |
| `sidebar-flash` | 30 s | The sidebar collapses for nine frames, between the 12 s and 14 s stills. |
| `trace-line` | 15 s | An underline selects one exact line of dense terminal output. |
| `four-edits` | 60 s | Four requests belong to four targets across three pages. |
| `hands-free-review` | 195 s | A long walkthrough changes pages and explicitly corrects the first target. |
| `vague-move` | 14 s | An underline and an arrow identify the source and destination. |
| `scrolling-compare` | 40 s | Two marked values must be compared across a scroll. |

All eight are scripted captures of fictional software with Apple synthesized
speech. FFprobe verified H.264, 1920 × 1080, 30 fps, AAC audio and the expected
frame count for each. The separate WAV files and event keys passed basic timing
checks. Word onsets come from the speech synthesizer. Word ends use the next
onset or the end of the cue. The session lengths, simulated pointer and
speech delivery may differ from how people actually record.

## First results

Each score covers `pointed-button`, `misplaced-menu` and `trace-line`.
Time is mean agent wall time in seconds. Token and tool counts are totals
for the three trials. Tokens include cache reads where reported separately.

| CLI and model | Condition | Right | Mean s | Input / output tokens | Tool calls |
| --- | --- | ---: | ---: | ---: | ---: |
| Claude Code 2.1.352 · `claude-opus-5-5` | bare | 3/3 | 20.8 | 169,140 / 5,108 | 22 |
| Claude Code 2.1.352 · `claude-opus-5-5` | stills | 3/3 | 17.0 | 157,510 / 4,133 | 19 |
| Codex CLI 0.179.0 · `gpt-6.2-sol` | bare | 3/3 | 14.9 | 237,866 / 933 | 13 |
| Codex CLI 0.179.0 · `gpt-6.2-sol` | stills | 3/3 | 16.9 | 237,133 / 835 | 13 |
| Gemini CLI 0.72.0 · default requested | bare | — | 1.7 | — | 0 |
| Gemini CLI 0.72.0 · default requested | stills | — | 2.3 | — | 0 |

There were no partial or wrong grades. All six Gemini attempts exited 41
before resolving a model. The error below abbreviates the local home path.

```text
Please set an Auth method in your ~/.gemini/settings.json or specify one of the following environment variables before running: GEMINI_API_KEY, GOOGLE_GENAI_USE_VERTEXAI, GOOGLE_GENAI_USE_GCA
```

## What the agents used

- Claude extracted PNGs with FFmpeg in all three bare trials. On
  `misplaced-menu`, it made a second pass at four frames per second and
  read a cropped contact sheet spanning the menu opening. In all three
  stills trials it opened the provided JPEGs with its Read tool.
- Codex made and opened contact sheets in all three bare trials. On
  `trace-line`, it followed the sheet with an enlarged crop from six
  seconds. With stills available, it opened individual JPEGs for the
  button, assembled a sheet from JPEGs for the menu, and ran Tesseract
  over the terminal JPEGs.
- These traces show frame-based reading. The pilot did not exercise dense
  motion, the long walkthrough, or the cross-scroll comparison with agents.
  The sample is too small to estimate a general effect of shipping stills.
