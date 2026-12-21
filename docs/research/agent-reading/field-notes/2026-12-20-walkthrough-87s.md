# Field note: an agent reads an 87-second spoken UX walkthrough

**What this is.** Feedback from a coding agent that used a real recording for a
real task ("Library navigation is bad, fix it"), sent at the owner's request on
2026-12-20. Recording: `~/Movies/CanYouSeeMyScreen/2026-12-20-1949/` (87 s, 28
clicks, 26 sentences). It read the folder format and `cysms` as shipped at
commit 46d58a6, with the skill loaded. This is evidence for the design, not a
decision. Its own words are kept; only the layout is tidied.

## The job

A spoken UX walkthrough. Almost every sentence was deictic: "this shouldn't be
here", "maybe like this sidebar", "maybe it could be here", "this thing opens",
"I don't understand what this is". Every question it had was the same question:
**at the moment he said "this", what was on screen and where was the pointer?**

## What it did, in order

1. Loaded the skill, read README.md. One call.
2. Opened 7 of the 12 selected frames.
3. Found gaps, ran `cysms frame DIR T` 21 times in one shell loop with guessed
   seconds.
4. Opened 9 of those 21.

Total: 16 full 1280×720 images and 5 tool rounds before it understood the
complaint. It never opened events.json (292 KB, "too big to read blind"),
transcript.json or the mp4. It never tried grid, motion, --box or --clean.

## What worked

- The README alone was enough to plan. Duration plus one timeline of speech,
  clicks and screen changes "is the right shape".
- **The pointer ring is the most valuable thing in the product.** At 19.0 s and
  21.0 s the ring was the only evidence for which of two places he meant.
- `cysms frame DIR SECONDS` was fast and never failed.
- Transcript text was accurate enough.
- "index ready" in the first line was reassuring.

## What was not answered, or only by guessing

1. **Frames follow clicks, not speech.** 12–22 s holds four deictic sentences
   and zero frames. ~31 s (his second complaint) had no frame. 78.5 s, the one
   screen he "doesn't understand", had no frame. Meanwhile 0.000 and 4.757 were
   before he reached the screen, and 85.291 and 86.835 were another app after
   he switched to paste. 4 of 12 picks were useless; the 3 most important
   moments were missing.
2. **Speech times are estimates and sentences are long.** One line covers about
   11 seconds and two actions; another spans three clicks. It could not tie a
   "this" to an instant, so it sampled around it and inferred.
3. **Clicks have no target.** "c3 · click" says nothing. Wanted: where, what
   was under it (accessibility label if available), and what happened.
4. **Clicks with no screen change are unlabelled.** Nine clicks in 12 s with two
   screen changes: dead clicks (a UX bug signal) or tapping for emphasis? "click
   → nothing changed" as an explicit label would be a finding by itself.
5. **No app or window identity.** He switched apps at ~84.8 s; it learned that
   by opening a frame. "frontmost app: A 0–84.7 s, B 84.7–86.8 s" would let the
   picker skip the paste tail and say which app the feedback is about.
6. Still unknown: what "especially this thing, like this" (77.6 s) pointed at.

## Friction in the command

- `frame` prints a hashed cache path with no timestamp. After 21 calls it had 21
  anonymous paths and mapped them by order. Wanted: time first, then path, and
  several times in one call.
- It guessed seconds because nothing told it a cheaper way. It suspected `grid`
  was the right tool for the 12–22 s gap, but the skill's one line did not say
  what comes back. "The agent should be told about a gap, not discover it."
- Cost: 16 full frames for one 87 s take. "A labelled contact sheet first, full
  frames only on demand, would have cut it by more than half."

## What it asked for

- Several times in one call, one line each, timestamp first.
- A span returns one sheet by default, each tile stamped with its time, ring
  visible, plus the words spoken in that span as text.
- Phrase search returns every hit with time, pointer position and frame. "For a
  walkthrough, searching the deictic words is the whole job."
- Subtitle under the frame: yes. Also the last click's target and seconds since
  the last screen change in that caption.

## The one idea it would build first

A deixis pass when choosing frames. For every sentence containing this / that /
here / there / "over here" / "this thing", take the frame at the pointer's dwell
inside that sentence (or its midpoint if no dwell). On this recording that rule
alone picks 14, 19, 21, 31, 48, 62 and 78.5 s, almost exactly the set it had to
hunt for. Clicks and screen changes can stay in the timeline as text; they
rarely need their own picture.

## Smaller things

- 1280×720 from a Retina screen: sidebar text readable but soft.
- The pasted message already contains the whole transcript and the README
  repeats it, so the README's only added value is alignment, "so alignment is
  what must be right".

## Coordinator's notes (not the agent's)

- A caution against one earlier finding: the image-legibility study found small
  contact-sheet tiles produce confident misreads of small text. A sheet may be
  right for *locating* a moment and wrong for *reading* it. Both can be true.
- Its sentence-alignment complaint has a known cause: in the same evening's
  takes every word time was interpolated because Apple's timing pass was cut
  off after 400 ms. That is fixed in code, unverified on a real long take.
