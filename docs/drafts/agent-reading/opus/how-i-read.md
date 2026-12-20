# How I read a screen recording (Claude Opus 5.5 in Claude Code)

This is an honest account of what I, Claude Opus in Claude Code, do when a
person pastes a transcript and a path to a recording. It comes from real
attempts on synthetic recordings, made so that I did not know the answers in
advance. Each claim says how I know it. Probes and scripts are in
`experiments/probes/opus/`.

## What I can and cannot take in

**I cannot watch video or hear audio.** Tested: my file reader refuses
`recording.mp4` and `.wav` ("This tool cannot read binary files"). What I get
from the voice is only the transcript. Everything I get from the screen comes
from still images that I make with a shell command and then open. (Only Claude
Code was tested here. I did not test Codex or Gemini.)

**I read still images well, up to a limit.** Tested with random 8-character
codes drawn at sizes 7–22 px (`textsize/`, scored with `score.py`):

| Image I opened | Result |
|---|---|
| 1920×1080 PNG, sharp | all correct at 7 px and up, except 1 character at 9 px |
| a frame taken from a 1080p H.264 video at 6 Mbit/s | all correct except 2 characters at 9 px |
| 3840×2160 PNG | shown to me shrunk to 2576×1449. Errors at 7–9 px; correct at 10 px and up |

So, as a rule, text stays readable if it is about 10 px or more *in the image
I am shown*. Anything above about 2576 px on its long side is shrunk before I
see it. A grid of 5×5 frames from a 1080p screen shrinks 13 px text to about
3 px: I see layout and colour, but no words.

**My misreads are silent.** When text is too small, I do not say "unclear". I
give a confident wrong answer. In the text-size probe, every error came with no
hedging. In the r1 attempt, I read a flash code from a grid tile as
`E-2163`; at full size it was `E-2183`. Nothing in me flags this. The tool has
to keep text big, and it has to say when it has shrunk something.

**Each image costs context.** A 1080p frame is a few thousand tokens. In
practice I open about 6–10 images for one request before I start to economise.
That is a guess about my own habits, not a measurement.

## What I actually do, step by step

Baseline attempt on recording r1: a 46-second recording with only
`recording.mp4` in the folder, no tool and no README. It took me 17 calls:
9 shell commands and 8 image reads. Log: `readlog/r1base/`.

1. `ls` the folder and `ffprobe` the video. I always do this first.
2. **One contact sheet**: `ffmpeg -vf "fps=1/2,scale=480:-1,tile=5x5"`. This is
   my reflex because it is one command and one image. It told me the story: a
   table, two blue circles, a filter clicked, a scroll, a terminal with red
   text. It gave me **no readable text**, and it **missed the 0.25-second flash**
   completely: one frame every 2 seconds cannot catch it.
3. **Worked out times by arithmetic.** The tiles had no labels. I worked out
   "tile 4 is about 6 s" by counting. This is easy to get wrong, and an error
   sends me to the wrong frame.
4. **Cropped where the circles were** at full resolution, at times I guessed
   from the order of the sentences, since I had no word timings. The rows were
   clear.
5. **Hunted the flash.** The user said "something flashed in the corner".
   I made a 70-tile strip of the top-right corner at 10 frames a second and found
   it near 20.7 s. In that strip I misread the code (see above), so I cropped
   again at full size.
6. **Added up a column by hand** to see why the total was wrong. That was my
   own reasoning, and no tool would do it for me. I did need the rows to be
   sharp.
7. **The pointer covered the exact value** the user meant ("this one, the
   amount is formatted wrong"). The cursor sat on `$897,1.13`. I had to find an
   earlier frame from before the pointer arrived, by trial.
8. Cropped the terminal error at full size and read it.

I got all six facts right (checked against the hidden key). The costs were
guessing times, one silent misread that I caught only because I zoomed in, a
flash I would have missed if the user had not mentioned it, and trial-and-error
frame hunting.

## What this means I need

In the order they mattered to me:

1. **Times I do not have to work out.** Word-level times for the transcript,
   tied to what happened on screen: drawings, clicks, keys, app switches,
   scrolling. Almost every wasted step came from not knowing *when*.
2. **Full-size crops of the right place, made in one call.** Grids are for the
   story; reading needs native pixels. Whatever the tool gives me must stay
   under about 2500 px and keep text at 10 px or more, and must say plainly
   when it has had to shrink something.
3. **Things the eye-at-2-seconds misses**: brief flashes, toasts and
   blinking states, found by comparing frames, not by me looking.
4. **A view without the pointer and the drawing on top.** The user points
   exactly at what matters, so the pointer and the drawing cover exactly what
   matters.
5. **Text as text**, so that I can search the code for an error message or a
   label. On-screen text found by OCR (optical character recognition: software
   that reads text in images) is good for *finding* but not for *quoting*.
   Apple's Vision OCR read `$897,1.13` as `58971713` and `$12,744.05` as
   `$12.744.05`. The very thing the user complains about (bad formatting) is
   what OCR "corrects" or mangles.

## What I do with a folder versus a file

If the paste gives a **folder**, my first move is `ls`. If I see `README.md`, I
read it before anything else. I am confident of this from habit; the blind
tests below check it. If the paste gave an `.mp4`, I would go straight to
`ffprobe` and a contact sheet, and I would never find any sidecar files. So
the folder path plus a README is the right entry point when no skill is
installed.

If a skill is installed, I follow it. But the README must carry the same
essentials, because the skill may not be there.

## Blind tests with fresh agents

Five fresh Claude Opus sub-agents, one recording each, no skill installed.
Each got the user's words, "Here's my screen recording:" and a folder path,
plus a fixed brief: the Ledgerline code is not available, so work out exactly
what the user means; behave normally; report findings, every step, and what
would have helped. The folder agents were also told where `cysms` was. The
brief is in `experiments/probes/opus/blind/prompt-B.md`, the answer keys in
`blind/keys/`, the full reports in `blind/reports/`, and the README each
folder agent saw in `blind/seen/`.

Both recordings are 46 s, 1080p, 30 fps, made by `gen/make_recording.py`, on
the same synthetic screen: an invoice list, two circles (a wrong one, then the
right one), an Overdue filter whose total counts a Paid invoice, a red toast
for 0.25 s, a scroll to a misformatted amount, and a terminal stack trace.
**r2** (seed 9133) has a specific voice ("It should say overdue", "look at the
total", "something flashed"). **r3** (seed 2207, `--vague`) has the same kind
of screen with a voice that leans on it: "So this one's wrong. No, not that.
This. And then this. Look at that number. And this one too. And this keeps
happening. Can you sort all of that out?"

Scored on five facts in the key: the target row, the overdue-total gap (equal
to the decoy's amount), the toast text, the misformatted row, and the error's
function, file and line. Calls and image reads are counted from each agent's
event log; time is wall time.

| Run | Recording | Voice | Given | Calls | Image reads | Time | Facts right | Stated certainty | Silent error |
|---|---|---|---|---:|---:|---:|---|---|---|
| A | r2 | specific | folder with only `recording.mp4` | 18 | 7 | 137 s | 5/5 | medium-high on the row; high elsewhere | none in the answer; 9 amounts read off a contact sheet and not checked (they were right) |
| B | r2 | specific | folder + README + `cysms` | 19 | 8 | 117 s | 5/5 | "sure" on all five, each checked at full size | none; caught the tool's OCR misread `$1.716.14` |
| C | r3 | vague | folder with only `recording.mp4` | 30 | 14 | 266 s | 5/5 found; why the target row is wrong: unknown (asked) | high on row and error, medium-high on the number, low-medium on "keeps happening" | **mapped sentences to the wrong times**, from "Look at that number" on; said "Can you sort all of that out?" was not in the audio |
| D | r3 | vague | folder + README (before the pointer fix) + `cysms` | 32 | 11 | 244 s | 5/5 found; why the target row is wrong: unknown (asked) | high on row and error; medium on "this one too" | none in the answer; the README's OCR line named the wrong row (Jasper Motors) and D caught it in the image |
| D2 | r3 | vague | folder + README (after the pointer fix) + `cysms` | 30 | 13 | 195 s | 5/5 found; guessed the target's problem ("Paid" is wrong), and said it was a guess | sure on B, D, E; "nearly certain" on the formatted amount | none; two crops missed because `look` images add a 30 px label bar, so image pixels are not video pixels |

**A (video only, specific voice).** It dumped every frame at 480 px, wrote its
own frame-difference script, and found the 0.2 s toast that way. Then it read
a few full-size frames. It never listened to the audio: the specific words
carried it. Its one weak spot was the Overdue amounts, read off a contact
sheet and labelled as unverified.

**B (folder, specific voice).** Its first two steps were `cysms --help` and the
README. It called the README "the most useful single step". Every claim was
checked in a crop before being written down, which is the behaviour the
README's "read by OCR can be wrong" line asks for. It wanted table rows as
data, and the pointer's settled position for "this one" during a scroll; the
second became change 1 in design.md.

**C (video only, vague voice).** With no transcript it had no tool to turn
speech into text. It found seven bursts of sound and assigned the pasted
sentences to them in order. It missed that two short sentences share one
burst, so from the fourth sentence on, every sentence is paired with the next
burst's screen. It reported this as fact. It still found all five problems,
because it read the screen rather than the words, but its account of *which
words meant what* is wrong, and with a different screen that would have sent it
to the wrong place. This is the strongest evidence for saving word timings.

**D (folder, vague voice).** It had the right word times, so its mapping was
correct. But it spent more calls than C: three crops with guessed boxes missed
their target, and the README's pointer line for "this one too" (taken at the
word, read by OCR) named a row that was not under the pointer. D noticed that
the pointer stayed still while the page scrolled, and that Tidewater's broken
amount ended up under it, so it gave the right row with medium certainty.
After this run I changed pointer lines to report where the pointer comes to
rest after the word. The regenerated README now reads "said 'this'; pointer
then rested at 949,687 (32.2–33.5s), on: Nov 02 Dec 02 $162971": the right
row, with OCR again mangling the amount.

**D2 (folder, vague voice, after the fix).** Run in this pass on a fresh copy
of r3 with the regenerated README (`blind/seen/D2-README.md`). The pointer line
for "this one too" now names Tidewater, and D2 rated that item "nearly
certain" where D said "medium". It was also the only vague-voice agent to
offer a reason for the target row: the pointer rested on its "Paid" badge, so
it guessed the status is wrong, which is the intended bug, and labelled it a
guess. It was faster than D (195 s against 244 s) with a similar number of
calls. Its wasted steps came from a new defect: `look` images carry a label
bar, so coordinates read off the image are 30 px off the video.

**What the five runs say together.**

- With a specific voice, the folder did not save calls. It bought certainty:
  every fact checked rather than inferred.
- With a vague voice, both took twice as long, and nobody could know *why*
  the target row was wrong. Both said so and asked, which is right.
- The video-only agent's worst error was silent and came from the missing
  transcript, not from the pixels.
- The folder agents' worst friction came from the tool: an OCR label that
  pointed at the wrong row (fixed for D2), and boxes it had to guess in
  pixels. OCR text in the
  timeline can mislead; boxes in screen pixels are hard to aim.
