# Screen recording, 46 seconds

The person recorded their screen and voice to show you something. They may have drawn on the screen
to point at things. Drawings are only hints: what they say and what the screen does carry the request.

Files: `recording.mp4` (screen, drawings, pointer and voice), `overview.png` (one frame per moment, for the
story; text in it is too small to read), `data/` (word timings, drawings, pointer, clicks, keys, moments).

To read text, look at one moment at full size:

    cysms look blind/D2 m2          # or a time (12.4), a drawing (s1), a click (c1), a flash (f1)
    cysms strip blind/D2 20 22      # one area over time, to catch something brief
    cysms find blind/D2 "Error"     # when some text was on screen

Without cysms: `ffmpeg -ss 12.4 -i recording.mp4 -frames:v 1 frame.png`, then crop to the box given below.
Boxes are x,y,width,height in video pixels. Text marked "read by OCR" can be wrong: check the image before quoting it.

## What was said, and what happened

**m1  0.6–1.4s**  "Okay."

**m2  4.0–5.5s**  "So this one's wrong."
- 4.3s said "this"; pointer then rested at 341,895 (4.6–5.6s), on: Willow Media  Nov 10  INV.N6167
- 5.0s drew s1 around 210,795,978,141. Under it (read by OCR): INV-66261  Hollow Oak  Nov 26  Dec 26  $13,788.53  Paid

**m3  8.6–10.0s**  "No, not that."
- 9.2s drew s2 around 230,723,951,141. Under it (read by OCR): INV-66149  Ironbark Tools  Nov 12  Dec 12  $8,365.47  Paid
- 9.5s said "that."; pointer then rested at 340,824 (9.5–9.9s), on: Bluebird Dental  Nov 25  INV:N6237

**m4  10.0–10.6s**  "This."
- 10.0s said "This."; pointer then rested at 1080,784 (10.8–11.3s), on: Dec 12  $8,365.47

**m5  15.4–16.3s**  "And then this."
- 15.7s said "this."; pointer then rested at 534,229 (16.6–17.1s), on: AII  Paid  Over  Open  Draft

**m6  16.3–17.4s**  "Look at that number."
- 16.6s said "that"; pointer then rested at 1600,150 (18.6–19.8s), on: $61,682.08
- 17.2s clicked c1 at 534,229 on: Overdue
- 17.3s most of the screen changed, 300,40,1230,980 (x1)

**m7  28.5–29.6s**  "And this one too."
- 26.9s clicked c2 at 342,229 on: AII
- 27.0s most of the screen changed, 300,40,1230,980 (x2)
- 28.6s said "this"; pointer then rested at 949,687 (32.2–33.5s), on: Nov 02  Dec 02  $162971
- 29.6s scrolled 756 px (x3)

**m8  35.5–36.9s**  "And this keeps happening."
- 34.6s pressed cmd+tab
- 35.0s switched to Terminal (ledgerline — npm run dev — 160×48) (x4)
- 35.6s said "this"; pointer then rested at 401,553 (37.4–37.7s), on: TypeError: Cannot read properties of undefined (reading 'currency")

**m9  41.5–43.1s**  "Can you sort all of that out?"
- 42.5s said "that"; pointer then rested at 957,693 (45.3–45.9s)

## Brief changes nobody pointed at

- **f1** 20.40–20.67s at 1490,200,400,80: Sync failed (E-7835) / Retrying in 30 s

Apps on screen: Safari → Terminal. Screen 1920×1080, 30 fps.
