# Efficiency, Agent Intent, and Capability Study

**Scope & methodology.** Every trial starts an agent headlessly in an empty scratch project under `/tmp` (never in the recording folder and never in this repository) and sends **only** the realistic paste:

```text
<spoken words>
Here's my screen recording:
<path>
```

No quiz questions, no extra instructions, and (unless the cell explicitly tests skill pickup) no skill installed. Every token count and wall-clock time is **measured** from provider JSON-RPC / `stream-json` streams (with `n` stated per cell); per-turn reasoning is quoted where emitted by the provider and marked *(inferred)* otherwise. At the end of every trial, in the **same session**, each agent answered three plain questions about what it was looking for, what turned out to be useless, and what single question it would have asked the folder. Related studies: [`matrix.md`](matrix.md), [`image-legibility.md`](image-legibility.md), [`candidate-a.md`](candidate-a.md), [`field-notes/2026-12-20-walkthrough-87s.md`](field-notes/2026-12-20-walkthrough-87s.md), and [condition scripts](../../../experiments/conditions/README.md).

> **Privacy note:** Real recordings from `~/Movies/CanYouSeeMyScreen/` (`real-2s` = 3.9 s, `real-6s` = 6.4 s, `real-66s` = 66.1 s, `real-87s` = 86.8 s) were tested on read-only copies under `/tmp`. Per study rules, no real transcripts, frames, app data, or user paths appear in this report — only counts, timings, tool traces, and redacted format-level quotes.

---

## 1. Definition of "making sense"

An agent has **made sense** of a screen recording when, from the paste alone, it accurately identifies: (1) the user's concrete intent or complaint, (2) the on-screen referent of every deictic reference (`this`/`that`/`here`/`there`) and drawn or clicked target (including exact visible text when the task requires reading it), and (3) any sequence, correction, or contrast across the take. Every run is graded against a hidden answer key as `right` (all required points accurate), `partly right` (main intent or partial referents right, key details missing or wrong), or `wrong` (missed intent, hallucinated target, or failed to inspect visual evidence). Running in an empty scratch directory isolates *making sense* from repository search and code editing.

---

## 2. What agents were trying to do

### 2.1 Merged intent catalog across trials

Across the 30 baseline `real-2s` trials (all five models × skill on/off × `n=3`, `shipped-46d58a6`), every tool call maps to one of a small set of underlying agent intents, ranked below by how often they occur and what they cost:

| Rank | What the agent was trying to learn | Trials | Tool calls | Bytes read | Usually answered? | Today's structural waste |
| ---: | --- | ---: | ---: | ---: | --- | --- |
| 1 | **See what is on screen / pointed at / drawn** | 30/30 | 93 | 25.0 MB | Yes (visual evidence) | Opens 2–4 frames on a 3.9 s take where 1 peak frame suffices; `start`/`end` bookends and faded-ink frames waste tokens. |
| 2 | **Discover what files are in the recording folder** | 22/30 | 29 | 58 KB | Partially | Mandatory `ls` turn because the paste points to a directory; exposes 6–7 files and invites speculative batch reads. |
| 3 | **Read overview/timeline and find which frames to open** | 15/30 | 15 | 65 KB | Yes | Often batched *with* redundant JSON/TXT sidecars because agents don't yet know `README.md` is complete. |
| 4 | **Discover available frame files (`ls frames/`)** | 14/30 | 14 | 276 KB | No (already in README) | Putting stills inside a `frames/` subdir forces an extra `ls frames/` call or an extra round-trip before opening images. |
| 5 | **Check whether anything on screen moved or changed** | 4/30* | 5 | 1.19 MB | Yes, at **+20–35 s** cost | **#1 hidden time sink on Neon.** Static stills never state whether the underlying screen changed; Neon opens `recording.mp4` (3/3 `skill=Off`) or runs `cysms motion` (1/3 `skill=On`), and Astra runs `ffmpeg` tile previews on `recording.mp4`. |
| 6 | **Read raw telemetry / metadata / duplicate transcripts** (`events.json`, `manifest.json`, `transcript.txt`, `transcript.json`) | 12/30 | 15 | 109 KB | **No (100% redundant)** | Top-level exposure causes all 5 models to dump 26–292 KB of pointer coordinates and duplicate JSON before knowing `README.md` already has it. |
| 7 | **Load skill instructions** (`SKILL.md`) | 15/15 (when on) | 15 | 2.5 KB | Yes, mixed cost | Helped Sonnet (-2.6 s), hurt Neon (+7.6 s) and Opus (+2.6 s) by adding a turn and tempting unneeded `cysms` calls on short takes. |
| 8 | **Check local workspace for project/agent context** | 7/30 | 7 | 0 B | N/A (empty scratch) | Expected when the user's complaint implies fixing code. |
| 9 | **Extract a missing frame / close-up / clean view** | 2/30 | 2 | 0 B | Mixed (clamping bug) | Needed on gaps (`real-66s`, `real-87s`) and pointer occlusion; on short takes, only triggered when skill/README tempted exploration. |

*\*In `shipped-46d58a6` without skill, 3/3 Neon runs opened `recording.mp4` to check motion; in `candidate-a` without skill, 3/3 Neon runs opened `recording.mp4` and 3/3 Astra runs ran `ffmpeg` on `recording.mp4`.*

Across **all 303 unique trials in this study** (8 takes × 5 models × 32 variants), the exact same intent hierarchy holds at scale: **see screen/target** (`300/303` trials, 1,483 calls), **read brief/timeline** (`274/303`, 279 calls), **discover folder layout** (`257/303`, 336 calls), **check workspace context** (`122/303`, 223 calls), **discover `frames/`** (`104/303`, 105 calls), **check motion via video/`ffmpeg`** (`92/303`, 101 calls), **extract via CLI** (`57/303`, 141 calls), **read redundant JSON/TXT** (`57/303`, 153 calls), **load `SKILL.md`** (`29/303`, 29 calls), and **listen to `.m4a`** (`2/303`, 2 calls).

### 2.2 Representative step-by-step intent tables (`real-2s`, `shipped-46d58a6`, `skill=Off`)

#### Gemini Neon High (`agy`, median run: **58.6 s**, 6 turns, 13 calls, **122,063** in / 3,531 out, `right`)

| Step | Turn | t (s) | What it did | What it was trying to learn (quoted / inferred) | Answered? | Cum. Input Tok |
| ---: | ---: | ---: | --- | --- | --- | ---: |
| 1 | 1 | 6.2 | `ls -la <rec>/ && ls -la <cwd>` | Discover folder layout and workspace *(quoted: "Listing contents of both target directories to identify the project setup and recording files")* | Partially | 10,129 |
| 2–5 | 2 | 13.6 | `read_file` `README.md`, `manifest.json`, `transcript.txt`, `transcript.json` | Get timeline, metadata, and exact transcript *(inferred)* | Only `README.md`; 3/4 redundant | 20,920 |
| 6 | 2 | 13.6 | `ls -la <rec>/frames` | See what PNG frames exist *(inferred)* | No (already in `README.md`) | 20,920 |
| 7–10 | 3 | 23.0 | `read_file` all 4 PNGs (`000.000`, `001.526`, `001.868`, `003.897`) | See screen state and what was circled *(inferred)* | Yes, but 3 of 4 redundant | 33,426 |
| 11–12 | 4 | 30.9 | `read_file` `events.json` (26.4 KB) + `git status/log` | Check pointer/stroke timing and workspace state *(inferred)* | No (`events.json` useless) | 50,858 |
| 13 | 5 | 37.1 | `read_file` `recording.mp4` (395 KB) | Check whether anything on the underlying screen moved or stayed frozen *(quoted from interview)* | Yes, at **+27.7 s / +71K tok** cost | 85,921 |
| — | 6 | 58.6 | Final response (1,856 thought tokens) | Synthesize video + frames into answer | Yes | 122,063 |

#### Claude Opus 5.5 (`claude`, median run: **15.7 s**, 7 turns, 6 calls, **124,254** in / 1,417 out, `right`)

| Step | Turn | t (s) | What it did | What it was trying to learn (inferred) | Answered? |
| ---: | ---: | ---: | --- | --- | --- |
| 1 | 2 | 2.0 | `Bash`: `ls -laR <rec>/` | Discover files and subdirectories | Partially |
| 2 | 3 | 4.1 | `Bash`: `cat README.md manifest.json transcript.json transcript.txt; head events.json` | Read all metadata & transcript in one shot | Only `README.md`; 4/5 redundant |
| 3–5 | 4–7 | 5.5–8.7 | `Read`: `001.868.png`, `000.000.png`, `003.897.png` | See screen before, during, and after drawing | Yes (2 of 3 redundant) |
| 6 | 8 | 9.5 | `Bash`: `ls -la <cwd> && git log` | Check workspace for code | N/A |

#### Claude Sonnet 5.5 (`claude`, median run: **11.8 s**, 5 turns, 4 calls, **93,860** in / 1,159 out, `right`)

| Step | Turn | t (s) | What it did | What it was trying to learn (inferred) | Answered? |
| ---: | ---: | ---: | --- | --- | --- |
| 1 | 1 | 2.2 | `Bash`: `ls -la <rec>/; ls -la <cwd>` | Discover files in recording and workspace | Partially |
| 2 | 2 | 4.7 | `Bash`: `cat README.md manifest.json transcript.txt transcript.json; ls frames; head -c 3000 events.json` | Read every text/JSON file at once | Only `README.md`; 4/5 redundant |
| 3–4 | 3–4 | 6.0–6.5 | `Read`: `001.868.png`, `000.000.png` | Compare circled frame against initial screen | Yes |

#### Codex GPT-6.2 Sol (`codex`, median run: **11.8 s**, 4 turns, 6 calls, **56,207** in / 339 out, `right`)

| Step | Turn | t (s) | What it did | What it was trying to learn (quoted / inferred) | Answered? |
| ---: | ---: | ---: | --- | --- | --- |
| 1–2 | 1 | 3.6 | `ls -lah <rec>`; `ls -la; rg --files` | Discover recording files and workspace *(quoted: "I'll inspect the recording and check what's available in the workspace")* | Partially |
| 3 | 2 | 5.6 | `cat README.md manifest.json transcript.txt; ls frames; head events.json` | Read brief + metadata + event head *(inferred)* | Only `README.md`; 4/5 redundant |
| 4–6 | 3 | 8.4 | `imageView`: `000.000.png`, `003.897.png`, `001.868.png` | Inspect start, drawing, and end frames *(inferred)* | Yes (2 of 3 redundant) |

#### Codex GPT-6.3 Astra (`codex`, median run: **14.5 s**, 5 turns, 5–8 calls, **61,168** in / 330 out, `partly right`)

| Step | Turn | t (s) | What it did | What it was trying to learn (quoted / inferred) | Answered? |
| ---: | ---: | ---: | --- | --- | --- |
| 1 | 1 | 3.9 | `ls -lah <rec>` | Discover recording layout *(quoted)* | Partially |
| 2 | 2 | 6.1 | `cat README.md transcript.txt manifest.json; head events.json` | Read brief + metadata *(inferred)* | Only `README.md`; 3/4 redundant |
| 3–5 | 3–4 | 9.0–11.1 | `imageView`: `001.868.png`, `003.897.png`, `000.000.png` | Check screen before/during/after gesture *(inferred)* | Yes (2 of 3 redundant) |

#### Gemini Neon High on long walkthrough (`real-87s`, `idea6-top-no-mp4`, `skill=Off`: **152.4 s**, 7 turns, 18 calls, **166,254** in / 15,361 out, `right`)

| Step | Turn | t (s) | What it did | What it was trying to learn (inferred / interview) | Answered? | Cum. Input Tok |
| ---: | ---: | ---: | --- | --- | --- | ---: |
| 1 | 1 | 6.7 | `ls -la` workspace + `<rec>/` | Discover recording files and project setup | Partially | 10,468 |
| 2–3 | 2 | 17.4 | `read_file README.md` + `ls data/` + `git status` | Read timeline brief and inspect workspace | Yes (`README.md`) | 22,048 |
| 4–15 | 3 | 26.2 | `read_file` all 12 PNGs in one parallel batch | See every sampled state across the 87 s walkthrough | Yes (only +8.8 s, ~15K img tok!) | 42,677 |
| 16 | 4 | 57.3 | `cysms <dir> 19..24; 63..76; 78..85` | Inspect 3 exact deictic gaps between keyframes | No (version/path mismatch) | 70,609 |
| 17–18 | 5–6 | 72.0 | `cysms --help` → `cysms grid` retry | Recover working CLI syntax & extract gaps | No (`movie unavailable` in `data/`) | 134,052 |
| — | 7 | 152.4 | Final synthesis (**+80.4 s**, 7,212 thought tok) | Synthesize full UX walkthrough | Yes (`right`) | 166,254 |

Notice the dramatic contrast with `real-2s`: reading all **12 full-resolution PNGs** in parallel took only **8.8 s (~15K image tokens)**, whereas **2 failed CLI recovery turns** cost **+14.7 s and +63.5K cumulative input tokens**!

### 2.3 What the agents told us in same-session interviews (redacted format feedback)

Every reader answered the same three questions immediately after Turn 1. Themes were strikingly unanimous across all five models:

- **Q1 — What could you not find quickly?**
  - **Neon High:** *"Whether anything on the underlying screen actually moved or changed between the sampled frames, or if it was completely frozen for the whole clip. The four pre-extracted frames mainly tracked your annotation stroke appearing and fading, so I had to open `recording.mp4`."* (And on `skill=On`: *"A close-up of what was actually inside the circled region without having to guess pixel coordinates for `cysms frame --box`"* and *"my first `cysms motion ... 0..3.9` failed because `3.9` exceeded `3.898s` (forcing a retry)."*)
  - **Claude Opus 5.5:** *"I wanted to know whether [the screen content] was finished, half-drawn, or still being drawn. The README had a speech line, a pointer rest, and a drawing-ended event, but nothing about what was on screen under the circle."* And on Candidate A: *"In the event index, the action labeled `drew` was easy to misread as the app drawing. It was actually your annotation."*
  - **Codex Astra 6.3:** *"What actually changed during the recording... what happens there before, during, and after they circle it."*
  - **Neon High (`real-6s`, 6.4 s take):** *"Because `README.md` and `transcript.json` flagged an Apple fallback / Wispr timeout, I couldn't tell from the text files if speech had been cut off or if the user simply stopped talking. I had to open `recording.mp4` directly."*
  - **Neon High (`real-66s`, 66.1 s take):** *"What happened visually during the 33 s–45 s gap (`c9`–`c12`)... `README.md` listed `click` and `screen change` events there, but none had pre-extracted frames."* And on `idea6`: *"From the `README.md` index alone (`1.` through `11.` spaced every ~6 s), I couldn't tell which frames represented real visual changes versus almost-identical views of the same screen, so I had to open all 11."*
  - **Neon High (`real-87s`, 86.8 s take):** *"The exact click sequence and pointer path between keyframes during the deictic `'here / this / like this'` moments — specifically 19–24 s, 62–76 s, and 77–83 s."* And on `eff-crop-only`: *"Each frame was tightly cropped around the cursor and spaced ~6–8 s apart, so I couldn't directly see the full uncropped layout or the full sub-category labels."*
  - **Neon High (`vague-move`, storyboard):** *"Because the frame was captured at `5.75 s` (when the arrow finished) while the words `'Right underneath that one'` aren't spoken until `6.1 s–7.6 s`, I couldn't be sure from `story.png` alone whether the pointer kept moving or stopped."*
  - **Neon High (`trace-line`, `idea6` / `width-640`):** *"Everything about the error was easy to find once I opened `README.md` and the frames — the only friction was having to manually transcribe the terminal output and traceback from PNG screenshots."* And at 640 px: *"Because the frames were 640×386, individual terminal glyphs were only a few pixels tall, so I had to crop and upscale the frame to double-check `B-2090` vs `B-2098`."*
  - **Neon High (`four-edits`, `density-3s`):** *"What I couldn't tell upfront from `README.md` alone was which few frames actually had the visual cue (the drawn circle/X or cursor target) versus which ones were static holds — so I had to open all 20 frames."*
  - **Codex Sol 6.2 (`real-87s`, `shipped` frames):** *"I was looking for the exact moments when the sidebar changed and when you pointed out the confusing links near the end. The saved frames didn't cover every moment."*
  - **Codex Sol 6.2 (`trace-line`, `crop-only` / `width-640`):** *"The first two frames cut off the right side of the traceback."* / *"The still frames were too small to read it reliably."*
- **Q2 — What did you open that turned out to be useless?**
  - **`events.json`** — named by **all 5 models** (`Neon`, `Opus`, `Sonnet`, `Astra`, `Sol`): *"26 KB of raw `(x, y, time)` pointer/stroke samples when the drawn circle was already visible in the frames."*
  - **`manifest.json`, `transcript.txt`, `transcript.json`** — named by 4/5 models: *"completely redundant with `README.md`."*
  - **Bookend, paste-tail, & faded frames (`000.000.png`, `001.868.png`, `003.897.png`, `085.291.png`)** — named by Neon, Astra, and Sol: *"`001.526.png` already showed the full circle; `001.868.png` was just the same circle half-faded."* / *"I opened the frame at `85.291` seconds. It showed the coding workspace after you'd switched away."*
  - **`recording.mp4` (and `ffmpeg` preview on Astra)** — named by Neon and Astra on Candidate A: *"The MP4 preview and video metadata. The annotated frame already showed the relevant moment."*
- **Q3 — If you could have asked the folder one question and got the answer directly:**
  - **Neon High:** *"What app/UI element did the user circle while speaking, and what (if anything) changed on the screen outside their annotation during the clip?"*
  - **Codex Astra 6.3:** *"What is the user pointing at, and what happens there before, during, and after they circle it?"*
  - **Codex Sol 6.2 (`real-87s` / `trace-line`):** *"Show me the frames immediately before and after each click you called out, with the matching transcript line."* / *"What exact error is highlighted at 5.35 seconds, and which file and line raised it?"*
  - **Claude Opus 5.5:** *"What app/window was active, what did the user's stroke surround, and did anything on screen change during the clip?"*

### 2.4 How the five readers read differently

Across all trials, the five models exhibit sharply distinct failure modes and tool habits — proving that a format tuned for only one reader breaks another:

- **Gemini Neon High (`agy`):** The **only** reader that opens `recording.mp4` natively via `read_file` (53 times across this study whenever `.mp4` is exposed, adding +22–28 s), and the most willing to batch 12–20 PNGs in a single parallel turn (opening 20 PNGs in 4 turns for only 73.6K tokens). At `high` reasoning effort, its final synthesis turn alone spends ~15 s on short takes (~1,500–2,000 thought tokens) and up to 80 s on 87 s walkthroughs (~7,200 thought tokens), setting an irreducible latency floor.
- **Claude Opus 5.5 (`claude`):** Most accurate reader overall (3/3 `right` across `shipped`, `candidate-a`, `idea6`, and `true-one-file` on `real-2s`), never touches `recording.mp4` or `ffmpeg`, but opens frames conservatively and is sensitive to ambiguous action wording (`drew` triggered `cysms` 2/3 times on `candidate-a`, +3.4 s).
- **Claude Sonnet 5.5 (`claude`):** Fastest reader (7.7–11.8 s on `real-2s`), gets the largest boost from `SKILL.md` on messy folders (`1/3 → 3/3` right), and stops at `sheet.png` on long walkthroughs (`10.7 s`), **but** is uniquely vulnerable to mistaking the screen-recorder overlay stroke for app content when given only 1 frame over a drawing-canvas app (`0/3` on 1-frame vs `3/3` when given a clean before-frame).
- **Codex GPT-6.3 Astra (`codex`):** Never opens `.mp4` natively, but compulsively runs `ffmpeg` (`tile=2x2` grids) whenever `recording.mp4` is visible at the root (9/15 runs). Once `recording.mp4` moves into `data/`, Astra drops cleanly to **10.0–11.1 s / 33.3K tokens** (the leanest output-token reader: ~200–350 out tok).
- **Codex GPT-6.2 Sol (`codex`):** Frequently ignores `"do NOT open data/"` when no skill is loaded (`3/3` on `idea6` `skill=Off` ran `ls data/` → `cat data/transcript.json`, raising tokens to 67.7K); loading `SKILL.md` eliminates that detour (`8.9 s / 52.1K`), and `true-one-file` (no `data/` sibling) drops Sol to **8.4 s / 39.8K**.

---

## 3. Baseline (`shipped-46d58a6`) vs Candidate A (working tree)

### 3.1 `real-2s` (3.9 s take — the 43-second case), all 5 agents (`n=3` per cell, measured)

| Model | Condition | Skill | Med s | Worst s | Med Turns | Med Calls | Text Read | Imgs | Video | Med Input Tok (incl. cache) | Med Out Tok | `cysms` | Grade (R/P/W) |
| --- | --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | --- |
| **Neon High** | `shipped-46d58a6` | Off | **58.6** | 65.6 | 5.0 | 13.0 | 27.4 KB | 4.0 | **3/3** | **122,063** | 3,660 | 0/3 | 3/0/0 |
| **Neon High** | `shipped-46d58a6` | On | **66.2** | 67.8 | 7.0 | 9.0 | 1.5 KB | 5.0 | 0/3 | **104,234** | 4,261 | 3/3 | 2/1/0 |
| **Neon High** | `candidate-a` | Off | **59.4** | 64.2 | 5.0 | 6.0 | 0.3 KB | 1.0 | **3/3** | **62,358** | 3,691 | 0/3 | 3/0/0 |
| **Opus 5.5** | `shipped-46d58a6` | Off | **15.7** | 17.2 | 7.0 | 6.0 | 27.4 KB | 3.0 | 0/3 | **124,254** | 1,417 | 0/3 | 3/0/0 |
| **Opus 5.5** | `shipped-46d58a6` | On | **18.3** | 20.5 | 9.0 | 7.0 | 27.4 KB | 3.0 | 0/3 | **148,447** | 1,560 | 0/3 | 3/0/0 |
| **Opus 5.5** | `candidate-a` | Off | **19.1** | 23.5 | 6.0 | 5.0 | 0.3 KB | 2.0 | 0/3 | **126,023** | 1,597 | 2/3 | 3/0/0 |
| **Sonnet 5.5** | `shipped-46d58a6` | Off | **11.8** | 12.1 | 5.0 | 4.0 | 27.4 KB | 2.0 | 0/3 | **93,860** | 1,159 | 0/3 | 1/2/0 |
| **Sonnet 5.5** | `shipped-46d58a6` | On | **9.2** | 9.3 | 6.0 | 4.0 | 0.7 KB | 2.0 | 0/3 | **89,850** | 956 | 0/3 | 3/0/0 |
| **Sonnet 5.5** | `candidate-a` | Off | **10.9** | 11.8 | 4.0 | 3.0 | 0.3 KB | 1.0 | 0/3 | **88,152** | 1,068 | 0/3 | **0/3/0** |
| **Astra 6.3** | `shipped-46d58a6` | Off | **14.5** | 18.5 | 5.0 | 5.0 | 26.6 KB | 3.0 | 0/3 | **61,168** | 330 | 0/3 | 0/3/0 |
| **Astra 6.3** | `shipped-46d58a6` | On | **13.4** | 23.6 | 4.0 | 5.0 | 0.7 KB | 3.0 | 0/3 | **47,001** | 264 | 0/3 | 1/2/0 |
| **Astra 6.3** | `candidate-a` | Off | **17.3** | 18.2 | 5.0 | 5.0 | 0.3 KB | 2.0 | 0/3* | **58,219** | 348 | 0/3 | 1/2/0 |
| **Sol 6.2** | `shipped-46d58a6` | Off | **11.8** | 14.4 | 4.0 | 6.0 | 26.6 KB | 3.0 | 0/3 | **56,207** | 339 | 0/3 | 3/0/0 |
| **Sol 6.2** | `shipped-46d58a6` | On | **10.4** | 13.2 | 4.0 | 5.0 | 0.7 KB | 3.0 | 0/3 | **53,084** | 258 | 0/3 | 0/3/0 |
| **Sol 6.2** | `candidate-a` | Off | **13.8** | 15.9 | 5.0 | 6.0 | 1.1 KB | 1.0 | 0/3 | **67,457** | 369 | 0/3 | 1/2/0 |

*\*Astra did not call `read_file` on `recording.mp4`, but ran `ffmpeg -vf scale=640:-1,tile=2x2` on `recording.mp4` on Turn 2 before opening the PNG.*

**Critical finding on Candidate A:** As built in the working tree, **Candidate A failed to speed up 4 of 5 models on `real-2s`** (Neon 58.6→59.4 s, Opus 15.7→19.1 s, Astra 14.5→17.3 s, Sol 11.8→13.8 s) and **dropped Sonnet correctness to 0/3**! Three root causes explain 100% of this failure:
1. **`recording.mp4` remained at the top level.** On Turn 2 (before reading `README.md`'s warning), Neon speculatively called `read_file(recording.mp4)` in parallel with `README.md` (3/3 runs, +22 s), and Astra ran `ffmpeg` on `recording.mp4` to build its own 2×2 grid.
2. **Sampling at `stroke.end + 0.05 s` (`001.868.png`) captured half-faded ink.** With only 1 frame available and the circle half-faded, Sonnet failed to recognize the user's circling gesture (0/3 right), and Opus ran `cysms` to extract extra frames (2/3 runs, +3.4 s).
3. **`README.md` omitted screen-change status ("Screen: static") and labeled the annotation `drew`**, which Opus noted was easily confused with app content rather than the user's pointer annotation.

### 3.2 Where the 43 seconds (58.6 s measured median on Neon High) and 122K tokens go: the ledger

Breaking the median baseline Neon High run (`real-2s`, `shipped-46d58a6`, `skill=Off`: **58.6 s**, 6 turns, 13 calls, **122,063** input tokens / 3,660 output tokens) into an exact per-turn ledger:

| Turn | Elapsed (s) | Δ Wall (s) | Action(s) | Δ Context (tok) | Cum. Input Tok | Waste or Essential? |
| ---: | ---: | ---: | --- | ---: | ---: | --- |
| 1 | 6.2 | +6.2 | `ls -la <rec>/` + `ls -la <cwd>` | 10,129 | 10,129 | **Waste** (directory discovery; eliminated only by 1-file paste) |
| 2 | 13.6 | +7.4 | `read` `README.md` + `manifest.json` + `transcript.txt` + `transcript.json` + `ls frames/` | +662 | 20,920 | **50% Waste** (`README.md` essential; 3 sidecars + `ls frames/` wasted) |
| 3 | 23.0 | +9.4 | `read` all 4 PNGs (`000.000`, `001.526`, `001.868`, `003.897`) | +1,715 | 33,426 | **75% Waste** (3 of 4 frames redundant; separate turn caused by `frames/` nesting) |
| 4 | 30.9 | +7.9 | `read` `events.json` (26.4 KB) + `git status/log` | +4,926 (+19,945 peak) | 50,858 | **100% Waste** (`events.json` raw pointer dump never needed) |
| 5 | 37.1 | +6.2 | `read` `recording.mp4` (395 KB native video) | +17,631 | 85,921 | **100% Waste** (speculative motion check because brief didn't say screen was static) |
| 6 | 58.6 | **+21.5** | Final synthesis (1,856 thought tok + answer) | +1,179 | 122,063 | **Irreducible floor** (~15 s thinking at `high` effort; +6.5 s extra from video payload) |

**After killing that waste (`real-2s`, Neon High, `skill=Off`):**
- **Best folder (`idea6-top-no-mp4`, 28.9 s, 3 turns, 33,518 in tok):** Turn 1 (`ls` sees `README.md` + `01_001.526s.png`, 7.3 s / 10,120 tok) → Turn 2 (`read README.md` + `read 01_001.526s.png` **in parallel**, +6.6 s / 20,833 cum tok) → Turn 3 (final answer, 1,461 thought tok, +15.0 s / 33,518 cum tok). Three entire turns (`ls frames/`, `events.json`, `recording.mp4`) vanish.
- **Standalone 1-file (`true-one-file`, 27.4 s median / 25.4 s best, 2 turns, 22,275 in tok):** Turn 1 (`read recording.png` directly, 7.7 s / 10,115 tok) → Turn 2 (final answer, +19.7 s / 22,275 cum tok). Even the `ls` turn vanishes — a **5.5× input-token cut**.

Diffing per-turn provider token counts across all five models on `real-2s` (`shipped-46d58a6`, `skill=Off`) reveals the dominant law of agent recording efficiency:

| Model | Base system + paste ctx | Cost of 1 extra LLM turn | Cost of 1 × 1280×720 PNG | Cost of `events.json` (26 KB) | Turns vs PNGs trade-off |
| --- | ---: | ---: | ---: | ---: | --- |
| **Neon High** | ~10,110 tok | **+12,500–35,600 cum. tok** (+6–10 s) | ~1,160 tok | **+19,945 tok** (~60K cum. over 3 turns) | **1 turn ≈ 11–30 PNGs** |
| **Opus 5.5** | ~19,666 tok | **+24,000–29,500 cum. tok** (+2–4 s) | ~1,225 tok | ~6,500 tok (head) | **1 turn ≈ 20 PNGs** |
| **Sonnet 5.5** | ~19,472 tok | **+22,000–27,400 cum. tok** (+2–3 s) | ~1,225 tok | ~6,500 tok (head) | **1 turn ≈ 20 PNGs** |
| **Sol 6.2** | ~12,337 tok | **+13,000–16,700 cum. tok** (+2–3 s) | ~820 tok | ~4,000 tok (head) | **1 turn ≈ 16–20 PNGs** |
| **Astra 6.3** | ~10,388 tok | **+11,000–14,700 cum. tok** (+2–3 s) | ~850 tok | ~4,000 tok (head) | **1 turn ≈ 13–17 PNGs** |

**Key law:** Cutting **one** tool round-trip saves **10× to 30× more tokens** (and 3–8 s more wall time) than shrinking or removing a PNG. On Neon High specifically, the final synthesis turn alone spends **~15.0 s** (~1,460–1,980 thinking tokens + ~750 answer tokens), which sets a hard physical latency floor of **~20–22 s** for 1 tool turn (2 LLM turns) and **~28–30 s** for 2 tool turns (3 LLM turns) at `high` reasoning effort.

### 3.3 Before vs after WITH the skill loaded (`real-2s`, `skill=On`, `n=3`, every attempt reported)

Because the owner's original 43 s observation was a single run where the skill was likely not loaded, comparing against only `skill=Off` would overstate the gain. Measuring **before (`shipped-46d58a6`) vs after (`idea6-top-no-mp4`) WITH the skill loaded** across three reader models (`n=3` each, reporting every attempt):

| Model | Condition (`skill=On`) | Med s (Worst) | Med InTok | `cysms` | Grade | Every attempt (`wall / turns / inTok / grade`) |
| --- | --- | ---: | ---: | ---: | --- | --- |
| **Neon High** | `shipped-46d58a6` | **66.2 s** (67.8 s) | **104,234** | 3/3 | 2/1/0 | r1: 67.8s/7t/165K/R · r2: 66.0s/7t/103K/R · r3: 66.2s/7t/104K/P |
| **Neon High** | `idea6-top-no-mp4` | **37.4 s** (51.7 s) | **57,656** | **0/3** | **3/0/0** | r1: 51.7s/5t/58K/R · r2: 36.0s/4t/44K/R · r3: 37.4s/5t/57K/R |
| **Sonnet 5.5** | `shipped-46d58a6` | **9.2 s** (9.3 s) | **89,850** | 0/3 | **3/0/0** | r1: 8.6s/6t/89K/R · r2: 9.2s/6t/89K/R · r3: 9.3s/6t/89K/R |
| **Sonnet 5.5** | `idea6-top-no-mp4` | **8.3 s** (9.2 s) | **87,434** | 0/3 | 0/2/1* | r1: 7.7s/5t/87K/W · r2: 8.3s/5t/87K/P · r3: 9.2s/5t/87K/P |
| **Sol 6.2** | `shipped-46d58a6` | **10.4 s** (13.2 s) | **53,084** | 0/3 | 0/3/0 | r1: 10.4s/4t/53K/P · r2: 13.2s/5t/68K/P · r3: 9.3s/4t/52K/P |
| **Sol 6.2** | `idea6-top-no-mp4` | **8.9 s** (9.4 s) | **52,145** | 0/3 | **2/1/0** | r1: 9.4s/4t/52K/R · r2: 8.5s/4t/52K/P · r3: 8.9s/4t/52K/R |

Two discoveries stand out immediately when the skill is loaded:
1. **Even with the skill loaded, the folder improvements still cut Neon High by 1.8× in both time and tokens** (66.2 s → 37.4 s; 104.2K → 57.7K; `cysms` 3/3 → 0/3; correctness 2/3 → 3/3), and raised Sol from 0/3 to 2/3 right while stopping Sol's `data/` detours (52.1K vs 67.7K `skill=Off`).
2. **Loading `SKILL.md` adds a fixed +1-turn tax on clean folders:** on `idea6-top-no-mp4`, having the skill loaded made Neon High **+8.5 s and +24.2K tokens slower** (37.4 s / 57.7K vs 28.9 s / 33.5K without skill) and added **+21.6K tokens** to Sonnet (87.4K vs 65.8K), solely from the extra `read SKILL.md` turn.
3. **Why Sonnet scored 3/3 on `shipped-46d58a6` (`skill=On`) but 0/2/1 on 1-frame `idea6`:** on a recording taken over a drawing-canvas app, seeing **2 frames** (before-annotation clean frame + annotated frame) made it unmistakable to Sonnet that the blue circle was the screen recorder's overlay rather than a stroke inside the app. With only **1 frame**, even with text in `README.md` calling it `"user's screen annotation"`, Sonnet misread the recorder's overlay as an app drawing! That is a real **1-frame vs 2-frame accuracy trade-off** when the user draws on top of a visual/canvas app.

---

## 4. Skill discovery & Deixis frame-picker evaluation

### 4.1 Why Antigravity in T3 Code never loaded `see-my-screen` (measured)

Controlled discovery probes against `agy` 1.5.32 with isolated `--gemini-dir` and official `agy-customizations` documentation establish the exact mismatch:

| Discovery path | Standalone `agy -p` / `agy acp` | T3 Code Antigravity ACP | `46d58a6` `AgentSetup.swift` installs here? |
| --- | :---: | :---: | :---: |
| `~/.agents/skills/` | **No** | **No** | Yes (for Codex) |
| `~/.gemini/skills/` | Yes | **No** | Yes (for Gemini) |
| `~/.gemini/config/skills/` | Yes *(documented global tier)* | **Yes** *(in T3 `config/skills.json`)* | **No** |
| `~/.gemini/antigravity-cli/skills/` | Yes | **Yes** *(in T3 `config/skills.json`)* | **No** *(added in working tree)* |
| `<project>/.agents/skills/` | Yes | Yes | N/A (workspace-scoped) |

**Root cause:** T3 Code runs `agy acp` with an isolated provider `GEMINI_HOME` whose generated `config/skills.json` registers **only** `~/.gemini/config/skills` and `~/.gemini/antigravity-cli/skills`. Because `46d58a6` installed only to `~/.gemini/skills` and `~/.agents/skills`, T3 Code never saw the skill.

**Does loading the skill actually help?** When installed where each agent genuinely loads it (15/15 pickup rate across all 5 models in Table 3.1):
- **Sonnet 5.5:** Helped (-2.6 s, -4K tok, 1/3 → 3/3 right) — skipped `ls` and `events.json`.
- **Sol 6.2 & Astra 6.3:** Marginal time savings (-1.4 s / -1.1 s), -3K to -14K tok.
- **Neon High & Opus 5.5:** **Made them slower** (Neon 58.6→66.2 s, +2 turns; Opus 15.7→18.3 s, +2 turns) because reading `SKILL.md` cost a turn and tempted Neon into unnecessary `cysms` calls (`--box --clean`, `motion --strip`) on a 3.9 s take. **Conclusion:** Make the folder self-explanatory with zero skill; treat the skill as optional and strictly non-tempting on short takes.

### 4.2 Testing the field note's deixis frame-picker claim (measured)

Comparing `shipped-46d58a6` (clicks/rests), `candidate-a` (working tree), and a scripted **deixis-dwell** picker (for each sentence containing `this`/`that`/`here`/`there`/`these`/`those`, pick the longest pointer dwell inside that sentence or its midpoint, plus finished drawings) against ground-truth needed moments:

| Take | Word timing | Rule | Hits / Needed | Hit rate | Picks | Wasted picks |
| --- | --- | --- | ---: | ---: | ---: | ---: |
| `real-87s` (86.8 s, 28 clicks) | Interpolated | `shipped-46d58a6` | 4 / 9 | **44%** | 12 | 8 |
| `real-87s` | Interpolated | `candidate-a` | 6 / 9 | **67%** | 12 | 6 |
| `real-87s` | Interpolated | `deixis-dwell` | 6 / 9 | **67%** | 12 | 7 |
| `real-66s` (66.1 s) | Interpolated | `shipped-46d58a6` | 4 / 4 | 100% | 12 | 8 |
| `real-66s` | Interpolated | `candidate-a` | 4 / 4 | 100% | 11 | 7 |
| `real-66s` | Interpolated | `deixis-dwell` | 3 / 4 | 75% | 11 | 8 |
| `four-edits` (60 s, 4 drawings) | Exact | `shipped-46d58a6` | 4 / 4 | 100% | 8 | 4 |
| `four-edits` | Exact | `candidate-a` | 4 / 4 | 100% | 10 | 6 |
| `four-edits` | Exact | `deixis-dwell` | 4 / 4 | 100% | **6** | **2** |
| `hands-free-review` (195 s) | Exact | `candidate-a` | 4 / 4 | 100% | 12 | 8 |
| `hands-free-review` | Exact | `deixis-dwell` | 4 / 4 | 100% | **10** | **6** |
| `vague-move` (14 s, 2 drawings) | Exact | `shipped-46d58a6` | 2 / 2 | 100% | 6 | 4 |
| `vague-move` | Exact | `candidate-a` | 2 / 2 | 100% | **2** | **0** |
| **Pure deixis (no drawing shortcut)** across 5 synthetic takes | **Exact** | `deixis-dwell` | **12 / 12** | **100%** | 21 | 10 |
| **Pure deixis (no drawing shortcut)** across 5 synthetic takes | **Interpolated** | `deixis-dwell` | **8 / 12** | **67%** | 21 | 14 |

**Verdict on the deixis claim:**
1. **With exact word times, the field note's claim holds completely:** pure deixis-dwell hits **12/12 (100%)** of needed targets across all 5 synthetic takes and cuts wasted picks on `four-edits` from 6 (Candidate A) down to **2** (because Candidate A's `duration / 6` budget forces it to pad 6 filler frames).
2. **With interpolated word times (tonight's real takes), pure deixis degrades by 33 percentage points (100% → 67%)** — matching the exact 6/9 (67%) ceiling on `real-87s` where uniform interpolation shifts sentence boundaries by 2–5 s and 21 deictic sentences crowd the 12-frame cap.
3. **Also spotted in Candidate A's brief builder:** slicing speech strictly at `word.start <= frame.time` chops sentences mid-phrase across consecutive moments (e.g. `"Could you make this"` / `"button bigger?"`). Grouping whole sentences with their nearest frame makes the brief dramatically clearer.

---

## 5. Ranked inefficiencies & ablation results (`real-2s`, Neon High, `skill=Off`, `n=3` each)

### 5.0 Top inefficiencies ranked by measured savings (Neon High, `real-2s`)

| Rank | Inefficiency | Measured cost today | Fix | Measured saving (`real-2s`, Neon) | Correctness impact |
| ---: | --- | --- | --- | --- | --- |
| 1 | **`recording.mp4` exposed at folder root** | Neon opens video natively (3/3, +22.3 s, +34K tok); Astra runs `ffmpeg` (+3 s) | Move `recording.mp4` into `data/` (`idea5-hide-mp4`) | **-22.3 s, -16.7K to -34K tok** (`vid` 3/3 → 0/3) | None (3/3 right) |
| 2 | **Speculative sidecar reads (`events.json`, `manifest.json`, `transcript.*`) + missing "complete brief / read nothing else" header** | 4/5 models dump 26–292 KB of duplicate JSON/TXT; Neon loses 1–2 turns | Complete brief README + move JSONs to `data/` (`part1` + `part2` + `idea4`) | **-16.5 s, -36.6K tok** (even alone in `part2`) | None (3/3 right) |
| 3 | **Nesting 1–3 stills inside `frames/` subdirectory** | `ls` cannot see image filenames → forces an extra LLM turn (`ls` → `README` → `frames/*.png`) | Place stills at top level alongside `README.md` (`idea6-top-no-mp4`) | **-8.2 s, -12.1K tok** (4t → 3t; `idea5` → `idea6`) | None on Neon/Opus (3/3 right) |
| 4 | **No screen-change summary (`Screen: static`) + unnecessary CLI footer on short takes** | Agents open `recording.mp4` or invoke `cysms` just to verify whether anything moved | State screen-change count in line 1; omit CLI footer when `Gaps: none` | **-15.3 s, -15.0K tok** (`candA` → `idea4`; kills `idea1` +40 s CLI detour) | Prevents `cysms` timeout/retry loops |
| 5 | **Directory paste target forces mandatory Turn-1 `ls`** | +6–7 s and +10–24K tok on every single paste across all 5 models | Standalone single captioned `.png` paste (`true-one-file`, owner decision) | **-1.5 s further on Neon (-11.2K tok → 22.3K = 5.5× cut)**; -4.2 s / -28K on Sol | Caution on drawing-canvas apps (Sonnet 0/3 without before-frame/legend) |
| 6 | **Missing explicit line-1 open directive** | Without line 1 telling agents what to open and stop, Neon drifts into `events.json`/`cysms` (worst 98.1 s, 99K tok) | Explicit `"Open <paths> now (in parallel)... do NOT open data/"` (`readme-open-now`) | **-17.8 s median (-46.3 s worst), -51.7K tok** vs `readme-no-open-now` | None (3/3 right) |
| 7 | **Half-faded drawing timestamp (`stroke.end + 0.05 s`) & click-driven frame selection on long takes** | Drops Sonnet to 0/3 right on `real-2s`; misses 5/9 moments on `real-87s` (44% hit rate) | Sample peak ink before fade; use deixis+dwell once word timings are exact | **Restores correctness** (Sonnet 0/3 → 3/3; Opus -3.4 s; deixis 44% → 100% on exact words) | Major accuracy win |

### 5.1 Redesign parts tested alone vs combined (`real-2s`, Neon High, `skill=Off`, measured)

| Variant | What changed | `n` | Med s (Worst) | Turns | Calls | Imgs | Video | Med Input Tok | Delta vs Shipped | Grade |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | --- | --- |
| `shipped-46d58a6` (baseline) | Today's format | 3 | **58.6** (65.6) | 5.0 | 13.0 | 4.0 | 3/3 | **122,063** | — | 3/0/0 |
| Part 1 (`clean-ls`) | Move JSONs to `data/`, drop `transcript.txt` | 3 | **54.0** (58.5) | 5.0 | 12.0 | 4.0 | 3/3 | **88,256** | -4.6 s / -28% tok | 3/0/0 |
| Part 2 (`brief-readme`) | Complete brief + "open listed frames; read nothing else" | 3 | **42.1** (47.4) | 4.0 | 11.0 | 4.0 | 0/3 | **85,484** | -16.5 s / -30% tok | 3/0/0 |
| Part 3 (`speech-frames` alone) | 4→1 half-faded frame without brief/clean-ls | 3 | **82.0** (87.6) | 7.0 | 14.0 | 4.0 | 3/3 | **186,706** | **+23.4 s / +53% tok (worse)** | 3/0/0 |
| Part 4 (`captions-on` alone) | Burn caption strip below `46d58a6` frames | 3 | **59.8** (63.1) | 6.0 | 13.0 | 4.0 | 3/3 | **157,059** | +1.2 s / +29% tok | 3/0/0 |
| Part 5 (`verbless-cli` alone) | Verb-less CLI footer in README | 3 | **59.8** (62.3) | 5.0 | 13.0 | 4.0 | 3/3 | **122,386** | +1.2 s / +0% tok | 3/0/0 |
| `candidate-a` (all 5 bundled) | Working tree Swift indexer | 3 | **59.4** (64.2) | 5.0 | 6.0 | 1.0 | 3/3 | **62,358** | +0.8 s / -49% tok | 3/0/0 |
| `candA-no-captions` | Candidate A with captions stripped | 3 | **51.6** (67.2) | 5.0 | 6.0 | 1.0 | 3/3 | **62,266** | -7.0 s / -49% tok | 2/1/0 |
| `frames-top-level` | Candidate A with PNG at top level (no `frames/`) | 3 | **40.9** (49.4) | 3.0 | 5.0 | 1.0 | 3/3 | **34,389** | -17.7 s / -72% tok | 3/0/0 |
| `readme-open-now` | Candidate A + explicit line-1 open list | 3 | **43.6** (51.8) | 4.0 | 5.0 | 1.0 | 3/3 | **47,231** | -15.0 s / -61% tok | 3/0/0 |
| `readme-no-open-now` | Candidate A with no line-1 open/stop directive | 3 | **61.4** (98.1) | 5.0 | 10.0 | 1.0 | 3/3 | **98,958** | +2.8 s / -19% tok | 3/0/0 |
| `one-file` (folder) | Single captioned PNG + minimal README (`mp4` still top) | 3 | **43.9** (47.2) | 3.0 | 5.0 | 1.0 | 3/3 | **34,297** | -14.7 s / -72% tok | 3/0/0 |
| `one-file-direct` (with siblings) | Paste path to PNG, but `recording.mp4` still sibling | 3 | **39.3** (53.9) | 3.0 | 5.0 | 1.0 | 2/3 | **35,831** | -19.3 s / -71% tok | 3/0/0 |
| `idea1-paste-readme` | Paste path to Candidate A's `README.md` directly | 3 | **71.8** (73.2) | 7.0 | 7.0 | 1.0 | 0/3 | **89,230** | +13.2 s* (`cysms` retries) | 1/2/0 |
| `idea3-jpeg-1280` | Candidate A with JPEG q82 (67 KB vs 306 KB PNG) | 3 | **60.7** (65.8) | 4.0 | 5.0 | 1.0 | 3/3 | **48,265** | +2.1 s / -60% tok | 3/0/0 |
| `idea3-jpeg-960` | Candidate A with JPEG q82 @ 960 px (43 KB) | 3 | **57.8** (62.5) | 5.0 | 6.0 | 1.0 | 3/3 | **61,836** | -0.8 s / -49% tok | 3/0/0 |
| `idea4-intent-brief` | Screen-static header + peak ink + no CLI footer (`mp4` still top) | 3 | **44.1** (49.1) | 4.0 | 5.0 | 1.0 | 3/3 | **47,311** | -14.5 s / -61% tok | 3/0/0 |
| `idea5-hide-mp4` | `idea4` + move `recording.mp4` into `data/` | 3 | **37.1** (38.3) | 4.0 | 4.0 | 1.0 | **0/3** | **45,642** | -21.5 s / -63% tok | 3/0/0 |
| **`idea6-top-no-mp4`** | **`idea5` + top-level PNG (no `frames/`, no top `mp4`)** | 3 | **28.9** (35.0) | **3.0** | **4.0** | **1.0** | **0/3** | **33,491** | **-29.7 s (2.0×) / -73% (3.6× tok)** | **3/0/0** |

*\*`idea1-paste-readme` reached the image in 12.3 s (eliminating `ls` and `recording.mp4`), then exploded to 71.8 s solely because Candidate A's `cysms . 2.000` footer tempted Neon into checking motion and hit Candidate A's multi-timestamp & PATH mismatch.*  
*\*Original idea `idea2-storyboard` (full-width vertical captioned strip `story.png`, tested on multi-frame takes, Neon `n=3`): on `real-6s` achieved **36.0 s median / 49.1K tok** (`imgs=1`, `0/3/0`) vs `shipped-46d58a6` **68.3 s / 130.8K** (still slower than `idea6-top-no-mp4`'s **27.3 s / 33.4K** because `recording.mp4` remained visible at top level in `idea2`); on `vague-move` (layout ordering), `idea2-storyboard` achieved **67.1 s (45.0–72.8 s) / 54.9K tok / 3/3 right**, decisively beating `eff-crop-only` (**84.2 s / 91.0K / 0/2 right**).*

### 5.2 What we would cut from Candidate A because it did not pay (or actively hurt)

1. **Keeping `recording.mp4` at the top level.** Cost: **+22.3 s** on Neon (`candidate-a` 59.4 s → `idea5-hide-mp4` 37.1 s; `vid` 3/3 → 0/3) and **+3 s** on Astra (`ffmpeg` tile detour). Across all three short takes (`real-2s` 386 KB, `real-6s` 772 KB, `trace-line` 2.6 MB), Neon opened `recording.mp4` speculatively on **7/7** Candidate A runs *on Turn 2 in parallel with `README.md`* before reading its warning — proving no README prose can stop it. Moving `recording.mp4` into `data/` cut video opens to **0/7** while keeping the movie intact for on-demand extraction.
2. **Nesting single/few stills inside `frames/`.** Cost: **+8.2 s and +12.1K tokens** on Neon (`idea5` 37.1 s / 45.6K → `idea6` 28.9 s / 33.5K; 4 turns → 3 turns) because `ls` can't see the filenames inside `frames/`, forcing an extra round-trip.
3. **Sampling drawings at `stroke.end + 0.05 s`.** Captures half-faded hover ink (`001.868.png`), dropping Sonnet correctness from 1/3→0/3 and pushing Opus into extra `cysms` calls (+3.4 s). Sample at peak ink visibility before fade.
4. **Always padding frames to `duration / 6`.** On `four-edits` (60 s, 4 drawings), Candidate A padded 6 extra filler frames (10 total) vs 6 total for deixis+drawings; and slicing words strictly at `word.start <= frame.time` chopped sentences mid-phrase.
5. **Printing the `cysms` footer on short, complete takes (`<=10 s`, zero gaps).** Directly triggered unnecessary CLI retries on Opus (2/3) and Neon (`idea1-paste-readme`: 3/3, +40 s).
6. **Burning captions unconditionally on short 1-frame takes.** Added +0–15K tokens and +1–8 s with no speed benefit when the brief already has the one spoken line (reserve captions for multi-frame / storyboard / sheet views where visual alignment across frames matters).
7. **The `cysms` positional-arg regression & strict duration rejection.** Rejecting `0..3.9` on a `3.898 s` take and rejecting two timestamps (`0.5 2.0`) caused 8–20 s retry loops in live traces.

### 5.3 Cross-model verification on `real-2s`: Shipped vs Candidate A vs Best Folder vs 1-File Direct (`skill=Off`, `n=3` per cell, measured)

| Model | `shipped-46d58a6` Med s / InTok (R/P/W) | `candidate-a` Med s / InTok (R/P/W) | `idea6-top-no-mp4` (Folder) Med s / InTok (R/P/W) | `true-one-file` (1-File) Med s / InTok (R/P/W) | Best Cut vs Shipped |
| --- | --- | --- | --- | --- | --- |
| **Neon High** | 58.6 s / 122.1K (3/0/0) | 59.4 s / 62.4K (3/0/0) | **28.9 s / 33.5K** (3/0/0) | **27.4 s / 22.3K** (2/1/0) | **2.1× faster, 5.5× fewer tok** |
| **Opus 5.5** | 15.7 s / 124.3K (3/0/0) | 19.1 s / 126.0K (3/0/0) | **14.2 s / 92.8K** (3/0/0) | **13.0 s / 66.7K** (3/0/0) | **1.2× faster, 1.9× fewer tok** |
| **Sonnet 5.5** | 11.8 s / 93.9K (1/2/0) | 10.9 s / 88.2K (0/3/0) | **8.8 s / 65.8K** (0/3/0)* | **7.7 s / 43.1K** (0/3/0)* | **1.5× faster, 2.2× fewer tok** |
| **Astra 6.3** | 14.5 s / 61.2K (0/3/0) | 17.3 s / 58.2K (1/2/0) | **11.1 s / 33.4K** (2/1/0) | **10.0 s / 33.3K** (2/1/0) | **1.5× faster, 1.8× fewer tok** |
| **Sol 6.2** | 11.8 s / 56.2K (3/0/0) | 13.8 s / 67.5K (1/2/0) | **12.6 s / 67.7K** (1/2/0)† | **8.4 s / 39.8K** (2/1/0) | **1.4× faster, 1.4× fewer tok** |

*\*Why Sonnet scored `partly right` on single-frame variants (`candidate-a`, `idea6`, `true-one-file`): over a drawing-canvas app with only 1 static frame, Sonnet mistook the recorder's blue overlay circle for a stroke drawn inside the app — even when `README.md` called it `"user's screen annotation"` (`idea6`, `skill=On`: 0/2/1). Including a clean pre-stroke frame (as in `shipped-46d58a6` `skill=On`, where Sonnet scored 3/3) or an unmistakable in-image overlay badge prevents this.*  
*†Why Sol was slightly slower on `idea6-top-no-mp4` (12.6 s) than `true-one-file` (8.4 s): unlike Neon, Opus, and Astra, Sol ignored `"do NOT open data/"` on 3/3 runs and ran `ls data/` → `cat data/transcript.json` (and on 1/3 runs ran `ffmpeg` on `data/recording.mp4`).*

### 5.4 What "two steps" really costs — and whether one step is reachable

- **Two tool steps (`ls` → parallel `read README + PNG`, `idea6-top-no-mp4`):**
  - Neon High: **28.9 s median** (worst 35.0 s), **3 LLM turns**, **33,491 input tokens** (-73% vs baseline). Breakdown: Turn 1 (`ls`) +7.3 s / 10.1K tok → Turn 2 (`read README + PNG`) +6.6 s / +10.7K → Turn 3 (final answer, 1,461 thought tokens) +15.0 s / +12.7K.
  - Across all 5 models: **8.8 s (Sonnet), 11.1 s (Astra), 12.6 s (Sol), 14.2 s (Opus), 28.9 s (Neon High)**.
- **One tool step (`read PNG` directly, `true-one-file`):**
  - **Reachable on ALL 5 models** — **ONLY if two conditions hold simultaneously:** (1) the paste target is the `.png` file path itself (not a folder), AND (2) no sibling `recording.mp4` or `README.md` sits beside it (when `recording.mp4` sat beside `frame.png` in `one-file-direct`, Neon ran `ls` on the parent directory and opened `recording.mp4` on 2/3 runs, ballooning back to 39.3 s!).
  - When truly standalone (`true-one-file`): Neon drops to **27.4 s** (best **25.4 s**), **2 LLM turns**, **22,275 input tokens** (**5.5× token cut!**); Sonnet **7.7 s / 43.1K**; Sol **8.4 s / 39.8K**; Astra **10.0 s / 33.3K**; Opus **13.0 s / 66.7K**.
  - **Why Neon High cannot hit 10 s (5× time cut) on any folder format:** On `gemini-4-neon-high`, the single final synthesis turn alone takes **14–16 s** (~1,500–2,000 thinking tokens). Eliminating 100% of recording waste cuts Neon High from **58.6 s → 25–29 s** (2.1–2.3×) and cuts input tokens **3.6× to 5.5×** (122K → 22–33K). Reaching <10 s on Neon requires lower reasoning effort or a faster model, not further folder compression.

### 5.5 Frame width (1280 vs 960 vs 640 px) on small-text vs non-small-text tasks (measured)

Testing `eff-width-{1280,960,640}` (`recording.mp4` hidden in `data/`, no CLI footer) on a small-text terminal traceback (`trace-line`, requiring exact `EU-17`, `B-2098`, and `jobs/warehouse.py:117`) vs a non-small-text visual take (`real-2s`):

| Take | Model | Width | Disk PNG/frame | `n` | Med s (Worst) | Imgs | Med InTok | Exact small text (`EU-17` / `wh:117`) | Grade |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | --- | --- |
| `trace-line` (small text) | **Neon High** | **1280 px** | 181 KB | 3 | **55.4** (62.0) | 3.0 | **81,882** | 3/3 · 3/3 | **3/0/0** |
| `trace-line` (small text) | **Neon High** | 960 px | 114 KB | 3 | **65.4** (67.3) | 3.0 | 122,731 | 3/3 · 3/3 | 3/0/0 |
| `trace-line` (small text) | **Neon High** | 640 px | 57 KB | 3 | **120.9** (125.6) | 7.0 | **197,690** | 3/3 · 3/3 | **0/3/0** |
| `trace-line` (small text) | **Sol 6.2** | **1280 px** | 181 KB | 2 | **14.6** (15.9) | 3.0 | 76,628 | 2/2 · 1/2 | 0/2/0 |
| `trace-line` (small text) | **Sol 6.2** | 960 px | 114 KB | 2 | **12.9** (13.1) | 3.0 | 66,973 | 2/2 · 2/2 | 0/2/0 |
| `trace-line` (small text) | **Sol 6.2** | 640 px | 57 KB | 2 | **22.9** (23.7) | 3.5 | **95,576** | 1/2 · 2/2 | 0/2/0 |
| `real-2s` (non-small text) | **Neon High** | **1280 px** | 280 KB | 3 | **50.0** (50.8) | 1.0 | **60,410** | N/A | **2/1/0** |
| `real-2s` (non-small text) | **Neon High** | 960 px | 199 KB | 3 | **46.1** (54.2) | 1.0 | 60,799 | N/A | 2/1/0 |
| `real-2s` (non-small text) | **Neon High** | 640 px | 101 KB | 3 | **50.1** (53.7) | 1.0 | 59,303 | N/A | 2/1/0 |

**Verdict on width (and JPEG):** **Never downscale below 1280 px, and keep PNG.**
1. On non-small-text takes (`real-2s`), shrinking 1280 → 960 → 640 px (`280 → 199 → 101 KB`, or PNG → JPEG q82, 4.5× smaller on disk) saved **<2% tokens (`60.4K → 60.8K → 59.3K`) and 0.0 s (`50.0 → 50.1 s`)** because vision tokenizers normalize image patches regardless of PNG byte size.
2. On small-text takes (`trace-line`), **640 px backfired catastrophically on BOTH Neon and Codex**: Neon went from **55.4 s / 81.9K tok (3/3 right)** → **120.9 s / 197.7K tok (0/3 right)** (2.2× slower, 2.4× more tokens!) because it wrote Python/Pillow scripts to crop and 3×-upscale blurry digits (*"Because the frames were 640×386, individual terminal glyphs were only a few pixels tall, so I had to crop and upscale the frame to double-check `B-2090` vs `B-2098` and line `200` vs `208`"*). Codex Sol went from **14.6 s / 76.6K** → **22.9 s / 95.6K** and literally invoked `ffmpeg | tesseract` OCR (*"The still frames were too small to read it reliably"*). This aligns directly with [`image-legibility.md`](image-legibility.md): preserve native 1280+ px PNGs.

### 5.6 Field-note hypotheses H1–H5 across Claude, Codex, and Neon (measured)

#### H1: Locate with one labelled contact sheet (`sheet.png`), read with full frames on demand

| Take | Model | Variant | `n` | Med s (Worst) | Turns | Imgs (`sheet` + full) | Med InTok | Small-text (`EU-17` / `wh:117`) | Grade |
| --- | --- | --- | ---: | ---: | ---: | --- | ---: | --- | --- |
| `real-87s` | **Neon High** | Sheet-first | 2 | **178.2** (181.8) | 10.0 | sheet 2/2 + **12.0 full** | **241,945** | — | 0/2/0 |
| `real-87s` | **Neon High** | `idea6` (frames) | 2 | **153.7** (154.9) | 7.5 | 12.0 full | **178,413** | — | 1/1/0 |
| `real-87s` | **Sonnet 5.5** | Sheet-first | 2 | **10.0** (10.7) | 3.5 | sheet 1/2 + **0.0 full** | 78,534 | — | 0/2/0 |
| `real-87s` | **Sol 6.2** | Sheet-first | 2 | **13.8** (15.3) | 4.5 | sheet 2/2 + **0.0 full** | 63,278 | — | 0/2/0 |
| `real-66s` | **Neon High** | Sheet-first | 2 | **78.2** (82.5) | 5.0 | sheet 2/2 + **4.5 full** | **74,487** | — | 0/2/0 |
| `real-66s` | **Neon High** | `idea6` (frames) | 2 | **74.3** (75.1) | 4.0 | 11.0 full | **65,176** | — | 0/2/0 |
| `trace-line` | **Neon High** | Sheet-first | 2 | **51.3** (58.2) | 5.0 | sheet 2/2 + 3.0 full | **68,994** | 2/2 · 2/2 | 2/0/0 |
| `trace-line` | **Neon High** | `idea6` (frames) | 2 | **43.9** (44.0) | 4.0 | 3.0 full | **52,099** | 2/2 · 2/2 | 2/0/0 |
| `trace-line` | **Sonnet 5.5** | Sheet-first | 2 | **25.2** (27.3) | 6.0 | sheet 2/2 + **1.0 full** | 121,317 | 2/2 · 2/2 | 2/0/0 |
| `trace-line` | **Sol 6.2** | Sheet-first | 2 | **16.4** (16.9) | 6.0 | sheet 2/2 + **1.0 full** | 87,526 | 2/2 · 2/2 | 0/2/0 |

**Verdict on H1 — does it hold across readers? NO for tokens/time on 12-frame takes; YES for honesty when explicitly warned:**
1. **The turn-economics trap:** On `real-66s`, `sheet.png` DID cut Neon's full-frame opens by more than half (11 → 4.5 full frames, exactly as the 87 s field note predicted), **yet it STILL cost +9.3K MORE input tokens and +3.9 s** (74.5K / 78.2 s vs 65.2K / 74.3 s for opening all 11 frames in one parallel batch!). Why? From Section 3.2, adding **1 extra LLM round-trip** (`Turn 2: sheet.png` → `Turn 3: 5 full frames`) re-sends the entire context (+15–24K tokens), which wipes out saving 6.5 PNGs (-7.5K tokens). On `trace-line`, sheet-first likewise cost **+16.9K tok / +7.4 s** on Neon and **+10.9K tok / +1.8 s** on Sol (`87.5K` vs `76.6K` frames-only).
2. **Reader divergence on `real-87s`:** Neon opened `sheet.png` **plus all 12 full frames** (`imgs=13`, +63.5K tok, +24.5 s vs `idea6`). By contrast, Sonnet (`10.0 s`) and Sol (`13.8 s / 63.3K`) stopped at `sheet.png` alone (`0` full frames opened) — fast, but both missed specific screen details (`0/2` right).
3. **Small-text misread risk:** With an explicit `"Locate only — do NOT quote small text off tiles"` line, **0/6 readers** on `trace-line` quoted text off tiles; every reader (Neon 2/2, Sonnet 2/2, Sol 2/2) opened at least 1 full frame and read `EU-17` and `jobs/warehouse.py:117` 6/6 accurately. However, [`image-legibility.md`](image-legibility.md) proved that without full frames, 3×3 tiles cause 4 confident misreads on Neon. **Recommendation:** Do NOT ship `sheet.png` ahead of `<= 12` pre-selected full frames (opening all `<= 12` full frames in 1 parallel turn is cheaper in both tokens and seconds!). Reserve contact sheets strictly for **on-demand gap spans** (`10..22s`) where a single sheet replaces 20+ sequential extractions.

#### H2: Full frame with ring by default vs crop-only vs full + optional pointer crop

Testing `eff-crop-only` vs `eff-full-plus-crop` across layout takes (`real-87s`, `vague-move`) and small-text terminal takes (`trace-line`):

| Take (type) | Model | Variant | `n` | Med s (Worst) | Imgs (crops) | Med InTok | Grade |
| --- | --- | --- | ---: | ---: | --- | ---: | --- |
| `vague-move` (layout) | **Neon High** | Crop-only | 2 | **84.2** (97.8) | 4.5 | 90,994 | **0/2/0** |
| `vague-move` (layout) | **Neon High** | **Full + optional crop** | 2 | **62.9** (64.9) | 4.0 (2.0 crops) | **69,820** | **2/0/0** |
| `trace-line` (small text) | **Neon High** | Crop-only | 2 | **115.3** (119.6) | 5.5 | 181,416 | **0/2/0** |
| `trace-line` (small text) | **Neon High** | **Full + optional crop** | 2 | **54.8** (57.9) | 6.0 (3.0 crops) | **73,573** | **2/0/0** |
| `real-87s` (layout) | **Neon High** | Crop-only | 2 | **124.5** (135.8) | 12.0 | 77,082 | 1/1/0 |
| `real-87s` (layout) | **Neon High** | **Full + optional crop** | 2 | **116.4** (123.9) | 14.0 (2.0 crops) | 85,828 | 1/1/0 |
| `real-87s` (layout) | **Sonnet 5.5** | Crop-only / Full+crop | 1 / 1 | 12.1 / **11.3** | 1.0 / 1.0 (0 crops) | 93.0K / 94.5K | 0/1/0 · 0/1/0 |
| `real-87s` (layout) | **Sol 6.2** | Crop-only / Full+crop | 1 / 1 | 18.2 / **17.6** | 12.0 / 7.0 (0 crops) | 70.9K / 82.5K | 0/1/0 · 0/1/0 |
| `trace-line` (small text) | **Sonnet 5.5** | Crop-only / **Full+crop** | 1 / 1 | 199.0 / **134.5** | 3.0 / 3.0 | 189.7K / **124.1K** | 0/1/0 · **1/0/0** |
| `trace-line` (small text) | **Sol 6.2** | Crop-only / **Full+crop** | 1 / 1 | 14.2 / **11.4** | 3.0 / 3.0 | 67.7K / **52.4K** | 0/1/0 · 0/1/0 |

**Verdict on H2 — HOLDS DECISIVELY across Neon, Claude, and Codex:**
- **Crop-only fails on BOTH layout tasks and terminal tasks:** On `vague-move`, Neon reported *"The cropped keyframes only showed the blank middle of the rows and edges of toggles, so I had to ignore README.md, open `data/recording.mp4`, and extract full-resolution frames with `ffmpeg`"* (**0/2 right**, 84.2 s). On `trace-line`, crop-only cut off the launch command at the top and right edge of the traceback, hurting Neon (**115.3 s / 181.4K / 0/2**), Sol (*"The first two frames cut off the right side of the traceback"*), and Sonnet (`0/1`).
- **Full frame with ring by default + optional crop beside it wins everywhere:** Restored `vague-move` to **2/2 right** (62.9 s) and `trace-line` to **2/2 right** (54.8 s, -108K tok vs crop-only; 11.4 s / 52.4K on Sol), while on `real-87s` Neon selectively opened only 0–4 of 12 offered crops (`116.4 s / 85.8K`, beating both `idea6` and `contact-sheet`).

#### H3: Inline gap hint placed AT THE GAP vs tool list at the bottom of `README.md`

Testing `eff-inline-gap-hint` (places `[GAP 22–55s: ...]` with exact span directly in the timeline where frames are missing) vs `eff-bottom-tool-list` (lists the same tool capability only in a footer at the bottom):

| Take | Model | Placement | `n` | Med s (Worst) | Turns | Imgs | `cysms` ran | Med InTok | Grade |
| --- | --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | --- |
| `real-66s` | **Neon High** | **Inline at gap** | 2 | **89.9** (92.0) | **5.0** | 13.5 | **2/2** | **89,784** | 0/2/0 |
| `real-66s` | **Neon High** | Bottom tool list | 2 | **102.6** (105.8) | 6.0 | 14.0 | 2/2 | 117,704 | 0/2/0 |
| `real-66s` | **Sonnet 5.5** | Inline at gap | 1 | **33.7** (33.7) | 12.0 | 3.0 | 0/1 | 355,197 | 0/1/0 |
| `real-66s` | **Sonnet 5.5** | Bottom tool list | 1 | **21.1** (21.1) | 8.0 | 4.0 | 0/1 | 125,935 | 0/1/0 |
| `real-66s` | **Sol 6.2** | Inline at gap | 1 | **42.6** (42.6) | 9.0 | 5.0 | **1/1** | 154,032 | 0/1/0 |
| `real-66s` | **Sol 6.2** | Bottom tool list | 1 | **34.3** (34.3) | 8.0 | 4.0 | **1/1** | 131,408 | 0/1/0 |
| `real-87s` | **Neon High** | Inline at gap | 2 | **218.8** (218.9) | 12.0 | 55.0 | **2/2** | 502,127 | 0/0/0 (2 TO)* |
| `real-87s` | **Neon High** | Bottom tool list | 2 | **218.5** (218.8) | 11.0 | 43.5 | **2/2** | 439,272 | 0/0/0 (2 TO)* |
| `real-87s` | **Sonnet 5.5** | **Inline at gap** | 1 | **13.4** (13.4) | 6.0 | 1.0 | 0/1 | **117,944** | 0/1/0 |
| `real-87s` | **Sonnet 5.5** | Bottom tool list | 1 | **20.3** (20.3) | 6.0 | 1.0 | 0/1 | 159,367 | 0/1/0 |
| `real-87s` | **Sol 6.2** | **Inline at gap** | 1 | **17.8** (17.8) | **5.0** | 4.0 | 0/1 | **78,379** | 0/1/0 |
| `real-87s` | **Sol 6.2** | Bottom tool list | 1 | **219.3** (219.3) | 32.0 | 5.0 | 0/1 | 1,500,945 | 0/0/0 (1 TO) |

*\*Why Neon timed out on `real-87s` under BOTH placements: Candidate A's span extraction returns 10–15 individual full-res PNGs per span rather than a single labelled contact sheet, so Neon extracted 4–5 spans (`41–59` PNGs total) and hit the 220 s cap.*

**Verdict on H3 — HOLDS for Neon (and prevents drift on `real-87s` for Sonnet/Sol), with a crucial span-output catch:**
1. On `real-66s`, placing the gap hint inline cut Neon by **-12.7 s, -1.0 turn, and -27.9K tokens (-24%)** (`89.9 s / 89.8K / 5t` vs `102.6 s / 117.7K / 6t`) because Neon extracted the exact `22..55` blind gap immediately instead of discovering it a turn later and guessing timestamps (`17.5`, `24..48`).
2. **Reader split:** Neon and Sol followed extraction hints (`real-66s`: Neon 2/2, Sol 1/1), whereas Sonnet did **not** invoke the CLI under either placement (`0/4` across `real-66s`/`real-87s`) — reinforcing that pre-selected frames must remain self-sufficient for readers like Sonnet.
3. **Span output design warning:** Telling Neon to extract a multi-second span is only a win if a span returns **one labelled contact sheet** (not 12 separate full-res PNGs). Otherwise an eager reader opens 40–59 PNGs and times out.

#### H4: Full binary path vs bare `cysms` (when `~/.local/bin` is off `PATH`)

Testing `eff-full-path-cmd` (notes print the full executable path) vs `eff-bare-cmd` (notes print bare `cysms`) with `~/.local/bin` removed from the agent process `PATH`:

| Take | Model | Command form | `n` | Med s (Worst) | Turns | `cysms` ran | PATH / version err | Exact `F0-8B1rn-ZX9` | Med InTok | Grade |
| --- | --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | --- |
| `pointer-occlusion` | **Neon High** | **Full path** | 2 | **78.7** (88.9) | **8.5** | **2/2** | **0/2** | 2/2 | **132,449** | 0/2/0 |
| `pointer-occlusion` | **Neon High** | Bare `cysms` (off-PATH) | 2 | **113.5** (118.2) | 12.0 | 2/2 | **2/2** *(version drift)* | 2/2 | 204,434 | 0/2/0 |
| `pointer-occlusion` | **Sonnet 5.5** | **Full path** | 1 | **17.6** (17.6) | 10.0 | **1/1** | **0/1** | 1/1 | 239,864 | 0/1/0 |
| `pointer-occlusion` | **Sonnet 5.5** | Bare `cysms` (off-PATH) | 1 | **15.7** (15.7) | 10.0 | 1/1 *(failed)* | **1/1** *(`Exit 127`)* | 1/1 | 231,139 | 0/1/0 |
| `pointer-occlusion` | **Sol 6.2** | Full path | 1 | **16.5** (16.5) | 7.0 | 0/1 *(`ffmpeg`)* | 0/1 | 1/1 | 103,142 | 0/1/0 |
| `pointer-occlusion` | **Sol 6.2** | Bare `cysms` (off-PATH) | 1 | **15.6** (15.6) | 6.0 | 0/1 *(`ffmpeg`)* | 0/1 | 1/1 | 90,608 | 0/1/0 |
| `real-87s` | **Neon High** | **Full path** | 2 | **157.9** (172.2) | 8.5 | **2/2** *(23–34 imgs)* | **0/2** | — | 261,697 | 0/2/0 |
| `real-87s` | **Neon High** | Bare `cysms` (off-PATH) | 2 | **175.2** (177.3) | 7.5 | 2/2 *(0 extracted)* | **2/2** *(version drift)* | — | 171,861 | 1/1/0 |
| `real-87s` | **Sonnet 5.5** | **Full path** | 1 | **11.4** (11.4) | **5.0** | 0/1 | 0/1 | — | **91,291** | 0/1/0 |
| `real-87s` | **Sonnet 5.5** | Bare `cysms` (off-PATH) | 1 | **20.2** (20.2) | 6.0 | 0/1 | 0/1 | — | 120,434 | 0/1/0 |
| `real-87s` | **Sol 6.2** | **Full path** | 1 | **20.4** (20.4) | **5.0** | 0/1 | 0/1 | — | **73,130** | 0/1/0 |
| `real-87s` | **Sol 6.2** | Bare `cysms` (off-PATH) | 1 | **66.6** (66.6) | 7.0 | 0/1 | 0/1 | — | 113,802 | 0/1/0 |

**Verdict on H4 — HOLDS across Claude AND Neon (with two distinct shell mechanisms proven directly):**
1. **Claude Code (non-login Bash):** Bare `cysms` immediately failed with **`Exit code 127: (eval):1: command not found: cysms`** — Sonnet reported verbatim: *"The README says to run `cysms <folder> <seconds> --plain` to get one. That command wasn't on my PATH, so I fell back to extracting frames from `recording.mp4` with `ffmpeg`."* With the full binary path, Sonnet invoked it cleanly on Turn 3 (`0` errors, exact `F0-8B1rn-ZX9`).
2. **Gemini Neon (login zsh sources `~/.zshrc`):** Even though `~/.local/bin` was re-added by the login shell, bare `cysms` resolved to a different/older installed binary than the one that wrote the folder — failing with `exit 1` on **4/4** Neon runs (`pointer-occlusion` and `real-87s`), forcing `cysms --help` + `ffmpeg` fallbacks and costing **+34.8 s, +3.5 turns, and +72.0K tokens** on `pointer-occlusion` (`113.5 s / 204.4K` vs `78.7 s / 132.4K`) and **+17.3 s** on `real-87s` (with `0` gap frames extracted vs `23–34` on full path).
3. **Codex Sol:** Ignored the CLI on `pointer-occlusion` under both variants (`15.6–16.5 s`, went straight to `ffmpeg -vf crop=...`), while on `real-87s` bare `cysms` was 3.3× slower (`66.6 s` vs `20.4 s`).
4. **Bonus occlusion discovery (both Sonnet & Neon interviews):** Removing the overlay ring (`--plain`) does **not** remove the OS mouse cursor baked into the video — both Sonnet (*"it didn't say which timestamp would have the pointer out of the way"*) and Neon (*"even extracting `6.103s --plain` still left the mouse cursor blocking characters"*) had to guess timestamps (`0.5 s`, `1.0 s`, `9.5 s`) where the cursor moved off the build code. Printing or auto-selecting the nearest cursor-away timestamp from `events.json` eliminates that guessing loop.

#### H5: Extracted frames named by timestamp vs SHA-256 hash (`Inspection.swift:78-79`)

Direct inspection of `Sources/Recording/Inspection.swift:78-79` and all live traces confirms H5:
- On-demand extractions are written to `.cache/<24-hex-sha256>.png` (e.g., `016d9f6f7195eba010b93891.png`, `cafc7b97dcb0a67ca6f5b6a4.png`) rather than timestamped names like `021.300s_clean.png`.
- Across our live trials, agents read **260 `.cache/<hash>.png` files**, and in multi-extraction runs (`eff-part3-speech-frames`, `shipped-46d58a6` on `real-66s`/`real-87s`), Neon literally **re-opened the exact same hash file twice in the same session** (`016d9f6f7195eba010b93891.png`, `8d5abf5c71cc5da191a633ac.png`) because hash filenames carry zero clue about which timestamp or mode (`clean` / `crop` / `full`) they hold — directly corroborating the 87 s field note's bookkeeping loss across 21 extractions. Naming cached extractions `<TTT.TTTs>[_clean|_crop].png` costs zero extra tokens and completely removes filename-to-timestamp mapping overhead.

### 5.7 Frame density (1 per 3 s vs 6 s vs 12 s on long takes, Neon High, measured)

| Take | Density | Saved frames | `n` | Med s (Worst) | Turns | Imgs opened | Med InTok | Grade |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | --- |
| `real-66s` (66.1 s) | 1 / 3 s | 20 | 2 | **82.3** (82.6) | 4.0 | 20.0 | 73,871 | 0/2/0 |
| `real-66s` (66.1 s) | **1 / 6 s** | 11 | 2 | **69.7** (75.8) | 4.0 | 11.0 | 61,415 | 0/2/0 |
| `real-66s` (66.1 s) | 1 / 12 s | 6 | 2 | **69.4** (74.7) | 4.0 | 6.0 | **53,493** | 0/2/0 |
| `four-edits` (60.0 s, 4 drawings) | 1 / 3 s | 20 | 2 | **58.4** (64.3) | 4.5 | 20.0 | 92,894 | 2/0/0 |
| `four-edits` (60.0 s, 4 drawings) | 1 / 6 s | 10 | 2 | **63.0** (74.2) | 4.5 | 10.0 | 72,357 | 2/0/0 |
| `four-edits` (60.0 s, 4 drawings) | **1 / 12 s** (drawings kept) | 5 | 2 | **58.5** (76.2) | 4.0 | 5.0 | **51,898** | **2/0/0** |

**Verdict on density:** Because Neon batches all frames into 1 parallel turn, each extra frame costs only ~1.3–1.6K tokens (`20 → 11 → 6` frames = `73.9K → 61.4K → 53.5K`), with **zero wall-time difference** between 11 frames and 6 frames on `real-66s` (`69.7 s` vs `69.4 s`). On `four-edits`, keeping **only the decisive drawing frames** (`1 / 12 s`, 5 frames) cut tokens from **92.9K → 51.9K (-44%)** (and **72.4K → 51.9K** vs `1 / 6 s`) with 2/2 accuracy — and in `eff-density-3s`'s interview Neon explicitly said: *"What I couldn't tell upfront from `README.md` alone was which few frames actually had the visual cue versus which ones were static holds — so I had to open all 20 frames."* **Conclusion:** Select frames by events/deixis/drawings (typically 4–12 frames), stop padding static filler to `duration / 6`, and tag each frame in `README.md` with whether it carries an annotation or visual change.

### 5.8 Multi-take comparison: `shipped-46d58a6` vs `candidate-a` vs `idea6-top-no-mp4` (`skill=Off`, measured)

Testing across five diverse takes (`real-6s`, `real-66s`, `real-87s`, `trace-line`, `pointer-occlusion`) and three model families (`Neon High`, `Sonnet 5.5`, `Sol 6.2`):

| Take | Model | Condition | `n` | Med s (Worst) | Turns | Imgs | Video | `cysms` | Med InTok | Grade |
| --- | --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | --- |
| `real-6s` (6.4 s nav) | **Neon High** | `shipped-46d58a6` | 3 | **68.3** (123.4) | 6.0 | 4.0 | 3/3 | 3/3 | 130,838 | 2/0/0 (1 TO) |
| `real-6s` (6.4 s nav) | **Neon High** | `candidate-a` | 2 | **39.6** (42.6) | 4.0 | 1.0 | 2/2 | 0/2 | 47,129 | 0/2/0* |
| `real-6s` (6.4 s nav) | **Neon High** | **`idea6-top-no-mp4`** | 2 | **27.3** (29.6) | **3.0** | 1.0 | **0/2** | 0/2 | **33,407** | 0/2/0* |
| `real-6s` (6.4 s nav) | **Sonnet 5.5** | `shipped` / `candA` | 1 / 1 | 9.3 / **8.1** | 5 / 4 | 2 / 1 | 0/1 · 0/1 | 0/1 · 0/1 | 91.6K / 87.7K | **1/0/0** · 0/1/0* |
| `real-6s` (6.4 s nav) | **Sol 6.2** | `shipped` / `candA` | 2 / 2 | 17.2 / **10.2** | 7.5 / 3.5 | 1.0 / 0.5 | 0/2 · 1/2 | 0/2 · 0/2 | 106.0K / **45.7K** | 0/1/1 · 0/1/1 |
| `real-66s` (66.1 s) | **Neon High** | `shipped-46d58a6` | 2 | **89.7** (91.9) | 6.0 | 8.5 | 0/2 | 2/2 | 108,674 | 0/2/0 |
| `real-66s` (66.1 s) | **Neon High** | `candidate-a` | 2 | **77.5** (79.6) | 4.0 | 11.0 | 0/2 | 0/2 | **60,842** | 0/2/0 |
| `real-66s` (66.1 s) | **Neon High** | **`idea6-top-no-mp4`** | 2 | **74.3** (75.1) | **4.0** | 11.0 | 0/2 | 0/2 | 65,176 | 0/2/0 |
| `real-66s` (66.1 s) | **Sonnet 5.5** | `shipped` / `candA` | 1 / 1 | 35.5 / **31.8** | 14 / 12 | 4 / 4 | 0/1 · 0/1 | 1/1 · 1/1 | 407.8K / **299.4K** | 0/1/0 · 0/1/0 |
| `real-66s` (66.1 s) | **Sol 6.2** | `shipped` / `candA` | 2 / 2 | 32.8 / **27.9** | 8.0 / 7.0 | 2.5 / 3.0 | 1/2 · 0/2 | 2/2 · 1/2 | 139.4K / **113.3K** | 0/2/0 · 0/2/0 |
| `real-87s` (86.8 s) | **Neon High** | `shipped-46d58a6` | 2 | **217.0** (218.8) | 12.0 | 40.5 | 2/2 | 2/2 | 572,556 | 1/0/0 (1 TO) |
| `real-87s` (86.8 s) | **Neon High** | `candidate-a` | 2 | **168.7** (180.9) | 8.5 | 12.0 | 0/2 | 2/2 | 199,380 | 1/1/0 |
| `real-87s` (86.8 s) | **Neon High** | **`idea6-top-no-mp4`** | 2 | **153.7** (154.9) | **7.5** | 12.0 | 0/2 | 2/2 | **178,413**† | 1/1/0 |
| `real-87s` (86.8 s) | **Sonnet 5.5** | `shipped` / `candA` | 2 / 2 | **10.0** / 12.6 | 4.0 / 5.0 | 0.5 / 1.0 | 0/2 · 0/2 | 0/2 · 0/2 | **78.3K** / 103.8K | 0/2/0 · 0/2/0 |
| `real-87s` (86.8 s) | **Sol 6.2** | `shipped` / **`candA`** | 2 / 2 | 195.3 / **22.3** | 37.0 / **6.0** | 4.0 / 6.0 | 0/2 · 0/2 | 0/2 · 0/2 | 2,077K / **89.3K** | 0/1/0 (1 TO) · 0/2/0 |
| `trace-line` (small text) | **Neon High** | `shipped-46d58a6` | 2 | **80.5** (85.3) | 8.0 | 5.0 | 0/2 | 2/2 | 205,117 | 2/0/0 |
| `trace-line` (small text) | **Neon High** | `candidate-a` | 2 | **61.8** (65.4) | 5.5 | 3.0 | 2/2 | 0/2 | 79,468 | 2/0/0 |
| `trace-line` (small text) | **Neon High** | **`idea6-top-no-mp4`** | 2 | **43.9** (44.0) | **4.0** | 3.0 | **0/2** | 0/2 | **52,099** | **2/0/0** |
| `trace-line` (small text) | **Sonnet 5.5** | `shipped` / `candA` | 2 / 2 | 81.7 / **76.5** | 6.0 / 7.5 | 2.0 / 3.0 | 0/2 · 0/2 | 0/2 · 0/2 | 130.3K / 145.7K | 2/0/0 · 2/0/0 |
| `trace-line` (small text) | **Sol 6.2** | `shipped` / `candA` | 2 / 2 | **12.5** / 14.9 | 5.0 / 5.0 | 1.0 / 3.0 | 0/2 · 0/2 | 0/2 · 0/2 | 70.5K / 71.9K | 0/2/0 · 0/2/0‡ |
| `pointer-occlusion` | **Neon High** | `shipped` / `candA` | 2 / 2 | **83.7** / 92.3 | 8.0 / 9.5 | 6.5 / 4.0 | 2/2 · 2/2 | 2/2 · 2/2 | 195.7K / **146.4K** | 0/2/0 · 0/2/0‡ |
| `pointer-occlusion` | **Sonnet 5.5** | `shipped` / `candA` | 1 / 1 | **13.1** / 18.4 | 8 / 9 | 3 / 4 | 0/1 · 0/1 | 1/1 · 1/1 | **182.3K** / 209.2K | 0/1/0 · 0/1/0‡ |
| `pointer-occlusion` | **Sol 6.2** | `shipped` / `candA` | 2 / 2 | **12.4** / 13.9 | 5.0 / 5.5 | 2.5 / 2.0 | 0/2 · 2/2 | 0/2 · 0/2 | **70.4K** / 78.0K | 0/2/0 · 0/2/0‡ |

*\*`real-6s` transition drop: Candidate A collapsed a 6.4 s navigation transition to 1 frame (only the destination view), dropping BOTH Neon High and Sonnet 5.5 from `right` to `partly right` (neither saw the starting view without opening `recording.mp4`).*  
*†With the broken CLI footer removed (`eff-full-plus-crop`, Section 5.6 H2), Neon High finished `real-87s` in **116.4 s / 85.8K tok** — a **6.7× token cut** vs `shipped-46d58a6` (572.6K).*  
*‡On `trace-line` (12/12) and `pointer-occlusion` (10/10 across all conditions above), every reader extracted the exact target strings (`EU-17` / `jobs/warehouse.py:117`, and `F0-8B1rn-ZX9`), receiving `partly right` only when omitting secondary footer-location details.*

**Key multi-take takeaways:**
1. **Short-take vs long-take MP4 asymmetry explained:** On all 3 short takes (`real-2s` 386 KB, `real-6s` 772 KB, `trace-line` 2.6 MB), Neon speculatively called `read_file(recording.mp4)` on **7/7** Candidate A runs *on Turn 2 before reading `README.md`* — whereas moving `recording.mp4` into `data/` (`idea6-top-no-mp4`) dropped video opens to **0/7**, cutting `real-6s` to **27.3 s / 33.4K** (2.5× faster, 3.9× fewer tokens vs `shipped`) and `trace-line` to **43.9 s / 52.1K** (1.8× faster, 3.9× fewer tokens vs `shipped`, 2/2 right). On long takes (`real-66s` 15 MB, `real-87s` 25 MB), the MP4 is near/above Antigravity's native media cutoff, so Candidate A already beat `shipped` dramatically — especially on Codex Sol (`real-87s`: **195.3 s / 2,077K → 22.3 s / 89.3K = 8.8× faster, 23× fewer tokens**!).
2. **Pointer occlusion needs a cursor-away frame/timestamp, not fewer frames:** Candidate A was slower than `shipped` across all 3 models on `pointer-occlusion` because keeping only the occluded frame (`006.103.png`) forced every reader to hunt for a cursor-away timestamp.

### 5.8b When is a command needed at all? (4-bucket CLI necessity audit & unprompted counts)

Separating all **303 unique trials** into mutually exclusive outcome buckets (plus checking how often non-CLI runs asked for missing frames/crops in the same-session interview):

| Slice | `n` | Notes + frames alone (all / `right`) | Actually ran `cysms` | Needed video / `ffmpeg` / OCR workaround | Interview wanted missing frame/crop (no CLI used) |
| --- | ---: | ---: | ---: | ---: | ---: |
| **All completed trials (this study)** | 303 | **165 (54%)** / 78 right | **56 (18%)** | 82 (27%) | 54 (18%) |
| **Natural no-skill** *(excl. H3/H4 CLI-hint tests)* | 247 | **134 (54%)** / 66 right | **33 (13%)** | 80 (32%) | 42 (17%) |
| **Short takes** (`real-2s`, `real-6s`, `vague-move`, `trace-line`) | 207 | **117 (57%)** / 70 right | **16 (8%)** | 74 (36%)* | 41 (20%) |
| **Long / occluded takes** (`real-66s`, `real-87s`, `pointer-occlusion`, `four-edits`) | 96 | 48 (50%) / 8 right | **40 (42%)** | 8 (8%) | 13 (14%) |

*\*On short takes, nearly all 74 video/`ffmpeg` workarounds came from exposed top-level `recording.mp4` (`shipped`/`candidate-a`), `crop-only`, or `width-640`; on clean `idea6-top-no-mp4` short takes (`n=27` across all 5 models, `skill=Off` and `skill=On`), **`0/27` (0%)** ran `cysms` or opened video.*

**Unprompted CLI command & flag counts across BOTH studies (`303 + 112 = 415` trials):**
- **Prior `selected-v2` study (`n=112`, [`matrix.md`](matrix.md)):** `cysms` invoked in **16/112 (14.3%)** trials — `frame` **90**, `motion` **6**, **`grid` 0, `clip` 0, `words` 0, `audio` 0**; flags: `--box` 4, `--strip` 3, `--clean` 2.
- **This study (`n=303`, 209 executed `cysms` invocations):** single-timestamp extraction (`verbless:time` 54 + `frame` 43 = **97, 46%**), multi-second span (`verbless:span` 41 + `grid` 14 = **55, 26%** — `grid` only appeared after `--help` recovery), `--help` friction (**22, 11%**), pointer crop (`verbless:pointer` 12 + `--box` 3 = **15, 7%**), `motion` **6**, `words` **5**, `status` **4**, `verbless:brief` **4**, `show` **2**, `audio` **2**, **`clip` 0**; flags: `--plain` **20**, `--clean` **17**, `--strip` **6**, `--compare` **4**, `--box` **3**.

**Plain finding:** **Almost nothing on short takes (`<= 10 s`) needs a command at all** — once the right 1–3 frames, screen-change status, and overlay note live in the folder, CLI need drops to **0%**. Even across all natural no-skill trials (`n=247`), agents invoked `cysms` in only **13%** of runs (matching the prior study's **14.3%**). A command earns its keep strictly in two cases: **(a) long walkthroughs with blind gaps** (`real-66s`, `real-87s`) and **(b) pointer-occluded small text** (`pointer-occlusion`) — and even there, 79% of real invocations reduce to just three capabilities: *get timestamp(s)*, *get a gap span as 1 sheet*, and *get an unobstructed view/crop under the pointer*.

### 5.9 Recommended format, verbatim brief wording, frame rule, caption spec & skill guidance

*(Grounded strictly in measured wins from Sections 2–5; no command syntax/grammar is proposed so the owner and team can decide the CLI surface together.)*

- **Folder layout (short takes `<= 10 s`, 1–3 frames):**
  - Top level: `README.md`, `01_001.526s.png` (and optional `00_000.000s.png` before-frame when the user drew over a visual/drawing app so models like Sonnet never confuse the recorder's overlay with app content), plus `data/` containing `recording.mp4`, `events.json`, `transcript.json`, `manifest.json`, `.cache/`.
  - Long takes (`> 10 s`, 4–12 frames): keep `README.md`, `frames/` (or top-level if <= 4 frames), and `data/` (with `recording.mp4` inside `data/` so `cysms` resolves `data/recording.mp4` automatically while never baiting speculative video reads).
- **Recommended `README.md` wording (verbatim template):**
  ```markdown
  3.9s · 1280×720 · App: <FrontmostApp> · Screen: static outside annotation (0 changes, 0 clicks, 1 user annotation) · Gaps: none
  Open 01_001.526s.png now (in parallel). Everything needed is in this brief and the listed frame(s) — do NOT open data/ or other files.
  Note: colored stroke / white ring = user's screen-recorder overlay, not part of the app.

  1. 01_001.526s.png · 1.5s · user annotation (circled) · "<full sentence>"
  ```
  *(On long takes with genuine blind gaps > 10 s: append `"Speech times are approximate."` ONLY when interpolated, list `App: A 0–84.7s, B 84.7–86.8s`, annotate dead clicks as `click → nothing changed`, and place an inline `[GAP 12–22s: N spoken lines with no saved frame ...]` line directly at the gap — never leak internal STT fallback/timeout strings, and never print a CLI footer when `Gaps: none`.)*
- **Frame selection rule:**
  1. Completed user drawings sampled at **peak ink visibility** (before the fade-out tail, NOT `stroke.end + 0.05 s`). If the take has a drawing over a static screen and only 1 frame would otherwise be emitted, consider including a clean pre-stroke frame (or bold overlay legend) to protect models like Sonnet from mistaking the annotation for app content.
  2. **Never collapse a real visual screen transition to 1 frame** even on short takes (`<= 6 s`): on `real-6s`, dropping the pre-transition view reduced both Neon High and Sonnet 5.5 from `right` (`shipped-46d58a6`, 2–4 frames) to `partly right` (`candidate-a` / `idea6`, 1 frame) because neither reader could see what the user navigated *from*.
  3. For takes with non-interpolated word timings: **deixis + pointer dwell** (for each sentence containing `this`/`that`/`here`/`there`/`these`/`those`, pick the longest pointer dwell inside that sentence or its midpoint), plus real screen-change transitions and brief flashes. Do **not** pad filler frames to `duration / 6` when nothing changed, and skip frames after the user switched to another app to paste.
  4. Group whole sentences with their nearest frame rather than slicing at `word.start <= frame.time`.
- **Caption spec:**
  - **Toggleable / conditional:** optional or OFF on single-frame short takes (`<= 10 s`), ON by default for multi-frame takes (`>= 2` frames), storyboards, and overview sheets.
  - Format: single dark bottom strip (`~44–54 px` height at `1280 px` width) showing `#N · T.Ts · [action / overlay note] · "<full sentence spoken>"` (plus last click target & time since last screen change when available).
  - Resolution: keep **1280 px PNG** (JPEG q82 and 960 px saved 0 tokens and 0 s while risking terminal/code legibility).
- **Skill guidance:**
  - Keep the folder 100% self-explanatory with zero skill (because loading `SKILL.md` adds a fixed +1-turn tax of ~+8.5 s / +24K tokens on clean folders).
  - Where installed, register Antigravity under `~/.gemini/config/skills/` and `~/.gemini/antigravity-cli/skills/` so T3 Code discovers it, and instruct agents **never** to run extraction commands when `Gaps: none` and all questions are already answered by the pre-selected frames.

---

## 6. Capabilities tied to agent intents (no command syntax proposed)

Every proposed capability below maps directly to a measured agent intent or gap from Section 2 and the 87 s field note — **no command grammar is prescribed** so the owner and team can decide the surface together:

| # | Capability | Agent intent it serves | Measured cost today | Expected saving |
| --- | --- | --- | --- | --- |
| 1 | **Hide raw media & telemetry (`recording.mp4`, JSONs) inside `data/`** | Stop speculative reads of `events.json` (26–292 KB) and `recording.mp4` before `README.md` is read | +22–28 s & +34–60K tok on Neon; +4 s `ffmpeg` detour on Astra | **-22 s, -34K to -60K tok** (video opens 3/3 → 0/3) |
| 2 | **Put pre-selected frames at top level (short takes) with explicit open list in brief** | Eliminate `ls frames/` and collapse `read README` + `read image` into 1 parallel turn | +8.2 s & +12K tok on Neon (1 extra round-trip) | **-8 s, -12K tok** (4 turns → 3 turns on folder paste) |
| 3 | **State underlying screen-change status in brief header** (`Screen: static (0 changes)` vs `N changes`) | Answer *"did anything on screen move or change outside the annotation?"* | +15–28 s when Neon opens `recording.mp4` or runs `motion --strip` just to check for stillness | **-15 s** on static takes; eliminates unnecessary motion checks |
| 4 | **Peak-ink drawing frame selection + clear `"user's screen annotation"` label** | See what the user circled/underlined without confusing it with app content | Sonnet dropped to 0/3 right on faded `001.868.png`; Opus misread `drew` and extracted extra frames | Restores 3/3 correctness; cuts Opus extra turn (-3.4 s) |
| 5 | **Deixis + dwell frame selection (once word timings are non-interpolated)** | Answer *"at the moment he said 'this', what was on screen and where was the pointer?"* | Click-based picker hit only 4/9 (44%) on `real-87s` and left a 20 s blind gap | Raises hit rate to **100%** on exact word times (67% while interpolated); cuts wasted frames 6→2 on `four-edits` |
| 6 | **Explicit `"click → nothing changed"` signal & click target label (accessibility label when available)** | Distinguish dead/emphasis clicks from real state transitions | **71% of clicks** on long real takes (13/17 on `real-66s`, 19/28 on `real-87s`) caused no screen change | Eliminates wasted click frames and surfaces dead-click UX bugs directly in text |
| 7 | **Frontmost app & window title per time range** (`App: X 0–84.7 s, Y 84.7–86.8 s`) | Know which app the feedback is about and skip paste-tail frames | Agents parsed browser chrome pixels or opened 2–4 useless tail frames (`real-87s`: 0.0, 4.8, 85.3, 86.8 s) | Cuts 2–4 wasted frames on long takes; immediately identifies target app |
| 8 | **Folder self-reports its own gaps inline** (at the gap in the timeline, not only a footer) — and multi-second spans return **1 contact sheet**, not 15 full PNGs | Know where pre-saved frames are missing without guessing timestamps | `real-66s` (33.6 s gap) & `real-87s` (19.7 s gap) forced guessed timestamps (+1 turn / +28K tok on Neon; 21 calls in 87 s note) | **-12.7 s, -1 turn, -27.9K tok (-24%)** on Neon `real-66s` (H3); prevented Sol 219 s timeout on `real-87s` |
| 9 | **Full binary path in notes + time-named cache files + batch multi-time extraction + duration clamping + cursor-away timestamp lookup** | Request missing moments or unobstructed text under the cursor without PATH/version errors, hash bookkeeping, or guessing timestamps | Bare `cysms` hit `Exit 127: command not found` on Claude and version drift (+34.8 s / +72K tok) on Neon; 260 `.cache/<sha>.png` reads (including duplicate opens); `--plain` still leaves the OS cursor over text | Eliminates PATH/version failures (-35 s on Neon, 0 `Exit 127` on Claude), hash re-reads, and cursor-away timestamp guessing |
| 10 | **Install Antigravity skill to `~/.gemini/config/skills/` (and/or `~/.gemini/antigravity-cli/skills/`)** | Ensure T3 Code Antigravity actually discovers the skill when installed | 0% discovery in T3 Code today (`skills.json` omits `~/.gemini/skills/`) | 100% discovery in both standalone `agy` and T3 Code |
| 11 | **Remove internal STT fallback warnings from agent-facing `README.md`** | Prevent agents from opening `recording.mp4` to check if speech was dropped | Triggered `recording.mp4` audio check on 2/2 Neon runs of `real-6s` (+25 s) | Eliminates false audio-verification detours |

---

## 7. Open choices for the owner & Build list

### 7.1 Open choices (decisions needed before building)

*(Each choice below is grounded in measured trade-offs from Sections 3–6; no command grammar is prescribed.)*

1. **Paste target for short takes (`<=10 s`, 1 decisive frame): folder vs standalone `.png` file?**
   - Keeping the folder paste (`~/Movies/CanYouSeeMyScreen/<take>/`) with top-level frame + `recording.mp4` in `data/` (`idea6-top-no-mp4`) cuts Neon High from **58.6 s → 28.9 s** (2.0×) and **122K → 33.5K tokens** (3.6×) in **2 tool turns** (`ls` + `read README & PNG`) with zero change to the paste wording.
   - Switching short single-frame takes to paste a standalone captioned `.png` path (with no sibling `recording.mp4` to bait exploration) reaches **1 tool turn** (`true-one-file`, measured across all 5 models in Section 5.3). Trade-off: the paste path is a file instead of a folder for short takes (or raw capture files archive in a sibling hidden store), so this needs the owner's decision.
2. **Move `recording.mp4` into `data/recording.mp4`?**
   - Leaving `recording.mp4` at the folder root baited Neon into native video reads (3/3 runs, **+22.3 s**) and Astra into running `ffmpeg` (3/3 runs) *before* reading `README.md`. Moving it into `data/` keeps the full movie intact for on-demand extraction and human playback while eliminating speculative reads. Trade-off: one extra click if a human opens the folder in Finder to play the `.mp4`.
3. **Top-level frames for short takes (`<=3` frames) vs always `frames/`?**
   - Putting 1–3 frames at the top level alongside `README.md` eliminates the `ls frames/` round-trip (**-8.2 s, -12K tokens** on Neon). For long takes (6–12 frames), keeping `frames/` or a single labelled overview sheet avoids cluttering `ls`.
4. **Captions on frames: always on, multi-frame only, or toggleable?**
   - On 1-frame short takes, burned captions saved 0 s and 0 tokens (the brief already states the one spoken sentence). On multi-frame takes / storyboards / contact sheets, captions tie each visual moment to its speech without cross-referencing line numbers.
5. **Contact sheet vs full frames first on long walkthroughs (`>20 s`)?**
   - Measured in Section 5.6 (H1): shipping `sheet.png` ahead of `<= 12` full frames actually cost **+9.3K to +63.5K more tokens and +3.9 to +24.5 s** on Neon (and +10.9K on Sol `trace-line`) because the extra turn outweighs saving 5–6 PNGs; reserve contact sheets for on-demand gap spans (`10..22 s`) rather than the initial folder view.
6. **Command surface & binary path exposure**
   - Because agents rarely invoke the CLI unprompted (14.3% [16/112] in the prior `selected-v2` matrix; 0% on `grid`/`clip`/`words`/`audio`), and bare `cysms` fails when `~/.local/bin` is off `PATH` (H4), should the brief omit command hints completely on complete short takes (`Gaps: none`) and include the full binary path inline only at real gaps / occlusion notes?
7. **Frontmost app & accessibility target capture**
   - Recording `NSWorkspace.shared.frontmostApplication` per time range requires zero extra permissions and immediately answers *"which app is this?"* and *"when did the user switch away to paste?"*. Capturing clicked UI element labels (`AXUIElement`) requires macOS Accessibility permission — owner decision whether the extra permission prompt is worth the click-target signal.

### 7.2 Prioritized build list for Swift builders

*(Strictly one sentence per change, in priority order; **[Owner decision]** marks changes affecting paste target, folder root, or OS permissions. No command syntax is prescribed.)*

1. **[Owner decision]** Move `recording.mp4` into `data/recording.mp4` and teach `cysms` / `Inspection.swift` to resolve `data/recording.mp4` first (with root fallback), cutting Neon by **-22.3 s** (`vid` 3/3 → 0/3) and stopping Astra's `ffmpeg` detour.
2. **[Owner decision]** Place pre-selected frames at the folder root (no `frames/` subdir) on short takes (`<= 4` frames) so Turn-1 `ls` reveals image names directly and Turn-2 reads `README.md` + PNGs in parallel (**-8.2 s, -12.1K tok** on Neon).
3. Rewrite the `README.md` header (`Timeline.swift`) to list exact open paths on line 1, underlying screen-change count excluding the recorder's own ink (`Screen: static (0 app changes)` vs `N changes`), an overlay legend (`colored stroke / white ring = user's screen-recorder overlay`), and gap status (`Gaps: none`), while omitting any CLI footer when `Gaps: none` (**-15 to -18 s median, -46 s worst**).
4. Sample completed drawings at peak ink visibility before fade instead of `stroke.end + 0.05 s` (`Timeline.swift:92`) and group whole sentences instead of slicing mid-phrase (`Timeline.swift:151`), restoring Sonnet's `real-2s` accuracy and cutting Opus's +3.4 s retry turn.
5. Strip internal STT fallback/timeout strings (`take.transcript.issue` / `manifest.interruption`, `Timeline.swift:174`) from agent-facing `README.md` so Neon stops opening `recording.mp4` (+25 s on `real-6s`) to verify audio completeness.
6. Record frontmost app and window title per time range via `NSWorkspace.shared.frontmostApplication` (zero extra permissions), display it in `README.md`, and exclude post-switch paste-tail frames from selection (removing 2–4 wasted tail frames per long take).
7. Switch long-take frame selection (`Timeline.swift`) to deixis + pointer dwell once non-interpolated word timings are verified (44% → 100% hit rate on exact words), preserve before+after frames on real visual transitions even on short `<= 6 s` takes (`real-6s`), stop padding static filler frames to `duration / 6`, tag each frame line with visual-change/annotation status, and annotate the 71% non-changing clicks as `click → nothing changed`.
8. Keep native `1280+ px` PNG full frames with the pointer ring as the default (never downscale to 640 px, which doubled time/tokens on `trace-line`, and never ship crop-only or a pre-built contact sheet ahead of `<= 12` frames), offering optional pointer crops only when small text sits under the cursor.
9. Self-report blind gaps (`>10 s` without a frame) inline at the gap in `README.md` rather than only at the bottom, and print the full binary path (`~/.local/bin/cysms`) whenever an extraction hint appears (H3/H4).
10. Name on-demand extracted files in `data/.cache/` by timestamp instead of SHA-256 hash (`Inspection.swift:78-79`), clamp requested timestamps/ranges to `[0, duration]`, and accept multiple timestamps in one call to eliminate hash bookkeeping and range-error retry loops.
11. Add `~/.gemini/config/skills/see-my-screen/SKILL.md` alongside `~/.gemini/antigravity-cli/skills/` in `AgentSetup.swift:25` so T3 Code discovers the skill, and tighten skill wording to forbid CLI calls when `Gaps: none`.
12. **[Owner decision]** Decide whether single-frame short takes (`<= 10 s`, static screen) should paste a standalone captioned `.png` (zero sibling files, reaching **1 tool step / 22.3K tokens = 5.5× cut** on Neon and 7.7–13.0 s on all other models, paired with an overlay legend or clean before-frame on drawing apps), whether captions default ON only for multi-frame takes, and whether to request macOS Accessibility permission for `AXUIElement` click-target labels.

---

## 8. What we could not measure

- **Non-interpolated real long takes:** Tonight's two long real recordings (`real-66s`, `real-87s`) both had 100% interpolated word timings (the 400 ms Apple timing cutoff). Exact-vs-interpolated deixis degradation (100% → 67%) was therefore measured on synthetic fixtures (`four-edits`, `hands-free-review`, `vague-move`, `pointer-occlusion`, `pointed-button`), not yet re-verified on a newly captured real 60–90 s take after the Swift timing fix.
- **Accessibility-labeled click targets (`AXUIElement`):** Neither `46d58a6` nor Candidate A captures clicked UI element labels in `events.json`, so the saving from click-target labels is inferred from agent interviews and the 87 s field note rather than measured in a live capture variant.
- **Live Swift indexing & clipboard latency:** All timings measure agent time from paste to final answer on already-indexed copies; Swift capture-to-paste and background indexing wall times are outside this harness.
- **Neon High vs lower reasoning effort:** All Antigravity trials ran `gemini-4-neon-high` (matching the owner's T3 Code setting). Because Neon High spends ~15 s on its final thinking turn alone (~1,500–2,000 thought tokens), total wall time on Neon High cannot drop below ~20 s regardless of folder format; testing `medium` or `low` effort was outside scope.
- **Claude 7-day quota cap awareness:** To stay safely under the account's active 7-day utilization warning, secondary multi-take Sonnet cells (`real-66s`, `real-6s`, `pointer-occlusion`) used `n=1` while primary `real-2s`, `real-87s`, `trace-line`, and all best-bundle comparisons kept `n=2..3`. Every cell reports exact `n`.

---

## Appendix A. Complete per-attempt results (all 303 unique trials)

Every single completed trial across all conditions, takes, models, and repeats is reported below (zero cherry-picking; `R` = right, `P` = partly right, `W` = wrong, `TO` = timed out at 220 s cap). Raw provider JSON-RPC / `stream-json` logs remain under `/tmp/cysms-eff/runs/`.

| Take | Condition | Skill | Model | `n` | Every attempt (`wall / turns / inTok / grade`) |
| --- | --- | --- | --- | ---: | --- |
| `real-2s` | `candidate-a` | Off | Opus 5.5 | 3 | r1: 23.5s / 7t / 126K / R · r2: 16.7s / 5t / 120K / R · r3: 19.1s / 6t / 141K / R |
| `real-2s` | `candidate-a` | Off | Sonnet 5.5 | 3 | r1: 10.9s / 4t / 88K / P · r2: 11.8s / 4t / 88K / P · r3: 9.9s / 4t / 87K / P |
| `real-2s` | `candidate-a` | Off | Neon High | 3 | r1: 49.5s / 4t / 48K / R · r2: 64.2s / 5t / 62K / R · r3: 59.4s / 5t / 62K / R |
| `real-2s` | `candidate-a` | Off | Sol 6.2 | 3 | r1: 13.8s / 5t / 70K / P · r2: 15.9s / 5t / 67K / R · r3: 10.6s / 4t / 53K / P |
| `real-2s` | `candidate-a` | Off | Astra 6.3 | 3 | r1: 15.2s / 4t / 47K / P · r2: 17.3s / 5t / 58K / R · r3: 18.2s / 5t / 59K / P |
| `real-2s` | `eff-candA-no-captions` | Off | Neon High | 3 | r1: 67.2s / 5t / 63K / P · r2: 50.5s / 4t / 47K / R · r3: 51.6s / 5t / 62K / R |
| `real-2s` | `eff-frames-top-level` | Off | Neon High | 3 | r1: 49.4s / 3t / 34K / R · r2: 40.9s / 3t / 34K / R · r3: 36.4s / 3t / 34K / R |
| `real-2s` | `eff-idea1-paste-readme` | Off | Neon High | 3 | r1: 73.2s / 8t / 104K / P · r2: 63.3s / 7t / 89K / R · r3: 71.8s / 7t / 87K / P |
| `real-2s` | `eff-idea3-jpeg-1280` | Off | Neon High | 3 | r1: 60.7s / 5t / 64K / R · r2: 51.1s / 4t / 48K / R · r3: 65.8s / 4t / 47K / R |
| `real-2s` | `eff-idea3-jpeg-960` | Off | Neon High | 3 | r1: 57.8s / 5t / 62K / R · r2: 55.7s / 4t / 47K / R · r3: 62.5s / 5t / 61K / R |
| `real-2s` | `eff-idea4-intent-brief` | Off | Neon High | 3 | r1: 32.7s / 4t / 47K / R · r2: 49.1s / 4t / 48K / R · r3: 44.1s / 4t / 46K / R |
| `real-2s` | `eff-idea5-hide-mp4` | Off | Neon High | 3 | r1: 35.8s / 4t / 45K / R · r2: 38.3s / 4t / 46K / R · r3: 37.1s / 4t / 45K / R |
| `real-2s` | `eff-idea6-top-no-mp4` | Off | Opus 5.5 | 3 | r1: 13.4s / 4t / 68K / R · r2: 14.9s / 5t / 119K / R · r3: 14.2s / 4t / 92K / R |
| `real-2s` | `eff-idea6-top-no-mp4` | Off | Sonnet 5.5 | 3 | r1: 8.8s / 5t / 65K / P · r2: 9.9s / 5t / 65K / P · r3: 8.8s / 5t / 65K / P |
| `real-2s` | `eff-idea6-top-no-mp4` | Off | Neon High | 3 | r1: 35.0s / 3t / 33K / R · r2: 28.9s / 3t / 33K / R · r3: 28.3s / 3t / 33K / R |
| `real-2s` | `eff-idea6-top-no-mp4` | Off | Sol 6.2 | 3 | r1: 12.6s / 5t / 67K / R · r2: 14.6s / 5t / 70K / P · r3: 11.3s / 4t / 54K / P |
| `real-2s` | `eff-idea6-top-no-mp4` | Off | Astra 6.3 | 3 | r1: 12.8s / 4t / 44K / P · r2: 10.0s / 3t / 33K / R · r3: 11.1s / 3t / 33K / R |
| `real-2s` | `eff-idea6-top-no-mp4` | On | Sonnet 5.5 | 3 | r1: 7.7s / 5t / 87K / W · r2: 8.3s / 5t / 87K / P · r3: 9.2s / 5t / 87K / P |
| `real-2s` | `eff-idea6-top-no-mp4` | On | Neon High | 3 | r1: 51.7s / 5t / 58K / R · r2: 36.0s / 4t / 44K / R · r3: 37.4s / 5t / 57K / R |
| `real-2s` | `eff-idea6-top-no-mp4` | On | Sol 6.2 | 3 | r1: 9.4s / 4t / 52K / R · r2: 8.5s / 4t / 52K / P · r3: 8.9s / 4t / 52K / R |
| `real-2s` | `eff-one-file` | Off | Neon High | 3 | r1: 43.9s / 3t / 34K / R · r2: 47.2s / 3t / 34K / R · r3: 33.2s / 3t / 34K / R |
| `real-2s` | `eff-one-file-direct` | Off | Neon High | 3 | r1: 53.9s / 4t / 51K / R · r2: 34.4s / 3t / 35K / R · r3: 39.3s / 3t / 35K / R |
| `real-2s` | `eff-part1-clean-ls` | Off | Neon High | 3 | r1: 48.3s / 5t / 88K / R · r2: 54.0s / 5t / 88K / R · r3: 58.5s / 5t / 88K / R |
| `real-2s` | `eff-part2-brief-readme` | Off | Neon High | 3 | r1: 40.7s / 4t / 85K / R · r2: 47.4s / 4t / 85K / R · r3: 42.1s / 4t / 85K / R |
| `real-2s` | `eff-part3-speech-frames` | Off | Neon High | 3 | r1: 82.0s / 8t / 218K / R · r2: 87.6s / 7t / 186K / R · r3: 66.5s / 7t / 167K / R |
| `real-2s` | `eff-part4-captions-on` | Off | Neon High | 3 | r1: 59.8s / 6t / 157K / R · r2: 63.1s / 6t / 158K / R · r3: 56.5s / 5t / 122K / R |
| `real-2s` | `eff-part5-verbless-cli` | Off | Neon High | 3 | r1: 54.0s / 5t / 121K / R · r2: 59.8s / 5t / 122K / R · r3: 62.3s / 5t / 123K / R |
| `real-2s` | `eff-readme-no-open-now` | Off | Neon High | 3 | r1: 61.4s / 5t / 97K / R · r2: 58.1s / 5t / 98K / R · r3: 98.1s / 7t / 177K / R |
| `real-2s` | `eff-readme-open-now` | Off | Neon High | 3 | r1: 51.8s / 4t / 47K / R · r2: 43.6s / 4t / 47K / R · r3: 40.5s / 4t / 47K / R |
| `real-2s` | `eff-true-one-file` | Off | Opus 5.5 | 3 | r1: 17.4s / 3t / 66K / R · r2: 11.2s / 3t / 66K / R · r3: 13.0s / 3t / 66K / R |
| `real-2s` | `eff-true-one-file` | Off | Sonnet 5.5 | 3 | r1: 7.7s / 2t / 42K / P · r2: 9.5s / 3t / 43K / P · r3: 7.1s / 3t / 43K / P |
| `real-2s` | `eff-true-one-file` | Off | Neon High | 3 | r1: 27.4s / 2t / 22K / P · r2: 34.2s / 2t / 22K / R · r3: 25.4s / 2t / 22K / R |
| `real-2s` | `eff-true-one-file` | Off | Sol 6.2 | 3 | r1: 8.0s / 2t / 26K / R · r2: 8.4s / 3t / 39K / R · r3: 8.6s / 3t / 39K / P |
| `real-2s` | `eff-true-one-file` | Off | Astra 6.3 | 3 | r1: 8.6s / 2t / 22K / R · r2: 10.9s / 3t / 33K / R · r3: 10.0s / 3t / 34K / P |
| `real-2s` | `eff-width-1280` | Off | Neon High | 3 | r1: 46.7s / 4t / 46K / P · r2: 50.0s / 5t / 60K / R · r3: 50.8s / 5t / 60K / R |
| `real-2s` | `eff-width-640` | Off | Neon High | 3 | r1: 43.2s / 4t / 45K / P · r2: 53.7s / 5t / 60K / R · r3: 50.1s / 5t / 59K / R |
| `real-2s` | `eff-width-960` | Off | Neon High | 3 | r1: 54.2s / 5t / 60K / P · r2: 46.1s / 5t / 60K / R · r3: 41.8s / 4t / 46K / R |
| `real-2s` | `shipped-46d58a6` | Off | Opus 5.5 | 3 | r1: 17.2s / 8t / 102K / R · r2: 15.7s / 7t / 124K / R · r3: 15.2s / 7t / 152K / R |
| `real-2s` | `shipped-46d58a6` | Off | Sonnet 5.5 | 3 | r1: 11.8s / 5t / 93K / R · r2: 10.7s / 5t / 93K / P · r3: 12.1s / 5t / 93K / P |
| `real-2s` | `shipped-46d58a6` | Off | Neon High | 3 | r1: 58.6s / 6t / 122K / R · r2: 65.6s / 5t / 122K / R · r3: 50.3s / 5t / 121K / R |
| `real-2s` | `shipped-46d58a6` | Off | Sol 6.2 | 3 | r1: 11.1s / 4t / 55K / R · r2: 11.8s / 4t / 56K / R · r3: 14.4s / 5t / 74K / R |
| `real-2s` | `shipped-46d58a6` | Off | Astra 6.3 | 3 | r1: 14.5s / 5t / 61K / P · r2: 18.5s / 5t / 61K / P · r3: 14.5s / 4t / 48K / P |
| `real-2s` | `shipped-46d58a6` | On | Opus 5.5 | 3 | r1: 20.5s / 9t / 149K / R · r2: 18.3s / 9t / 148K / R · r3: 15.8s / 8t / 145K / R |
| `real-2s` | `shipped-46d58a6` | On | Sonnet 5.5 | 3 | r1: 8.6s / 6t / 89K / R · r2: 9.2s / 6t / 89K / R · r3: 9.3s / 6t / 89K / R |
| `real-2s` | `shipped-46d58a6` | On | Neon High | 3 | r1: 67.8s / 7t / 165K / R · r2: 66.0s / 7t / 103K / R · r3: 66.2s / 7t / 104K / P |
| `real-2s` | `shipped-46d58a6` | On | Sol 6.2 | 3 | r1: 10.4s / 4t / 53K / P · r2: 13.2s / 5t / 68K / P · r3: 9.3s / 4t / 52K / P |
| `real-2s` | `shipped-46d58a6` | On | Astra 6.3 | 3 | r1: 13.4s / 4t / 45K / P · r2: 12.6s / 4t / 47K / R · r3: 23.6s / 5t / 59K / P |
| `real-6s` | `candidate-a` | Off | Sonnet 5.5 | 1 | r1: 8.1s / 4t / 87K / P |
| `real-6s` | `candidate-a` | Off | Neon High | 2 | r1: 36.5s / 4t / 47K / P · r2: 42.6s / 4t / 47K / P |
| `real-6s` | `candidate-a` | Off | Sol 6.2 | 2 | r1: 11.4s / 4t / 50K / W · r2: 9.0s / 3t / 40K / P |
| `real-6s` | `eff-idea2-storyboard` | Off | Neon High | 3 | r1: 36.0s / 3t / 34K / P · r2: 36.9s / 4t / 49K / P · r3: 33.9s / 4t / 49K / P |
| `real-6s` | `eff-idea6-top-no-mp4` | Off | Neon High | 2 | r1: 29.6s / 3t / 33K / P · r2: 25.0s / 3t / 33K / P |
| `real-6s` | `shipped-46d58a6` | Off | Sonnet 5.5 | 1 | r1: 9.3s / 5t / 91K / R |
| `real-6s` | `shipped-46d58a6` | Off | Neon High | 3 | r1: 56.7s / 6t / 131K / R · r2: 68.3s / 6t / 130K / R · r3: 123.4s / 6t / 130K / TO |
| `real-6s` | `shipped-46d58a6` | Off | Sol 6.2 | 2 | r1: 9.5s / 4t / 51K / P · r2: 25.0s / 11t / 160K / W |
| `real-66s` | `candidate-a` | Off | Sonnet 5.5 | 1 | r1: 31.8s / 12t / 299K / P |
| `real-66s` | `candidate-a` | Off | Neon High | 2 | r1: 75.4s / 4t / 60K / P · r2: 79.6s / 4t / 61K / P |
| `real-66s` | `candidate-a` | Off | Sol 6.2 | 2 | r1: 27.8s / 7t / 112K / P · r2: 27.9s / 7t / 114K / P |
| `real-66s` | `eff-bottom-tool-list` | Off | Sonnet 5.5 | 1 | r1: 21.1s / 8t / 125K / P |
| `real-66s` | `eff-bottom-tool-list` | Off | Neon High | 2 | r1: 99.4s / 6t / 121K / P · r2: 105.8s / 6t / 114K / P |
| `real-66s` | `eff-bottom-tool-list` | Off | Sol 6.2 | 1 | r1: 34.3s / 8t / 131K / P |
| `real-66s` | `eff-contact-sheet` | Off | Neon High | 2 | r1: 82.5s / 5t / 75K / P · r2: 73.9s / 5t / 73K / P |
| `real-66s` | `eff-density-12s` | Off | Neon High | 2 | r1: 74.7s / 4t / 53K / P · r2: 64.1s / 4t / 53K / P |
| `real-66s` | `eff-density-3s` | Off | Neon High | 2 | r1: 82.0s / 4t / 73K / P · r2: 82.6s / 4t / 74K / P |
| `real-66s` | `eff-density-6s` | Off | Neon High | 2 | r1: 63.7s / 4t / 61K / P · r2: 75.8s / 4t / 61K / P |
| `real-66s` | `eff-idea6-top-no-mp4` | Off | Neon High | 2 | r1: 75.1s / 4t / 61K / P · r2: 73.5s / 4t / 68K / P |
| `real-66s` | `eff-inline-gap-hint` | Off | Sonnet 5.5 | 1 | r1: 33.7s / 12t / 355K / P |
| `real-66s` | `eff-inline-gap-hint` | Off | Neon High | 2 | r1: 92.0s / 5t / 91K / P · r2: 87.8s / 5t / 88K / P |
| `real-66s` | `eff-inline-gap-hint` | Off | Sol 6.2 | 1 | r1: 42.6s / 9t / 154K / P |
| `real-66s` | `shipped-46d58a6` | Off | Sonnet 5.5 | 1 | r1: 35.5s / 14t / 407K / P |
| `real-66s` | `shipped-46d58a6` | Off | Neon High | 2 | r1: 87.4s / 6t / 109K / P · r2: 91.9s / 6t / 107K / P |
| `real-66s` | `shipped-46d58a6` | Off | Sol 6.2 | 2 | r1: 29.0s / 8t / 133K / P · r2: 36.7s / 8t / 145K / P |
| `real-87s` | `candidate-a` | Off | Sonnet 5.5 | 2 | r1: 13.7s / 6t / 116K / P · r2: 11.6s / 4t / 91K / P |
| `real-87s` | `candidate-a` | Off | Neon High | 2 | r1: 156.4s / 8t / 188K / R · r2: 180.9s / 9t / 209K / P |
| `real-87s` | `candidate-a` | Off | Sol 6.2 | 2 | r1: 18.2s / 5t / 72K / P · r2: 26.5s / 7t / 106K / P |
| `real-87s` | `eff-bare-cmd` | Off | Sonnet 5.5 | 1 | r1: 20.2s / 6t / 120K / P |
| `real-87s` | `eff-bare-cmd` | Off | Neon High | 2 | r1: 173.0s / 7t / 157K / P · r2: 177.3s / 8t / 186K / R |
| `real-87s` | `eff-bare-cmd` | Off | Sol 6.2 | 1 | r1: 66.6s / 7t / 113K / P |
| `real-87s` | `eff-bottom-tool-list` | Off | Sonnet 5.5 | 1 | r1: 20.3s / 6t / 159K / P |
| `real-87s` | `eff-bottom-tool-list` | Off | Neon High | 2 | r1: 218.3s / 11t / 492K / TO · r2: 218.8s / 11t / 386K / TO |
| `real-87s` | `eff-bottom-tool-list` | Off | Sol 6.2 | 1 | r1: 219.3s / 32t / 1500K / TO |
| `real-87s` | `eff-contact-sheet` | Off | Sonnet 5.5 | 2 | r1: 9.3s / 3t / 65K / P · r2: 10.7s / 4t / 91K / P |
| `real-87s` | `eff-contact-sheet` | Off | Neon High | 2 | r1: 181.8s / 10t / 242K / P · r2: 174.5s / 10t / 241K / P |
| `real-87s` | `eff-contact-sheet` | Off | Sol 6.2 | 2 | r1: 12.3s / 4t / 55K / P · r2: 15.3s / 5t / 71K / P |
| `real-87s` | `eff-crop-only` | Off | Sonnet 5.5 | 1 | r1: 12.1s / 5t / 93K / P |
| `real-87s` | `eff-crop-only` | Off | Neon High | 2 | r1: 113.1s / 4t / 62K / P · r2: 135.8s / 5t / 91K / R |
| `real-87s` | `eff-crop-only` | Off | Sol 6.2 | 1 | r1: 18.2s / 5t / 70K / P |
| `real-87s` | `eff-full-path-cmd` | Off | Sonnet 5.5 | 1 | r1: 11.4s / 5t / 91K / P |
| `real-87s` | `eff-full-path-cmd` | Off | Neon High | 2 | r1: 143.6s / 8t / 225K / P · r2: 172.2s / 9t / 298K / P |
| `real-87s` | `eff-full-path-cmd` | Off | Sol 6.2 | 1 | r1: 20.4s / 5t / 73K / P |
| `real-87s` | `eff-full-plus-crop` | Off | Sonnet 5.5 | 1 | r1: 11.3s / 5t / 94K / P |
| `real-87s` | `eff-full-plus-crop` | Off | Neon High | 2 | r1: 109.0s / 5t / 107K / P · r2: 123.9s / 4t / 64K / R |
| `real-87s` | `eff-full-plus-crop` | Off | Sol 6.2 | 1 | r1: 17.6s / 5t / 82K / P |
| `real-87s` | `eff-idea6-top-no-mp4` | Off | Neon High | 2 | r1: 152.4s / 7t / 166K / R · r2: 154.9s / 8t / 190K / P |
| `real-87s` | `eff-inline-gap-hint` | Off | Sonnet 5.5 | 1 | r1: 13.4s / 6t / 117K / P |
| `real-87s` | `eff-inline-gap-hint` | Off | Neon High | 2 | r1: 218.7s / 13t / 607K / TO · r2: 218.9s / 11t / 396K / TO |
| `real-87s` | `eff-inline-gap-hint` | Off | Sol 6.2 | 1 | r1: 17.8s / 5t / 78K / P |
| `real-87s` | `shipped-46d58a6` | Off | Sonnet 5.5 | 2 | r1: 11.4s / 5t / 91K / P · r2: 8.6s / 3t / 65K / P |
| `real-87s` | `shipped-46d58a6` | Off | Neon High | 2 | r1: 218.8s / 11t / 588K / TO · r2: 215.2s / 13t / 556K / R |
| `real-87s` | `shipped-46d58a6` | Off | Sol 6.2 | 2 | r1: 219.5s / 39t / 2566K / TO · r2: 171.2s / 35t / 1586K / P |
| `trace-line` | `candidate-a` | Off | Sonnet 5.5 | 2 | r1: 137.5s / 8t / 162K / R · r2: 15.5s / 7t / 128K / R |
| `trace-line` | `candidate-a` | Off | Neon High | 2 | r1: 58.1s / 5t / 70K / R · r2: 65.4s / 6t / 88K / R |
| `trace-line` | `candidate-a` | Off | Sol 6.2 | 2 | r1: 13.7s / 5t / 72K / P · r2: 16.0s / 5t / 71K / P |
| `trace-line` | `eff-contact-sheet` | Off | Sonnet 5.5 | 2 | r1: 27.3s / 6t / 121K / R · r2: 23.1s / 6t / 121K / R |
| `trace-line` | `eff-contact-sheet` | Off | Neon High | 2 | r1: 44.3s / 5t / 69K / R · r2: 58.2s / 5t / 68K / R |
| `trace-line` | `eff-contact-sheet` | Off | Sol 6.2 | 2 | r1: 16.0s / 6t / 87K / P · r2: 16.9s / 6t / 87K / P |
| `trace-line` | `eff-crop-only` | Off | Sonnet 5.5 | 1 | r1: 199.0s / 10t / 189K / P |
| `trace-line` | `eff-crop-only` | Off | Neon High | 2 | r1: 119.6s / 10t / 165K / P · r2: 111.0s / 11t / 196K / P |
| `trace-line` | `eff-crop-only` | Off | Sol 6.2 | 1 | r1: 14.2s / 5t / 67K / P |
| `trace-line` | `eff-full-plus-crop` | Off | Sonnet 5.5 | 1 | r1: 134.5s / 7t / 124K / R |
| `trace-line` | `eff-full-plus-crop` | Off | Neon High | 2 | r1: 57.9s / 5t / 73K / R · r2: 51.6s / 5t / 73K / R |
| `trace-line` | `eff-full-plus-crop` | Off | Sol 6.2 | 1 | r1: 11.4s / 4t / 52K / P |
| `trace-line` | `eff-idea6-top-no-mp4` | Off | Neon High | 2 | r1: 43.9s / 4t / 52K / R · r2: 44.0s / 4t / 52K / R |
| `trace-line` | `eff-width-1280` | Off | Neon High | 3 | r1: 62.0s / 6t / 82K / R · r2: 53.3s / 6t / 81K / R · r3: 55.4s / 6t / 81K / R |
| `trace-line` | `eff-width-1280` | Off | Sol 6.2 | 2 | r1: 13.3s / 5t / 69K / P · r2: 15.9s / 6t / 84K / P |
| `trace-line` | `eff-width-640` | Off | Neon High | 3 | r1: 120.9s / 11t / 197K / P · r2: 106.8s / 10t / 172K / P · r3: 125.6s / 12t / 222K / P |
| `trace-line` | `eff-width-640` | Off | Sol 6.2 | 2 | r1: 22.2s / 7t / 96K / P · r2: 23.7s / 7t / 94K / P |
| `trace-line` | `eff-width-960` | Off | Neon High | 3 | r1: 53.7s / 6t / 81K / R · r2: 67.3s / 8t / 122K / R · r3: 65.4s / 7t / 154K / R |
| `trace-line` | `eff-width-960` | Off | Sol 6.2 | 2 | r1: 12.7s / 5t / 67K / P · r2: 13.1s / 5t / 66K / P |
| `trace-line` | `shipped-46d58a6` | Off | Sonnet 5.5 | 2 | r1: 134.8s / 6t / 130K / R · r2: 28.6s / 6t / 130K / R |
| `trace-line` | `shipped-46d58a6` | Off | Neon High | 2 | r1: 85.3s / 8t / 211K / R · r2: 75.7s / 8t / 199K / R |
| `trace-line` | `shipped-46d58a6` | Off | Sol 6.2 | 2 | r1: 12.9s / 5t / 70K / P · r2: 12.1s / 5t / 70K / P |
| `pointer-occlusion` | `candidate-a` | Off | Sonnet 5.5 | 1 | r1: 18.4s / 9t / 209K / P |
| `pointer-occlusion` | `candidate-a` | Off | Neon High | 2 | r1: 104.7s / 10t / 152K / P · r2: 79.9s / 9t / 140K / P |
| `pointer-occlusion` | `candidate-a` | Off | Sol 6.2 | 2 | r1: 13.0s / 5t / 70K / P · r2: 14.8s / 6t / 85K / P |
| `pointer-occlusion` | `eff-bare-cmd` | Off | Sonnet 5.5 | 1 | r1: 15.7s / 10t / 231K / P |
| `pointer-occlusion` | `eff-bare-cmd` | Off | Neon High | 2 | r1: 108.8s / 11t / 205K / P · r2: 118.2s / 13t / 203K / P |
| `pointer-occlusion` | `eff-bare-cmd` | Off | Sol 6.2 | 1 | r1: 15.6s / 6t / 90K / P |
| `pointer-occlusion` | `eff-full-path-cmd` | Off | Sonnet 5.5 | 1 | r1: 17.6s / 10t / 239K / P |
| `pointer-occlusion` | `eff-full-path-cmd` | Off | Neon High | 2 | r1: 88.9s / 9t / 148K / P · r2: 68.4s / 8t / 116K / P |
| `pointer-occlusion` | `eff-full-path-cmd` | Off | Sol 6.2 | 1 | r1: 16.5s / 7t / 103K / P |
| `pointer-occlusion` | `shipped-46d58a6` | Off | Sonnet 5.5 | 1 | r1: 13.1s / 8t / 182K / P |
| `pointer-occlusion` | `shipped-46d58a6` | Off | Neon High | 2 | r1: 84.3s / 8t / 189K / P · r2: 83.1s / 8t / 201K / P |
| `pointer-occlusion` | `shipped-46d58a6` | Off | Sol 6.2 | 2 | r1: 15.0s / 6t / 85K / P · r2: 9.8s / 4t / 55K / P |
| `vague-move` | `eff-crop-only` | Off | Neon High | 2 | r1: 97.8s / 8t / 135K / P · r2: 70.6s / 4t / 46K / P |
| `vague-move` | `eff-full-plus-crop` | Off | Neon High | 2 | r1: 61.0s / 5t / 68K / R · r2: 64.9s / 5t / 70K / R |
| `vague-move` | `eff-idea2-storyboard` | Off | Neon High | 3 | r1: 67.1s / 6t / 115K / R · r2: 45.0s / 3t / 35K / R · r3: 72.8s / 4t / 54K / R |
| `four-edits` | `eff-density-12s` | Off | Neon High | 2 | r1: 76.2s / 4t / 51K / R · r2: 40.7s / 4t / 52K / R |
| `four-edits` | `eff-density-3s` | Off | Neon High | 2 | r1: 64.3s / 5t / 112K / R · r2: 52.6s / 4t / 72K / R |
| `four-edits` | `eff-density-6s` | Off | Neon High | 2 | r1: 74.2s / 5t / 85K / R · r2: 51.9s / 4t / 58K / R |
