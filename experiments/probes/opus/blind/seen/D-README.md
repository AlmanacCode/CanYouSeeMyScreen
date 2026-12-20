# Screen recording, 46 seconds

The person recorded their screen and voice to show you something. They may have drawn on the screen
to point at things. Drawings are only hints: what they say and what the screen does carry the request.

Files: `recording.mp4` (screen, drawings, pointer and voice), `overview.png` (one frame per moment, for the
story; text in it is too small to read), `data/` (word timings, drawings, pointer, clicks, keys, moments).

To read text, look at one moment at full size:

    cysms look ~/Desktop/Projects/can-you-see-my-screen/experiments/probes/opus/blind/D m2          # or a time (12.4), a drawing (s1), a click (c1), a flash (f1)
    cysms strip ~/Desktop/Projects/can-you-see-my-screen/experiments/probes/opus/blind/D 20 22      # one area over time, to catch something brief
    cysms find ~/Desktop/Projects/can-you-see-my-screen/experiments/probes/opus/blind/D "Error"     # when some text was on screen

Without cysms: `ffmpeg -ss 12.4 -i recording.mp4 -frames:v 1 frame.png`, then crop to the box given below.
Boxes are x,y,width,height in video pixels. Text marked "read by OCR" can be wrong: check the image before quoting it.

## What was said, and what happened

**m1  0.6–1.4s**  "Okay."

**m2  4.0–5.5s**  "So this one's wrong."
- 4.3s said "this" with the pointer at 367,881, on: INV-66261  Hollow Oak  Nov 26
- 5.0s drew s1 around 210,795,978,141. Under it (read by OCR): INV-66261  Hollow Oak  Nov 26  Dec 26  $13,788.53  Paid

**m3  8.6–10.0s**  "No, not that."
- 9.2s drew s2 around 230,723,951,141. Under it (read by OCR): INV-66149  Ironbark Tools  Nov 12  Dec 12  $8,365.47  Paid
- 9.5s said "that." with the pointer at 340,824, on: INV-66237  Bluebird Dental  Nov 25

**m4  10.0–10.6s**  "This."
- 10.0s said "This." with the pointer at 582,810, on: INV-66149  Ironbark Tools  Nov 12  Dec 12  $8,365.47

**m5  15.4–16.3s**  "And then this."
- 15.7s said "this." with the pointer at 1481,298

**m6  16.3–17.4s**  "Look at that number."
- 16.6s said "that" with the pointer at 534,229, on: AIl  Paid  Open  Draft
- 17.2s clicked c1 at 534,229 on: Overdue
- 17.3s small area changed at 300,40,1230,980 (x1)

**m7  28.5–29.6s**  "And this one too."
- 26.9s clicked c2 at 342,229 on: AII
- 27.0s small area changed at 300,40,1230,980 (x2)
- 28.6s said "this" with the pointer at 900,700, on: Nov 11  • $2,530.19  Paid  Dec 11
- 29.6s scrolled 756 px (x3)

**m8  35.5–36.9s**  "And this keeps happening."
- 34.6s pressed cmd+tab
- 35.0s switched to Terminal (ledgerline — npm run dev — 160×48) (x4)
- 35.6s said "this" with the pointer at 731,610, on: at forma tstatus (sre/invoices/status. ts: 23:25s

**m9  41.5–43.1s**  "Can you sort all of that out?"
- 42.5s said "that" with the pointer at 919,604, on: at renderWithHooks (node_modules/react-dom/cjs/react-dom.development.js:16305:18)

## Brief changes nobody pointed at

- **f1** 20.40–20.67s at 1490,200,400,80: Sync failed (E-7835) / Retrying in 30 s

Apps on screen: Safari → Terminal. Screen 1920×1080, 30 fps.
