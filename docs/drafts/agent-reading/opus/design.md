# What to save and what `cysms` does (Opus's design)

Written from the reader's side: what I, Claude Opus in Claude Code, actually
used when I read real test recordings. The evidence is in
[how-i-read.md](how-i-read.md). The rough prototype is
`experiments/probes/opus/cysms/` (Python plus a small Swift OCR helper. The
shipping CLI would be Swift, as decided).

## The idea in one line

**The app does the looking ahead of time and writes it down as text. The agent
spends its images only on reading.** Agents like me cannot watch video. We
waste steps working out *when* and *where*, and we misread small text without
noticing. So the folder answers when and where in plain text, and the CLI
returns one sharp crop at a time.

## The folder

```
~/Movies/CanYouSeeMyScreen/2026-12-20-0941/
  README.md        the timeline: what was said, and what happened while it was said
  recording.mp4    screen + drawings + pointer + voice (H.264, AAC)
  overview.png     one frame per moment, labelled with times: the story, not the text
  data/
    words.json     every word with start and end time
    strokes.json   each drawing: points with times
    pointer.json   pointer position, ~60 per second
    events.json    clicks, keys, scrolling, app and window switches
    moments.json   what README.md is made from, for scripts
  look/            images cysms makes on request: a cache, safe to delete
```

Sizes measured for 46 seconds at 1080p and 30 fps: video ~10 MB, `data/`
~150 KB (most of it the pointer), `overview.png` ~0.7 MB, README 4 KB. So
everything except the video is under 10% extra. No folder of frames, grids or
crops is saved ahead of time: they cost space and I would open only two or
three of them. `look/` fills only with what an agent asks for.

### README.md is the main product

With no skill installed, I `ls` the folder and read the README first. I always
did this in the tests. So the README carries:

1. **Four lines of how to read**: drawings are hints; the voice and the screen
   carry the request; text marked "read by OCR" may be wrong, so check the
   image before quoting it; and the `cysms` commands, plus the ffmpeg line to
   use without them.
2. **The timeline, grouped by sentence (a "moment")**. Under each sentence,
   in time order:
   - drawings, with their box and the text under them;
   - clicks, with the text of what was clicked;
   - for each pointing word ("this", "that", "here"), where the pointer came
     to rest after it, and the text there;
   - keys, scrolls, app switches, and screen changes.
3. **Brief changes nobody pointed at**: anything that appeared and went away
   within a second (toasts, flashes), with its box, time and text.
4. **Apps on screen**, screen size and frame rate.

The README reads like the notes a careful colleague would make while watching.
I can act on most requests from the README alone, then open one or two crops
to confirm.

### What the app records beside the video

These cost almost nothing to record and are impossible to get back later:

- **Word timings** from the transcription engine (Apple's gives them; for
  Wispr, align afterwards).
- **The pointer** as data, separately from the video. Best is to record the
  video *without* the system cursor (ScreenCaptureKit `showsCursor = false`)
  and draw it in for the user's copy. Then every frame I am given is
  pointer-free, and the problem in step 7 of my baseline goes away. The
  prototype instead searches for a nearby frame without the pointer, which
  works but is fiddly.
- **Strokes** as points with times, so the CLI knows exactly what was circled
  and when.
- **Clicks, keys, scrolls and app/window switches**, from the event tap the
  app already has for the shortcut, plus the frontmost app and window title.
  "switched to Terminal (ledgerline — npm run dev)" tells me more than any
  frame does.

### What the app works out when recording stops (`cysms prepare`)

- Screen changes, found on a small grey copy of the video with the pointer and
  strokes masked out. A change that reverts within a second is a **flash**;
  others are cuts. Measured: 0.9 s to decode 46 s at 192 px.
- OCR (Apple Vision) of each settled screen once, saved for `find`. OCR is used
  to *find* and to label, never as the quote. It misread exactly the values
  people complain about (`$897,1.13` → `58971713`).
- The README and `overview.png`.

Measured: 7.5 s for a 46 s recording in the Python prototype, most of it OCR.
The copy to the clipboard must not wait for this. The README is written a few
seconds later, so the CLI must prepare on demand if the agent arrives first.

## The CLI

Three verbs and a default. Every command prints the image path, its time, its box and the
OCR text in it. So I can often decide **not** to open the image, and when I do,
I know where I am.

| Command | What it gives | Why |
|---|---|---|
| `cysms [REC]` | the README timeline (REC defaults to the newest) | the same as reading README.md, for when the agent got a bare path |
| `cysms look REC WHEN [WHERE]` | one sharp crop at native pixels | the main tool: reading text |
| `cysms look REC A+B [WHERE]` | the same area at two or more times, stacked | "it changes", "before and after", comparing totals |
| `cysms strip REC T0 T1 [WHERE] [--every S]` | one area over a time span, each tile labelled with its time | catching something brief; watching a value change |
| `cysms find REC "TEXT"` | times and boxes where the text is on screen | "when did the error appear", "which frame shows INV-…" |

**WHEN** accepts the names the README uses: a time (`12.4`), a moment (`m3`),
a drawing (`s1`), a click (`c1`), a flash (`f1`), a change (`x1`). I copy these
straight from the README, so I never do frame arithmetic.

**WHERE** is `full`, a box `x,y,w,h`, or nothing. With nothing, the crop is
the drawing, click or pointer area that WHEN names, with some margin.

**Rules every image follows**, from the text-size probe:

- never more than 1920 px on the long side (see "Image size limit" below);
- native pixels unless that would break the first rule. If shrunk, say so on
  the image and in the output, with "narrow the box to read small text";
- a time and box label on every tile;
- if the pointer or a drawing covers the focus, add a second panel from the
  nearest clean frame, labelled "without pointer or drawing".

**What I deliberately left out:** a grid command. The decided list asks for
"a sample of frames across a range in one image". `overview.png` (one frame
per moment) and `strip` cover it. A plain time grid was the single worst
step in my baseline: no text, and it missed the flash. A full-screen
`strip --every 2` gives it to anyone who wants it, with labels.

**Audio** is not a command. I cannot hear it. Agents that can (Gemini, or
Astra if it can watch video) get the mp4 itself, which has the voice. The
transcript is in the README and `data/words.json`.

## The skill

Short, because the README carries the method:

> When a paste ends with "Here's my screen recording: PATH", read
> PATH/README.md (or run `cysms PATH`). Treat drawings and pointing as hints.
> Work out the request from what was said and what the screen did. Before you
> quote any text marked "read by OCR", open the `cysms look` image. Check what
> you conclude against the screen, not only against the README.

## Changes after using the prototype

What I changed after the tests, and why:

1. **Pointer lines now say where the pointer came to rest after the word, not
   where it was at the word.** The user says "this one" and then scrolls or
   moves. At the word itself, the pointer was on the wrong row (a blind agent
   noticed this). Now: "said 'this'; pointer then rested at 955,686
   (32.3–34.8 s), on: …".
2. **Added `look A+B`.** "It changes, and it doesn't add up" needed two crops
   of the same box. One stacked image is one call instead of two, and the two
   values sit side by side.
3. **Changes are labelled by area, not by how many pixels moved.** A filter
   that reloaded the whole table was labelled "small area changed" because
   few pixels differ. It is now "most of the screen changed".
4. **OCR caveat moved into the README's opening lines** and repeated on every
   OCR line ("read by OCR"). Both blind agents with the folder checked the
   image before quoting. One caught an OCR error (`$1.716.14`) this way.
5. **`prepare` keeps an OCR index** so `find` takes 0.2 s instead of 19 s.
6. **Images capped at 1920 px**, not 2400, after comparing with Neon's
   measured limit (see below).
7. **README and `paste.txt` paths print as `~/…`**, never a full home path.

## What surprised me

- **The folder made me more sure, not faster.** With a specific voice, the
  video-only agent and the folder agent both got everything right in about 18
  calls. The video-only agent wrote its own frame-difference script and found
  the flash. The difference was certainty: the folder agent checked every
  claim at full size and knew which row "this one" was. The video-only agent
  said "medium-high confidence" and had read nine amounts off a contact sheet.
  With a vague voice the same held, and both took twice as long. The
  video-only agent then made the worst error of all four runs: with no
  transcript, it paired sentences with the wrong moments and reported this as
  fact. The folder agent's worst friction was the tool's own OCR label naming
  the wrong row. A rerun after the pointer fix (D2) got the same five facts
  faster and with more certainty. Full table and notes: how-i-read.md, "Blind tests".
- **OCR fails on exactly the bug.** Mis-formatted numbers are what users
  complain about, and OCR "fixes" or mangles them. That changed OCR from "the
  text layer" to "the search index".
- **The pointer is the biggest occluder.** The thing the user means is the
  thing under the pointer.
- **A grid is my reflex and my worst step.** I reach for it because it is one
  command. The design has to offer something better *in the README*, or I
  will still run ffmpeg.
- **Fresh agents did not get lost.** Nobody wandered off. The risk is silent
  error, not confusion.

## Against the other two designs

Read after my own design was written and tested. Neon:
`docs/drafts/agent-reading/neon/design.md`. Astra's pilot winner:
`docs/research/agent-reading/recommendation.md`.

**Where we agree.** All three save the movie with voice and a timeline that
pairs words with clicks, strokes and screen changes. All three do the work
when recording stops, not while the agent waits. All three give native-pixel
crops on demand and treat a time grid as a finding tool, not a reading tool.
Neon's `--clean` is my "without pointer" panel. Neon's `--compare` is my
`look A+B`.

**Where mine differs.**

- *Full PNGs at change points (Astra) versus my `overview.png`.* Astra saves a
  few full-size PNGs named by time, so `ls` shows frames an agent can read
  with no shell or ffmpeg. My overview is one image of small tiles that tells
  the story but cannot be read. In the blind runs nobody read text from it;
  every agent then made its own full frames. **Astra is right; I would
  drop `overview.png` and save up to about twelve full PNGs, named by time,
  at the moments in the README.** The README would point to them by name.
- *README.md (mine, Neon's) versus timeline.txt (Astra's).* Same content. I
  keep the name README.md because I open a README unprompted; I do not open
  every `.txt` file.
- *OCR.* Mine OCRs every settled screen and prints the text in the timeline.
  Neon and Astra do not. My blind runs show both sides: `find` was useful, but
  the OCR text in timeline lines named the wrong row for agent D, and OCR
  mangles exactly the misformatted numbers users complain about. **I would
  drop OCR text from the README timeline**, keep OCR only behind `find`, and
  label pointer rests with a box, not with words.
- *Verbs.* Neon has five (`show`, `frame`, `grid`, `motion`, `clip`, with
  compare as a flag of `frame`). I have three (`look`, `strip`, `find`) plus
  the default timeline. Neon's `clip` is
  worth taking for long recordings: a short playable cut for agents that can
  watch video. Its `motion` is my `strip` with before, peak and after chosen
  for you, which is better for flashes; I would fold that into `strip f1`.
  Neon's `grid` I still would not ship as its own verb. Agents A and C made
  grids by reflex and both had to redo the work at full size.
- *Five files, no data folder (Neon).* Neon packs words, pointer, strokes and
  events into one `events.json` and adds a separate `audio.m4a`. One JSON is
  simpler than my four, and I would take it. A separate audio file only helps
  readers that can hear; I would take it too, because a 5-minute mp4 is too
  big for those readers.
- *Pointer-free frames.* Neon finds a clean twin frame before the pointer
  arrives; my prototype does the same and it is fiddly. **Both should be
  dropped** in favour of recording the screen without the system cursor and
  storing the pointer as data, so every frame is clean.
- *Index status.* Neon writes "Index status: complete" in the README, and
  Astra says the CLI must report when media is still being finished. I had
  only "prepare on demand". I would take both: the README says what is still
  running, and the CLI waits for it.

**Things I would drop from my own design, bluntly:** `overview.png`; OCR text
in the timeline; the pointer-free frame search; the guessed-box interface
(D wasted three crops aiming boxes in pixels, and D2 two more because the
label bar on `look` images shifts their coordinates. `look` should take a
named item from the timeline, such as `p3` for the third pointer rest, and any
coordinates an image shows must be video pixels).

**What I keep:** the README as the entry point (B called it the most useful
step; D, with a vague voice, had the right word-to-moment pairing only because
of it); pointer lines that report where the pointer *rests after* a word;
flashes listed in the README without being asked; `look A+B`; every command
printing time, box and path.

### Image size limit: 1920, not 2576

I measured my own limit in Claude Code: an image over about 2576 px on its
long side is shrunk to 2576 before I see it. Neon measured 1920 for itself.
The shipped CLI serves every reader, so it must use the smallest limit we
know: **1920 px on the long side**. Nothing important is lost: a full 1080p
frame is exactly 1920 wide, so a whole screen still arrives at native pixels.
Only stacked comparisons and strips are affected, and those should wrap into
more rows, not shrink. The prototype now uses 1920. If a reader is found
with a smaller limit, the number goes down again; it should be one constant,
not a choice per agent.

## Least sure of

- Whether pointer "rest" detection holds up on real, jittery hands. On
  synthetic paths it is right for the scroll case but noisy elsewhere: it
  sometimes picks a rest on the way to the drawn row.
- Whether the README is too long for a 3-minute recording. 46 s gave about 50
  lines. I would cap each moment at about 5 events and keep the rest in
  `moments.json`.
- Real recordings: everything here is synthetic. Real apps have fonts,
  animation, video playing and dark mode that will stress change detection.
