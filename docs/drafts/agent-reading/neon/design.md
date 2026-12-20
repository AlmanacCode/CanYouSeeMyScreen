# Agent Reading Design — Gemini Neon

This design is built from the empirical findings in [how-i-read.md](how-i-read.md). Every choice directly addresses one of four measured failure modes:

1. **Native video fails on small text and short flickers.** Even video-capable models (Gemini Neon in Antigravity) read `.mp4` at 1.0 fps and downscaled resolution, missing ~75% of quarter-second flickers and misreading 10–12 px text. Videos over ~20 MB (any 5-minute clip) fail to open at all.
2. **Contact-sheet grids are for finding timestamps, never for reading text.** A 2x2 grid caused confident single-character misreads on 8 of 12 code tokens; a 3x3 grid was 0/12. Full 1920x1080 frames and 1:1 native crops (kept `<= 1920` px wide) read 8–11 px text at 100% accuracy.
3. **The pointer often covers the exact text the user is pointing at.** Cropping around the cursor at the moment of speech requires an unoccluded ("clean") twin from right before the pointer arrived.
4. **The whole video carries the request, not just drawings.** Spoken words, pointer dwells (moments the cursor pauses on an element), clicks, scrolls, window switches, and pixel-diff motion spikes must all live on one short, scannable timeline.

---

## 1. Folder Layout

Each recording lives in its own timestamped folder under `~/Movies/CanYouSeeMyScreen/`:

```text
~/Movies/CanYouSeeMyScreen/2026-12-20_14-30-05/
├── README.md        # Fused timeline (speech + pointers + strokes + clicks + flickers) + 5-line CLI guide
├── overview.jpg     # 1920x1080 3x3 visual contact sheet (up to 3 sheets for 5-min recordings)
├── recording.mp4    # 1080p (or 720p) HEVC video + 64 kbps mono AAC audio
├── audio.m4a        # Standalone 64 kbps mono AAC audio (direct read even when recording.mp4 > 20 MB)
├── events.json      # Machine-readable word timestamps, 10 Hz pointer, strokes, clicks, keys, windows, motion spikes
└── .cache/          # Created lazily on demand by `cysms` (extracted PNGs, crops, motion strips, clips)
```

Five top-level files. Zero extra folders visible to `ls`. Deleting the recording folder removes all cached outputs automatically.

### Full text of `README.md` (sample 40-second recording)

```markdown
# Screen Recording — 2026-12-20 14:30:05

- **Duration:** 0:40 (40.0s) · **Video:** 1920x1080 @ 30 fps (10.3 MB, H.264/HEVC)
- **Apps:** Google Chrome (`Billing & Usage — ACME Cloud`), Cursor (`billing_table.tsx — acme-web`)
- **Signals:** 1 stroke (`s1`), 1 click (`c1`), 1 fast flicker (`m1`), 1 scroll (`16.5s–21.5s`)
- **Files:** `overview.jpg` (3x3 scan), `recording.mp4` (< 20 MB, direct video watch OK), `audio.m4a`, `events.json`
- **Index status:** complete (background motion pass finished)

## Fused Timeline

Each line merges spoken phrases with the active window, pointer position, clicks, drawings, and fast visual changes.

- **0:00.0** `[window]` Google Chrome — `Billing & Usage — ACME Cloud`
- **0:00.6–0:04.5** `"Hey, look at this billing dashboard. First, the badge on the left card"`
  - pointer moves `(420,180) -> (320,210)`
- **0:04.8–0:09.1** `"wait no, not the left card, the right one, API Quota, make that badge match the teal accent."`
  - **0:05.4–0:06.8** `[stroke s1]` circled region `(949,185..1085,237)`
- **0:09.2–0:15.5** `"Also when I click refresh, did you see that quick flash up top? Something jumps and flashes an error for a split second."`
  - **0:09.8** `[click c1]` left-click at `(1195,66)`
  - **0:10.30–0:10.57** `[motion m1]` 267 ms transient spike (peak `10.43s`, changed region `248,44..1268,996`, top banner `760,44..1268,92`)
- **0:16.0–0:19.0** `"Now let me scroll down through the invoices."`
  - **0:16.5–0:21.5** `[scroll]` down (`dy=-720`) at `(680,620)`
- **0:20.5–0:27.0** `"Compare the very first invoice at the top with this overdue one near the bottom. Same amount, same merchant ID, we need to dedupe them."`
  - **0:22.0–0:26.5** `[dwell d1]` pointer pauses at `(620,675)`
- **0:27.5** `[window]` Cursor — `billing_table.tsx — acme-web`
- **0:27.5–0:34.2** `"And over there in the code editor on line 48, this padding looks too tight next to the icon, bump it from 4 to 8."`
  - **0:29.0–0:34.5** `[dwell d2]` pointer pauses at `(1540,332)`
- **0:34.5–0:39.2** `"Oh and update the tiny build label down in the bottom left footer."`
  - **0:34.8** `[window]` Google Chrome — `Billing & Usage — ACME Cloud`
  - **0:36.5–0:40.0** `[dwell d3]` pointer pauses at `(110,1050)`

## How to inspect closer (`cysms`)

Do not read small text from `overview.jpg` or `recording.mp4` — open a 1:1 PNG from `cysms`:

    cysms frame  . 37.0 --focus --clean      # sharp 1:1 crop around pointer (+ clean view without cursor)
    cysms frame  . s1 --focus                # sharp 1:1 crop of stroke s1 (or c1, d1, m1)
    cysms frame  . 1.0 23.0 --compare        # one image comparing two moments side-by-side / stacked
    cysms motion . 9.5..11.5 --strip         # before / peak / after native strip for a flicker
    cysms grid   . 16.0..24.0                # 3x3 contact sheet for any time range
    cysms clip   . 0..90                     # <15 MB playable clip (useful on 5-min recordings)
```

### Full text of `events.json` (sample structure, compact tuple format for dense arrays)

```json
{
  "schema_version": 1,
  "recorded_at": "2026-12-20T14:30:05-08:00",
  "duration_s": 40.0,
  "width": 1920,
  "height": 1080,
  "scale_factor": 2,
  "fps": 30,
  "video_bytes": 10849012,
  "index_status": "complete",
  "transcript": "Hey, look at this billing dashboard. First, the badge on the left card wait no, not the left card, the right one, API Quota, make that badge match the teal accent. Also when I click refresh, did you see that quick flash up top? Something jumps and flashes an error for a split second. Now let me scroll down through the invoices. Compare the very first invoice at the top with this overdue one near the bottom. Same amount, same merchant ID, we need to dedupe them. And over there in the code editor on line 48, this padding looks too tight next to the icon, bump it from 4 to 8. Oh and update the tiny build label down in the bottom left footer.",
  "words": [
    [0.60, 0.84, "Hey,"],
    [0.84, 1.08, "look"],
    [1.08, 1.20, "at"],
    [1.20, 1.44, "this"],
    [1.44, 1.86, "billing"],
    [1.86, 2.40, "dashboard."]
  ],
  "windows": [
    {"t": 0.0, "app": "Google Chrome", "title": "Billing & Usage — ACME Cloud"},
    {"t": 27.5, "app": "Cursor", "title": "billing_table.tsx — acme-web"},
    {"t": 34.8, "app": "Google Chrome", "title": "Billing & Usage — ACME Cloud"}
  ],
  "strokes": [
    {
      "id": "s1",
      "start": 5.4,
      "end": 6.8,
      "color": "#5B8DEF",
      "bbox": [949, 185, 1085, 237],
      "points": [[5.40, 1017, 185], [5.75, 1085, 211], [6.10, 1017, 237], [6.45, 949, 211], [6.80, 1017, 185]]
    }
  ],
  "clicks": [
    {"id": "c1", "t": 9.8, "button": "left", "x": 1195, "y": 66}
  ],
  "keys": [],
  "scrolls": [
    {"start": 16.5, "end": 21.5, "dy": -720, "x": 680, "y": 620}
  ],
  "dwells": [
    {"id": "d1", "start": 22.0, "end": 26.5, "x": 620, "y": 675},
    {"id": "d2", "start": 29.0, "end": 34.5, "x": 1540, "y": 332},
    {"id": "d3", "start": 36.5, "end": 40.0, "x": 110, "y": 1050}
  ],
  "motion_spikes": [
    {
      "id": "m1",
      "start": 10.30,
      "peak": 10.43,
      "end": 10.57,
      "duration_ms": 267,
      "changed_bbox": [760, 44, 1268, 92],
      "full_changed_bbox": [248, 44, 1268, 996],
      "score": 0.142
    }
  ],
  "pointer": [
    [0.0, 420, 180],
    [0.2, 420, 180],
    [2.0, 420, 180],
    [4.5, 320, 210],
    [5.4, 1017, 185]
  ]
}
```

*(Note: `pointer` is sampled at 10 Hz during motion and run-length thinned when stationary, keeping a 5-minute file around 70 KB. Coordinates are in video pixels matching `width x height` so `--box` and crops need zero Retina scaling math.)*

---

## 2. The `cysms` CLI

Written in Swift using Apple's native frameworks (`AVFoundation`, `CoreGraphics`, `Accelerate`/`vImage`, `ImageIO`) with **no ffmpeg runtime dependency** and single-digit millisecond startup.

**Five verbs total.** Every verb accepts the recording folder path directly as its first argument. Every verb that writes image/video files prints their **exact absolute paths** to stdout (one per line, prefixed only when comparing/labeling) so an agent can immediately pass them to `read_file`.

### Exact `--help` text (27 lines)

```text
cysms — inspect a "Can You See My Screen?" recording

Usage:
  cysms show   <dir> [--grep <text>] [--from <t>] [--to <t>] [--json]
  cysms frame  <dir> <target>... [--focus] [--clean] [--box x,y,w,h] [--compare] [--mark]
  cysms grid   <dir> [from..to] [--cols 3] [--rows 3] [--fps <n>]
  cysms motion <dir> [from..to] [--top 3] [--strip]
  cysms clip   <dir> <from..to> [--audio]

Targets (<t> or event id):
  Seconds (10.4), mm:ss (1:23.5), or an id from README.md:
  s1 (stroke), c1 (click), d1 (pointer dwell), m1 (motion spike),
  or @word:<phrase> (resolves to the exact moment that phrase was spoken).

Examples:
  cysms show   ~/Movies/CanYouSeeMyScreen/rec --grep "overdue"
  cysms frame  ~/Movies/CanYouSeeMyScreen/rec s1 --focus
  cysms frame  ~/Movies/CanYouSeeMyScreen/rec 37.0 --focus --clean
  cysms frame  ~/Movies/CanYouSeeMyScreen/rec @word:"line 48" --focus --clean
  cysms frame  ~/Movies/CanYouSeeMyScreen/rec 1.0 23.0 --compare --box 248,302,1020,260
  cysms motion ~/Movies/CanYouSeeMyScreen/rec 9.5..11.5 --strip
  cysms grid   ~/Movies/CanYouSeeMyScreen/rec 16..24 --cols 3 --rows 2
  cysms clip   ~/Movies/CanYouSeeMyScreen/rec 0..90
```

### Command specifications

#### 1. `cysms show <dir> [--grep <text>] [--from <t>] [--to <t>] [--json]`
- **Purpose:** Print the fused timeline (or a filtered slice of it) without opening raw `events.json`.
- **Flags:**
  - `--grep <text>`: Case-insensitive search across spoken words and window titles. Prints matching clauses with ±3 s of surrounding events (pointer coords, strokes, clicks, dwells, motion spikes). Crucial for 5-minute walkthroughs.
  - `--from <t>` / `--to <t>`: Restrict timeline output to a time window.
  - `--json`: Output structured JSON for scripts.
- **Stdout:** Human-readable Markdown timeline (same format as `README.md`, or filtered matches with exact timestamps and coordinates).

#### 2. `cysms frame <dir> <target>... [flags]`
- **Purpose:** Extract sharp **1:1 native-pixel** PNGs. Never shrinks below native resolution and never exceeds 1920 px wide.
- **Targets:** Accepts 1 or more targets in one call (`1.0 23.0 s1 m1 @word:"padding"`).
  - Stroke `sN` defaults to its midpoint/end timestamp (when the drawing is complete) and its bounding box.
  - Motion spike `mN` defaults to its exact `peak` timestamp and its `changed_bbox`.
  - `@word:<phrase>` searches `events.json` word timings and resolves to the exact timestamp + pointer position when that phrase was spoken!
- **Flags:**
  - `--focus`: Auto-crop a generous **1:1 native-pixel** box around the target (for strokes/spikes: bounding box + 160 px padding, clamped to `>= 640x360` and `<= 1280x720`; for timestamps/clicks/dwells/`@word`: 800x450 box centered on the pointer at that exact millisecond). Zero coordinate guessing!
  - `--clean`: Avoids **cursor and stroke occlusion**! Searches backward up to 2.5 s (or forward if at `t=0`) for the nearest frame where the pointer was at least 120 px away from the crop center (and outside the stroke), and outputs a **paired vertical stack** (top = target moment with subtle pointer marker, bottom = clean unoccluded view of the exact same box, separated by a 24 px labeled bar) — OR if no movement occurred, prints a note and outputs the single crop.
  - `--box x,y,w,h`: Explicit pixel crop in video coordinates.
  - `--compare`: Takes 2 (or up to 4) targets and composites them into **one single PNG (`<= 1920` px wide)** with crisp timestamp header bars (`t=0:01.0` vs `t=0:23.0`). Automatically stacks vertically when crops are wide (like table rows) or places side-by-side when narrow, preserving **1:1 native pixels** so small text stays 100% readable!
  - `--mark`: Draws a subtle translucent ring at the pointer position (offset so it does not cover the pixels directly under the tip).
- **Stdout:** One line per written PNG:
  ```text
  /abs/path/to/.cache/frame_37.00s_focus_clean.png   # 800x924 (focus + clean @ t=34.50s, pointer 110,1050)
  ```

#### 3. `cysms grid <dir> [from..to] [--cols 3] [--rows 3] [--fps <n>]`
- **Purpose:** Visual timeline scan over any range (or whole recording) in one `1920x1080` JPEG (each tile stamped with exact `mm:ss.t`).
- **Behavior:** Defaults to 3x3 (9 evenly spaced frames across `from..to`). If `--fps` is given, caps tile count at 9 per sheet (writes `grid_1.jpg`, `grid_2.jpg` if needed) so tiles never drop below 640x360.
- **Stdout:** Absolute path(s) to the JPEG sheet(s), plus a 1-line reminder: `# scan only; use 'cysms frame' for small text`.

#### 4. `cysms motion <dir> [from..to] [--top 3] [--strip]`
- **Purpose:** Catch sub-second UI flickers, transient toasts, and layout jumps at **full native FPS (30–60 fps)** without dumping hundreds of PNGs.
- **How it works (Swift implementation):** Decodes the requested window at native FPS using `AVAssetReader` into a small luma buffer (e.g. `320x180`), computes fast frame-to-frame L1 pixel diffs via `vDSP`, identifies both **transient spikes** (frames that diverge from baseline and return within `< 1.0 s`) and **sharp transitions**, finds the bounding box of changed pixels on the peak frame, and ranks the top `--top N` events.
- **Flags:**
  - `--strip`: Automatically renders a single **1:1 native-resolution 3-panel strip** (`before | peak | after`) cropped tightly around the changed region (or full-width band if a table jumped), stamped with exact millisecond timestamps (`10.27s`, `10.43s`, `10.60s`).
- **Stdout:**
  ```text
  m1  10.30s..10.57s (267ms)  peak=10.43s  changed_box=760,44,508,48  score=0.142
  /abs/path/to/.cache/motion_10.30_10.57_strip.png
  ```

#### 5. `cysms clip <dir> <from..to> [--audio]`
- **Purpose:** Escape hatch for video-capable and audio-capable agents when `recording.mp4` exceeds the ~20 MB direct-read ceiling (e.g., 5-minute recordings).
- **Behavior:** Performs lossless stream-copy slicing (`AVAssetExportPassthrough`, ~20–50 ms). If the requested video slice would still exceed 15 MB, automatically warns and splits into `< 15 MB` chunks (or downscales to 720p with `--fit`). With `--audio`, writes an `.m4a` slice.
- **Stdout:** Absolute path(s) and file size(s) of the sliced `.mp4` / `.m4a`.

### Exit codes (consistent across all commands)

| Code | Meaning |
| --- | --- |
| `0` | Success |
| `1` | General runtime or media decode error |
| `2` | Invalid arguments, unknown flag, or malformed timestamp |
| `3` | Recording folder not found or missing `recording.mp4` / `events.json` |
| `4` | Target not found (e.g., unknown event id `s9`, `--grep` or `@word:` matched nothing, or timestamp beyond recording duration) |

---

## 3. The Skill (`see-my-screen/SKILL.md`)

Short, opinionated, under 45 lines so it costs minimal context tokens and gets obeyed immediately:

```markdown
---
name: see-my-screen
description: Read screen recordings made with "Can You See My Screen?" (folders under ~/Movies/CanYouSeeMyScreen/ pasted after "Here's my screen recording:"). Use whenever the user shares a recording folder path.
---

# Reading a "Can You See My Screen?" recording

When the user pastes a path to a recording folder:

1. **Start with `README.md`** in that folder. It merges the spoken transcript with exact timestamps for windows, pointer dwells (`d1`), clicks (`c1`), drawings (`s1`), scrolls, and fast visual spikes (`m1`).
2. **Get visual context fast:**
   - If you can read video directly and `recording.mp4` is **under 20 MB**, you may open `recording.mp4` for the big picture — **but remember:** native video is 1 fps and downscaled. Never trust it for small text (`<= 14 px`) or sub-second flickers.
   - Otherwise (image-only agents, or videos `>= 20 MB`), open `overview.jpg` first. For 5-minute recordings, filter `README.md` with `cysms show <dir> --grep "<topic>"` or slice a segment with `cysms clip <dir> <from..to>`.
3. **Never read exact small text from `overview.jpg`, grids, or `recording.mp4`.** Always fetch a 1:1 native PNG with `cysms frame`:
   - Around a drawing, click, dwell, or spike: `cysms frame <dir> s1 --focus`
   - Around the cursor when the user says "this" or "there": `cysms frame <dir> @word:"<phrase>" --focus --clean`
   - `--clean` adds an unoccluded view from just before the pointer covered the text. Use it whenever reading code, IDs, or labels.
   - Batch multiple timestamps in one call: `cysms frame <dir> 1.0 23.0 30.0 --focus`
4. **For flickers, jumps, or glitches under 1 second:** Run `cysms motion <dir> <from..to> --strip` (or `cysms frame <dir> m1 --focus` if already listed in `README.md`).
5. **For comparing two moments never on screen together:** Run `cysms frame <dir> <t1> <t2> --compare` (add `--box x,y,w,h` or `--focus` to compare specific regions at 1:1 pixels in one image).
6. **Watch for spoken self-corrections** ("wait no, not that one, this one"): trust the later timestamp and stroke/dwell in `README.md`.
```

---

## 4. What Happens When the Skill Is Not Installed

Zero assumptions are made about the skill being present. When an agent without `see-my-screen` receives:

```text
<what the user said>

Here's my screen recording:
~/Movies/CanYouSeeMyScreen/2026-12-20_14-30-05/
```

1. The agent runs `ls` on the folder and sees five clean files: `README.md`, `overview.jpg`, `recording.mp4`, `audio.m4a`, `events.json`.
2. Every coding agent naturally reads `README.md` first.
3. `README.md` gives the agent the **entire fused timeline immediately** (including detected flickers, strokes, clicks, dwells, and windows) **plus** the 6-line `cysms` cheat sheet at the bottom.
4. If `cysms` *is* installed on `PATH`, the agent sees the exact examples in `README.md` and calls `cysms` on the next turn without even needing `--help`.
5. If `cysms` is *not* installed either (e.g., recording copied to another machine), `README.md` still gives exact timestamps and pixel bounding boxes, `overview.jpg` gives the visual overview, `audio.m4a` gives 5-minute-safe audio, and standard `ffmpeg` can extract any exact timestamp/crop directly from `recording.mp4` using the coordinates already written in `README.md`.

---

## 5. Computation Schedule & Measured Disk Budget

### When each piece is computed

| Phase | Timing | What runs | Blocks clipboard? |
| --- | --- | --- | --- |
| **During recording** | Real time | Hardware HEVC/H.264 encode to `recording.mp4`, AAC audio to `audio.m4a`, in-memory logging of strokes, clicks, keys, scrolls, active window, 10 Hz pointer, streaming speech word timestamps | — |
| **At stop (release)** | **< 50 ms** | Finalize MP4 & M4A atoms, flush `events.json`, write initial `README.md` (`index_status: basic`), copy transcript + folder path to clipboard | **Yes (target < 50 ms)** |
| **Background (post-stop)** | **0.3 s – 2.5 s** | 1) Fast low-res (`320x180`) frame-diff pass with 16x9 block-energy clustering to detect sub-second flickers/spikes (`m1`, `m2`...) and isolate the hot region separately from full-screen shifts. 2) Render **event-snapped** `overview.jpg` (3x3 JPEG @ q82; tiles snap to `sN`, `mN`, and `dN` with color-coded pills; up to 3 sheets for > 2 min). 3) Deduplicate pointer dwells against clicks, scrolls, strokes, and pre-speech idle. 4) Atomically rewrite `events.json` and `README.md` (`index_status: complete`) via temp file + `rename` | **No** |
| **On demand (`cysms`)** | **20 ms – 400 ms** | Full-res PNGs, `--focus`/`--clean` crops, `--compare` composites, `--strip` motion panels, custom grids, `< 15 MB` video clips -> saved inside `.cache/` | **No** |

*(Note on race safety: if an agent opens `README.md` 100 ms after release while background indexing is still running, `README.md` is already valid and complete for speech, strokes, clicks, dwells, and windows — only `motion_spikes` arrives ~1–2 s later. `cysms motion` works immediately regardless, because it computes diffs directly on the requested window.)*

### Measured disk usage (from `experiments/probes/neon/probes/disk_bench_results.json`)

Measured on realistic 1920x1080 and 1280x720 @ 30 fps UI recordings with scrolling, cursor motion, drawn strokes, and spoken audio (Apple VideoToolbox hardware encoder `-q:v 55`, AAC 64 kbps mono, JPEG quality 82, compact JSON):

| Duration | Video (1080p30 HEVC) | Video (720p30 HEVC) | `audio.m4a` (64k AAC) | `overview.jpg` | `events.json` | `README.md` | **Total (1080p30)** | **Total (720p30)** |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| **10 seconds** | 1.39 MB | 0.76 MB | 81 KB | 211 KB (1 sheet) | 3.2 KB | ~1 KB | **1.68 MB** | **1.05 MB** |
| **60 seconds** | 8.31 MB | 4.69 MB | 442 KB | 211 KB (1 sheet) | 14.2 KB | ~4 KB | **8.96 MB** | **5.34 MB** |
| **5 minutes (300s)** | 41.53 MB | 23.33 MB | 2.14 MB | ~633 KB (3 sheets) | 70.3 KB | ~15 KB | **44.37 MB** | **26.17 MB** |

*(H.264 VideoToolbox at the same quality was 4–7% larger: 1.46 MB / 8.69 MB / 43.30 MB for 10s / 60s / 300s at 1080p30. On-demand `.cache/` adds ~50–300 KB per extracted crop/frame and starts at 0 bytes until an agent asks.)*

**Storage takeaway:** All agent-convenience files combined (`audio.m4a` + `overview.jpg` + `events.json` + `README.md`) add only **~6–7%** overhead on a 60 s or 5 min recording, and **< 300 KB** on a 10 s clip. We do **not** pre-extract dozens of full-res PNGs at save time, because 30 PNGs would waste ~9 MB per recording on frames the agent never looks at.

---

## 6. How Each of the 8 Jobs Works (and Step Counts)

A "step" here is one tool round-trip (either a shell call or a parallel batch of `read_file` calls).

| # | Job | Steps | Exact sequence in this design |
| --- | --- | --- | --- |
| 1 | **Get the gist** | **1–2 steps** | Step 1: `read_file` on `README.md` + `overview.jpg` (or `recording.mp4` if < 20 MB and video-capable) in parallel. Done in 1 step if skill is installed, 2 steps (`ls` first) without skill. |
| 2 | **Find what was pointed at** | **2 steps** | Step 1: Read `README.md` -> see `[stroke s1]` or `[dwell d1]`. Step 2: `cysms frame <dir> s1 --focus --clean` -> `read_file` returned PNG. (Wait: calling CLI + reading PNG = 2 calls after `README.md`; if `README.md` was already read for gist, +2 steps, or 3 total from cold start.) |
| 3 | **Read exact small text** | **2–3 steps** | Step 1: Read `README.md` -> find timestamp/dwell (`d3` at 36.5s) or `@word:"build label"`. Step 2: `cysms frame <dir> d3 --focus --clean`. Step 3: `read_file` returned 1:1 native PNG (shows both cursor-marked and unoccluded clean crop — 100% accuracy down to 8 px). |
| 4 | **See something in motion (< 0.5 s flicker/jump)** | **2–3 steps** | Step 1: Read `README.md` -> background pass already flagged `[motion m1] 10.30s..10.57s (267 ms)`. Step 2: `cysms motion <dir> 9.5..11.5 --strip` (or `cysms frame <dir> m1 --focus`). Step 3: `read_file` on the single `before \| peak \| after` 1:1 native strip. |
| 5 | **Match several spoken instructions to the right things** | **3 steps** | Step 1: Read `README.md` -> every spoken clause is already paired with its exact window, stroke, click, or dwell (`s1`, `m1`, `d1`, `d2`, `d3`). Step 2: ONE batched `cysms frame <dir> s1 m1 d2 d3 --focus --clean`. Step 3: ONE parallel batch of `read_file` calls on all returned PNGs. |
| 6 | **Compare two moments never on screen together** | **3 steps** | Step 1: Read `README.md` -> see Row 1 visible before scroll (`t=1.0s`) and overdue row at `d1` (`t=23.0s`). Step 2: `cysms frame <dir> 1.0 23.0 --compare --box 248,302,1020,260` (or `--focus`). Step 3: `read_file` on the single stacked 1:1 comparison PNG. |
| 7 | **Follow a 5-minute walkthrough with a correction ("no, not that one, this one")** | **3 steps** | Step 1: Read `README.md` (15 KB) or run `cysms show <dir> --grep "not that one"` -> immediately see the discarded earlier hover vs. the corrected target + stroke/dwell timestamp, without ever touching the 44 MB video! Step 2: `cysms frame <dir> <corrected_id> --focus --clean` (and optionally `cysms clip <dir> <from..to>` if motion/tone matters). Step 3: `read_file` returned PNG/clip. |
| 8 | **Work out what "this" and "there" mean when the voice is vague** | **3 steps** | Step 1: Read `README.md` -> see vague phrase aligned with active window + pointer dwell (`d2` at `1540,332`). Step 2: `cysms frame <dir> @word:"this padding" --focus --clean --mark` (resolves exact word millisecond -> pointer position -> 1:1 focus crop + clean unoccluded crop + subtle crosshair). Step 3: `read_file` returned PNG. |

---

## 7. Prototype Verification, Measurements & What Changed

A working rough prototype lives in `experiments/probes/neon/`:
- `pack_recording.py` — computes deduplicated pointer dwells, low-res full-FPS motion spikes with connected hot-region clustering, event-snapped `overview.jpg`, `events.json`, and `README.md`.
- `cysms` — executable CLI implementing all 5 verbs (`show`, `frame`, `grid`, `motion`, `clip`), event IDs (`s1`/`c1`/`d1`/`m1`), `@word:"..."`, `--focus`, `--clean`, `--compare`, `--strip`, `--audio`, and exit codes `0`/`2`/`3`/`4`.

### Measured benchmark: No-help baseline vs. Neon design (`rec_40s` + `flicker_miss` + `5-min`)

All runs were executed directly in this environment on the same test recordings (`rec_40s_raw/` vs. `rec_40s_packed/`, `flicker_miss_probe.mp4` vs. `rec_flicker_miss_packed/`, and the 41.5 MB 5-minute recording).

| Task | Baseline (no CLI / no `README.md`) | Neon design + `cysms` prototype | Accuracy & ergonomics delta |
| --- | --- | --- | --- |
| **All 5 hard questions on `rec_40s`** (self-corrected circle, 267 ms error code, top-vs-bottom invoice compare, 11 px line 48, 10 px footer) | **6–8 turns**: `ls` -> read `transcript.txt` + `recording.mp4` (downscaled; misreads 10–12 px text) -> `ffprobe` -> 6 manual `ffmpeg` calls (guessing pixel boxes, 10 separate PNGs for flicker) -> open frames -> notice cursor occludes line 48 & footer -> re-extract earlier frames. **~90–120 s agent wall time** (0.84 s raw ffmpeg + multiple image-inspection turns). | **3 turns**: (1) `read_file` on `README.md` + `overview.jpg`; (2) ONE batched shell call (`cysms frame ... --focus --clean`, `--compare --focus`, `cysms motion ... --strip`, **3.14 s** total in Python); (3) ONE parallel `read_file` batch of 5 crisp 1:1 PNGs. **~15–20 s agent wall time.** | **100% exact** on all 5 answers (`94% used`, `E4092`, `INV-1041` vs `INV-1062` / `mer_8842_northwind`, `paddingLeft: 4, gap: 4`, `Build 2026.12.20-f8a3c`). Zero coordinate math; zero cursor occlusion. |
| **Quarter-second flicker placed between 1 fps samples (`flicker_miss_probe.mp4`, `9U3F`)** | **Failed via native video** (all 6 frames blank). Finding it manually requires extracting 10–30 fps PNGs and opening them sequentially (4+ turns). | **2–3 turns**: `README.md` already lists `m1 (2.00..2.27s, 267 ms)`. One `cysms motion ... --strip` (**0.33 s** scan) -> one `read_file` on `1120x1646` strip -> **`MISS 9U3F`** clear on first glance. | Turns an invisible 75%-miss-rate bug into an automatic, deterministic 1-image read. |
| **5-minute 1080p video (`41.5 MB`) with mid-stream correction** | **`read_file` failed (`omitted: unavailable`)**. Must manually probe & write `ffmpeg -ss ... -t ... -c copy` slices blindly to find the correction. | **2–3 turns**: `cysms show --grep "production"` (**0.15 s**) pinpoints exact timestamp -> `cysms clip 210..270` (**0.41 s**, 8.38 MB) opens natively in `read_file`, or `cysms frame` extracts 1:1 PNG directly. | Works under the 20 MB ceiling without touching the full 41.5 MB video. |

*(Token note: this harness does not expose exact per-call token counters. Proxy comparison: baseline required loading a 40-frame native video plus 6–14 exploratory PNGs across multiple turns; the `cysms` path loaded `README.md` (2.9 KB text), one `overview.jpg` (206 KB), and 5 focused 1:1 crops totaling ~350 KB, cutting turns by more than half and avoiding 10-frame flicker dumps.)*

### Five concrete changes made after trying v1 of the prototype

Building and visually inspecting the v1 prototype outputs caught five real defects that were fixed in v2 and folded back into this spec:

1. **Frame-exact seeking (`AVAssetImageGenerator` zero tolerance):** In v1, fast `-ss` before `-i` snapped `BEFORE t=1.97s` forward by 1 frame to `2.00s (f=060)` — putting the red flash into BOTH the `BEFORE` and `PEAK` panels. Switching to two-stage seeking (coarse seek + frame-exact seek, equivalent to `requestedTimeToleranceBefore/After = .zero` in Swift) plus a `0.10 s` pre/post margin fixed both `motion --strip` outputs cleanly.
2. **Hard `<= 1920 px` long-edge invariant on composites:** In v1, `motion --strip` stacked three `1080 px`-tall panels into a `1168x3260` PNG, triggering harness downscaling and blurring table text (the exact bug measured on our 4K probe). Adding a hard `<= 1920 px` cap (auto-choosing side-by-side vs. vertical stack, capping panel height, or splitting into separate PNGs if needed) guaranteed 1:1 legibility everywhere.
3. **Connected hot-region clustering for motion spikes:** When the red banner flashed *and* the invoice table shifted down 28 px at the same millisecond, v1's simple pixel-diff bounding box spanned `y=42..978` (almost the whole screen). Clustering 16x9 block-diff energy around the peak block isolated the red banner (`720,0..1320,120`) cleanly, shrinking the strip from `1168x3260` to a razor-sharp `760x686`.
4. **Dwell deduplication and smarter clause splitting in `README.md`:** v1 emitted 6 pointer dwells on `rec_40s` (including initial idle at `t=0`, the click hover, and the scroll hover) and merged spoken clauses across a window switch. Suppressing dwells that overlap clicks, scrolls, strokes, or `t < 0.2 s` idle cut noise from 6 dwells to the 3 genuine pointing pauses (`d1`, `d2`, `d3`), and splitting clauses on window switches and stroke starts aligned every spoken line with its visual event.
5. **Event-snapped `overview.jpg` tiles:** Purely uniform 9-tile sampling missed the 267 ms flicker completely and repeated identical static tiles. Snapping nearest slots to detected `mN`, `sN`, and `dN` events with color-coded timestamp pills (`0:10.4 [m1]` in red, `0:06.8 [s1]` in blue) made the flicker and drawing visible right in Step 1's overview image.

*(One remaining minor edge noted honestly: on `compare_1.00s_vs_24.20s.png` with `--focus` and no `--box`, the top panel centered `960x480` on the pointer at `(420,180)`, which clipped the far-right `NOTES` column of Row 1. Widening default `--focus` from `960` to `1280` px wide—still well under `1920` px—or passing `--box` solves this cleanly.)*
