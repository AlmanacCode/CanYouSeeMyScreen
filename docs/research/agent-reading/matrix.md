# Screen-reading matrix

| Baseline | Sonnet | Opus | Astra | Sol | Neon | Total full intent | Median s |
| --- | --- | --- | --- | --- | --- | --- | ---: |
| bare | 13/3/0 | 15/1/0 | 16/0/0 | 16/0/0 | 7/1/8 | 67/80 | 26.4 |
| stills | 15/1/0 | 15/1/0 | 16/0/0 | 16/0/0 | 10/2/4 | 72/80 | 25.9 |
| astra-frames | 15/1/0 | 14/2/0 | 16/0/0 | 16/0/0 | 14/1/1 | 75/80 | 22.0 |
| astra-files | 15/1/0 | 15/1/0 | 16/0/0 | 16/0/0 | 11/2/3 | 73/80 | 22.2 |
| astra-tool | 16/0/0 | 15/1/0 | 16/0/0 | 16/0/0 | 8/0/8 | 71/80 | 25.9 |
| neon | 13/3/0 | 16/0/0 | 16/0/0 | 16/0/0 | 12/2/2 | 73/80 | 23.3 |
| opus | 14/2/0 | 15/1/0 | 16/0/0 | 16/0/0 | 11/1/4 | 72/80 | 23.9 |

Cells show right / partly right / wrong over eight fixtures with and without the skill. Each cell has 16 trials. Wall time includes workspace activity and uses the common 85 s deadline. A run can identify the correct intent and still run out of time before finishing its patch or final response.

The complete [trial table](../../../experiments/results/summary.md) and [JSONL](../../../experiments/results/results.jsonl) contain 816 rows with scores, exact tool steps, approval requests, tokens and skill pickup.

## What the readers did

- **Sonnet** used the native Skill tool, opened the README and four matched PNGs, then inspected and edited the repo. That four-edit run took 15.55 s and hit six approvals.

- **Opus** read the merged README, opened the corrected switch at 90 and 170 s and the queue at 111 s, then opened the retracted target at 77 s to check the correction. It edited and verified the repo in 33.92 s with eleven approvals.

- **Astra** listed the folder, read the README and resized four selected PNGs itself on the long walkthrough before editing. **Sol** read the installed skill and README and used SIPS to resize the four-edit PNGs before opening them. Those two runs hit zero approvals.

- **Neon** read its project skill, README and transcript, inspected the source, opened the four marked PNGs, then edited and ran the check. That four-edit run took 75.7 s with three approvals. Its bare control attempted a native movie read on 14 of 16 runs.

Observed native pickup from the paste alone. Sonnet picked up the skill in 56/56 installed baseline trials. Opus picked up the skill in 56/56 installed baseline trials. Astra picked up the skill in 56/56 installed baseline trials. Sol picked up the skill in 56/56 installed baseline trials. Neon picked up the skill in 56/56 installed baseline trials.

The approval counter records simulated Allow once in the native protocol. It counts approvals even when the agent later gets the answer right. The editable repository can give away simple fixes, so the trace also records whether a visual read occurred.

| Reader | Runs | Timed out | Approval requests | External recording requests | Median wall s |
| --- | ---: | ---: | ---: | ---: | ---: |
| Sonnet | 112 | 0 | 611 | 404 | 16.5 |
| Opus | 112 | 1 | 834 | 517 | 25.8 |
| Astra | 112 | 6 | 1 | 1 | 24.6 |
| Sol | 112 | 0 | 0 | 0 | 20.8 |
| Neon High | 112 | 61 | 564 | 0 | 85.0 |

Antigravity used an explicit recording-directory grant in the main matrix. The unlisted movie probe independently showed that this short external recording was readable without the grant.

## Repeats on the two multi-request fixtures

| Format | Four edits | 195 s walkthrough | Neon four edits | Neon walkthrough | Median first image, walkthrough |
| --- | --- | --- | --- | --- | ---: |
| selected-v2 | 29/30 | 22/30 | 6/6 | 0/6 | 11.2 |
| astra-tool | 26/30 | 17/30 | 4/6 | 0/6 | 20.9 |
| opus | 24/30 | 16/30 | 1/6 | 0/6 | 14.4 |
| stills | 23/30 | 20/30 | 1/6 | 2/6 | 12.3 |
| astra-frames | 5/6 | 1/6 | 5/6 | 1/6 | 29.2 |

Astra-frames repeats were limited to Neon, where that baseline was strongest. The other rows include both skill modes and all five readers with three fresh trials per decisive cell.

On hands-free-review, median time to the first image or OCR read was astra-frames 12.0 s, neon 12.1 s, opus 13.8 s, selected-v2 11.2 s.

On vague-move, median time to the first image or OCR read was astra-frames 8.4 s, neon 9.8 s, opus 12.2 s, selected-v2 8.7 s.

The separate wrong-moment flag was set 2 times. Examples were confidently moving the Owner column instead of Warehouse and treating the arrow as pointing below Include tracking links instead of below Send export receipts.

## Stress results

- **sidebar-flash.** 10/10 full intent, including 2/2 for Neon.
- **scrolling-fast.** 10/10 full intent, including 2/2 for Neon.
- **misplaced-menu.** 10/10 full intent, including 2/2 for Neon.
- **Movie held for 20 s, selected-v2.** 10/10 full intent. 9/10 used an image or OCR tool.
- **Movie held for 20 s, astra-tool.** 10/10 full intent. 1/10 used an image or OCR tool.

| Neon long-run stress | Full intent | Final answer before limit |
| --- | --- | --- |
| selected-v2, 85 s | 0/6 | 0/6 |
| selected-v2, 150 s | 0/2 | 2/2 |
| astra-frames, 85 s | 1/6 | 2/6 |
| astra-frames, 150 s | 0/2 | 2/2 |
| selected-board, 85 s | 0/2 | 0/2 |
| selected-board, 150 s | 0/2 | 2/2 |

All six longer Neon runs answered and earned partial credit. They recovered both targets and omitted the rule that the badge applies only to retried rows. The marked-row board adds one native-width strip of the drawn targets. It is a separate long-run experiment and retains the full movie, selected frames and timeline. At the longer limit, the merged layout finished at 86.3 and 94.6 s. The board finished at 86.1 and 94.8 s. This does not show a speed benefit from shipping the strip by default.

## Neon reads short video directly

Tested with Antigravity CLI 1.5.32. Native `read_file` on a 640,700-byte
MP4 delivered twelve frames at 0.47 s, 1.47 s and so on. It heard all
three spoken words and read four of the six flashes. The 33 ms and
100 ms flashes fell between samples. The tiny footer was unreadable.
The same test worked with the recording outside the project and no
`--add-dir`, without an approval prompt.

The three larger MP4s, at 24.2 MB, 36.2 MB and 70.5 MB, all returned
unavailable as native media. This confirms the prior observed size
ceiling on the tested files. It does not pin the exact cutoff for this
CLI version. Give Neon the local clip option for context and full PNGs
for exact text. The [movie-only rows](../../../experiments/image-legibility/movie-results.jsonl)
capture the file sizes, reads and answers.


## Recommendation

**Ship the selected-frame folder with a short README and local extraction.** The plain Astra frame layout was the best full-matrix baseline, including for Neon. The merged layout’s test was narrower. Use its extra timeline and on-demand tools where they resolve more than one request or a missing visual moment. Do not require the installed skill to discover or open the saved PNGs.

Measured median non-audio sidecars on the eight recordings were 1.30 MB for selected-v2, 1.43 MB for Astra frames and 2.57 MB for fixed stills. The selected-v2 prototype also carried a WAV with 1.20 MB median overhead. Neon’s 64 kbps AAC sidecar was 0.11 MB median.

### Exact folder and first read

The merged prototype is called selected-v2 in the results. It combines
Astra’s full-size selected frames, the readable time index shared by Neon
and Opus, and local extraction. Proposed production packing follows. **Measured** labels describe the run evidence. **Guessed** labels describe the product recommendation.

| Path | Purpose and evidence |
| --- | --- |
| `README.md` | **Measured** in selected-v2. **Guessed** production default. List selected PNGs and a single chronological timeline with speech, app switches, clicks, completed strokes, rests and detected brief changes. Tested in selected-v2. It gives Claude a direct Read path and gives Codex and Neon named targets. |
| `frames/SSS.sss.png` | **Measured** in the baseline and merged trials. **Guessed** cap for production. Save a bounded set around completed marks, important screen changes, pauses and brief reversals. Tested as a combined policy. The app can choose a different cap after measuring more recordings. |
| `recording.mp4` | **Measured** in the bare and movie-only trials. Keep the full video and microphone track. It is the source for gaps, excerpts and precise motion. Keep it even in a frame-first folder. Tested by the video-only and motion controls. |
| `transcript.txt` and `events.json` | **Measured** in selected-v2. Plain speech plus timed words, strokes, pointer positions, clicks, window changes and motion candidates. Tested in the prototype. The first-read file holds the short account, so agents do not need to parse raw coordinates. |
| `audio.m4a` | **Guessed** default. Compact standalone microphone audio for clients that can listen when the movie is too large or unnecessary. The Neon packer measured about 0.11 MB median across these eight fixtures. Tests did not show that every agent needs this file. |
| `.cache/` | **Measured** in the local prototypes. Crops, paired earlier views, grids and clips are generated on request. Tested in the prototypes. The app can delete these and regenerate them from the recording. |

Do not default to fixed two-second stills, a small OCR-style overview,
or precomputed crops. Two-second stills miss this suite’s nine-frame
glitch. Grids lose exact text. Full PNGs at capture resolution and a
native-pixel crop when needed are enough for the image sizes tested.
Keep OCR an optional search aid. Never quote its extracted strings
without checking the image.

Publish the directory and paste together. Start the README with the
current state and any frames already available. Write the movie to a
sibling temporary file and rename it into place once it is ready.
The simulated delayed-movie test measures agent behavior after the
folder appears. Swift writer and clipboard timing are unmeasured.

### First-read file

This excerpt is from the selected-v2 vague-move recording. The rest of
the timeline uses the same one-line format. The actual target words stay
in the image instead of appearing as guessed OCR labels.

```text
# Screen recording

14 seconds · 1920×1080 · index ready

Open the full-size frames for the relevant moments. Read the spoken requests in order.

## Selected frames

- 0.000s · start · frames/000.000.png
- 2.750s · completed drawing · frames/002.750.png
- 5.750s · completed drawing · frames/005.750.png
- 13.700s · end · frames/013.700.png

## Timeline

- 0.00s · Browser · Export settings
- 1.20s · speech · Can you move this thing over here?
- 2.70s · s1 · drawing ended · frames/002.750.png
- 5.70s · s2 · drawing ended · frames/005.750.png
- 6.10s · speech · Right underneath that one. Leave everything else in the same order.
```

### CLI

Prefer named targets for a marked region. An unlabelled crop should send
a path, source time, video origin and dimensions as separate metadata.
Composites can add captions. Treat image coordinates in an annotated panel
as panel coordinates. Named targets and separate metadata are proposed
production behavior. The offset itself was measured.

The tested prototype prints this help.

```text
cysms — inspect a screen recording

Usage:
  cysms show DIR [--grep TEXT]
  cysms status DIR
  cysms frame DIR SEC... [--box X,Y,W,H] [--focus] [--clean] [--compare]
  cysms grid DIR START..END [--cols N] [--rows N]
  cysms motion DIR START..END [--top N] [--strip]
  cysms clip DIR START..END [--audio]
  cysms words DIR
  cysms audio DIR

Times are seconds. Crops use native video pixels. Media commands print local
paths. Open those paths with your image, audio or video reader. If a movie
is still finalizing, use frames already listed in README.md and retry the
needed extraction when status says ready.
```

### Project skill

This exact file was installed in the selected-v2 trials. The user paste stays unchanged.

```markdown
---
name: see-my-screen
description: Read a screen recording when the user pastes "Here's my screen recording:" followed by a folder.
---
Read README.md in the recording folder first. It lists the timestamped full-size images. Open the ones that resolve the user's words, including any correction. Use the images as evidence for the user's coding request.

For a gap, run `cysms frame DIR SECONDS` and open the printed file. Add `--box X,Y,W,H` for exact small text. Add `--clean` when the pointer masks the text. Use `cysms motion DIR START..END --strip` for a brief glitch. Use `cysms grid DIR START..END` to find a timestamp. Read precise text from a full frame or crop.

The movie may still be finalizing. Use the images already present, or retry the necessary extraction once when the movie appears. Keep the recording local.
```


## How the comparison works

The agent sees only the same transcript and the path to an external recording
folder. It starts in a disposable copy of a small Fieldwork repository. That
repository implements the screens and accepts edits. Some tasks can be inferred
from code and voice alone. A right edit does not establish that the agent saw
the screen. Read order and image use are recorded separately.

The installed-skill trial creates a native project skill with a description
that matches the paste. The empty trial creates no skill. A recorded Skill
call or read of the matching skill file counts as pickup. Seeing its
description in the catalog does not count as pickup.

The Claude Agent SDK forwards default permission requests. The Codex
app-server uses on-request approvals and the workspace-write profile. The
bench simulates approval for routine local requests and counts each request.
The observed time excludes human hesitation. It includes model startup,
reading and any attempted coding. First edit, first visual read and final
time are retained separately where the reader reports them. An early edit
can be speculative.

Codex expands the pasted tilde in a disposable home. Claude uses its existing
sign-in with the project-only setting source. Its paste contains the
absolute path to the disposable external recording folder. Both use fresh
projects. The original macOS configuration stays untouched.

The readers are Claude Sonnet 5.5, Opus 5.5, Codex GPT-6.3 Astra,
GPT-6.2 Sol and Gemini Neon High through Antigravity. CLI versions are
Claude Code 2.1.352, Codex 0.179.0 and Antigravity 1.5.32.
The Antigravity client registers the recording directory with `--add-dir`
and uses the default ACP permission mode. Its configuration and sessions
live in a disposable Gemini directory. The project skill is in
`.agents/skills`, the same location as Codex.
[Antigravity ACP](https://antigravity.google/docs/ide/extensions/acp/)

GPT-6.2 Sol grades the action, answer and workspace diff from a separate
conversation with the answer key.
A row records the overall grade, separate subrequests for the two multi-edit
fixtures, and whether the patch fulfilled the request. This verifies the
evidence in the candidate outputs. A separate browser end-to-end check is
outside this matrix.

The Neon condition uses Neon's packer and CLI. The Opus condition uses the Opus
packer and Vision OCR helper. Both conditions translate the same raw capture
events into their respective schemas. They never read the answer keys.
The older Astra pairs and story formats are represented in the earlier
[pilot](pilot.md). There they tied the frame-only layout on correctness and
were slower. The [matched image probe](image-legibility.md) also found
transcription errors in a 2×2 sheet on all five readers. This makes them
poor first surfaces for exact text. Keep the grid as an on-demand navigation
tool.

Gemini CLI 0.72.0 had no configured sign-in. Antigravity is the separately signed-in Gemini client used here. Neon tested
video through Antigravity, which handles videos under an observed size
ceiling at one reduced frame per second. That is a different client. See
[the native-video probe](../../quirks/neon-native-video-limits.md).

## Image evidence

The [image-legibility study](image-legibility.md) includes 65 live reads.
Four readers read all 12 strings from the matched full 1080p chart. Neon
read 10. The 2×2 version returned 10 or 11 exact strings. The 3×3 version
returned 3–7. All five missed the build code under the pointer. All five
got it from the earlier view in the paired crop.

Both Claude readers resized the 3840×2160 test to 2576×1449. Opus missed
four strings at full 4K and got all four from pixel-preserving crops.
The Codex reader traces preserved 4K image payloads. No fixed 1920 px
ceiling was observed in those traces.

## Reproduce

See the [matrix invocation and resume steps](../../../experiments/harness/README.md).
The raw provider streams stay under the temporary run directory. The
sanitized results retain per-trial grades, tool arguments, approval counts,
usage and wall time.

## Coordinate spot check

Tested on the same 350×250 source rectangle from the first vague-move frame.
Astra and Neon returned identical pixels for an individual crop. Opus's
individual output started with a 30 px title bar. Neon's two-up output had
a 26 px top bar and a 4 px gap between panels. Cropping off the respective
bars restored pixel equality. This supports named event targets and metadata
outside the PNG on single-image commands. [Pixel test](../../quirks/screen-crop-label-offsets.md)


## Pause and resume

All 816 scheduled cells had finished and were graded by the time of the pause.
This includes 560 baseline cells, 60 merged-format stress cells, the matched
repeats, 20 delayed-movie cells and the extra Neon long-run comparisons. There
are no missing cells in that plan. The 110 deadlines are recorded results.
The image and native-movie studies also finished, with 65 and 5 rows.

There is no pending batch to resume. To revisit the same completed baseline
without rerunning saved cells, use the same private run directory:

```sh
python experiments/harness/matrix.py --run /tmp/cysms-matrix-runs --resume --jobs 4 \
  --condition bare --condition stills --condition astra-frames \
  --condition astra-files --condition astra-tool --condition neon --condition opus
```
