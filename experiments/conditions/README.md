# Efficiency study condition variants (`eff-*`)

Each `eff-*/prepare.py` post-processes a **read-only copy** of an indexed recording under `/tmp` (never mutating `~/Movies/CanYouSeeMyScreen/` or `Sources/`). Shared helpers live in [`_eff_common.py`](_eff_common.py) and [`build_eff_variants.py`](build_eff_variants.py).

## Variant catalog

| Group | Condition directory | What it tests |
| --- | --- | --- |
| **Redesign parts (isolated)** | `eff-part1-clean-ls` | Move JSON sidecars to `data/`, drop `transcript.txt`; keep `46d58a6` README & frames |
| | `eff-part2-brief-readme` | Complete brief README + "open listed frames together; read nothing else"; keep `46d58a6` files & frames |
| | `eff-part3-speech-frames` | Replace `46d58a6` frames with Candidate A speech-selected frames (uncaptioned) only |
| | `eff-part4-captions-on` | Burn caption strip below `46d58a6` frames only |
| | `eff-part5-verbless-cli` | Replace `46d58a6` CLI footer with verb-less CLI hint only |
| **Layout & captions** | `eff-candA-no-captions` | Candidate A bundle with caption strip cropped off |
| | `eff-frames-top-level` | Candidate A with frames moved to top level (no `frames/` subdir) |
| | `eff-readme-open-now` | Candidate A + explicit line-1 `"Open these N paths in parallel now"` |
| | `eff-readme-no-open-now` | Candidate A with the line-1 open/stop directive removed |
| | `eff-one-file` | Single captioned PNG at top level + minimal README (`recording.mp4` still present) |
| | `eff-true-one-file` | Standalone single captioned PNG with **zero** sibling files (tests 1-step reachability) |
| **Frame width & density** | `eff-width-1280`, `eff-width-960`, `eff-width-640` | Candidate A frames scaled to 1280 / 960 / 640 px (`recording.mp4` hidden in `data/`) |
| | `eff-density-3s`, `eff-density-6s`, `eff-density-12s` | 1 frame per 3 s / 6 s / 12 s on long takes (preserving drawings) |
| **Original ideas** | `eff-idea2-storyboard` | Full-width vertical captioned storyboard strip (`story.png`) |
| | `eff-idea3-jpeg-1280`, `eff-idea3-jpeg-960` | JPEG q82 frames instead of PNG at 1280 / 960 px |
| | `eff-idea4-intent-brief` | Screen-change summary header + peak-ink frame + no CLI footer when `Gaps: none` |
| | `eff-idea5-hide-mp4` | `eff-idea4` + move `recording.mp4` into `data/` |
| | `eff-idea6-top-no-mp4` | `eff-idea5` + top-level PNGs (best folder bundle) |
| **Field-note hypotheses (H1–H4)** | `eff-contact-sheet` | H1: Labelled `sheet.png` first ("locate only; do not quote small text off tiles"), full frames in `frames/` |
| | `eff-crop-only`, `eff-full-plus-crop` | H2: Pointer crop only vs full frame + optional `crops/` close-ups |
| | `eff-inline-gap-hint`, `eff-bottom-tool-list` | H3: Inline `[GAP ...]` extraction hint at the gap vs tool list at bottom |
| | `eff-full-path-cmd`, `eff-bare-cmd` | H4: Full binary path vs bare `cysms` when `~/.local/bin` is off `PATH` |

## Usage

```bash
python3 experiments/conditions/<variant>/prepare.py \
  <shipped-46d58a6-copy> <candidate-a-copy> <output-dir> [take-name]
```
