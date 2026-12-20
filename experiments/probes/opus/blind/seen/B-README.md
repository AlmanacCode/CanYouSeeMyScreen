# Screen recording, 46 seconds

The person recorded their screen and voice to show you something. They may have drawn on the screen
to point at things. Drawings are only hints: what they say and what the screen does carry the request.

Files: `recording.mp4` (screen, drawings, pointer and voice), `overview.png` (one frame per moment, for the
story; text in it is too small to read), `data/` (word timings, drawings, pointer, clicks, keys, moments).

To read text, look at one moment at full size:

    cysms look ~/Desktop/Projects/can-you-see-my-screen/experiments/probes/opus/blind/B m2          # or a time (12.4), a drawing (s1), a click (c1), a flash (f1)
    cysms strip ~/Desktop/Projects/can-you-see-my-screen/experiments/probes/opus/blind/B 20 22      # one area over time, to catch something brief
    cysms find ~/Desktop/Projects/can-you-see-my-screen/experiments/probes/opus/blind/B "Error"     # when some text was on screen

Without cysms: `ffmpeg -ss 12.4 -i recording.mp4 -frames:v 1 frame.png`, then crop to the box given below.
Boxes are x,y,width,height in video pixels. Text marked "read by OCR" can be wrong: check the image before quoting it.

## What was said, and what happened

**m1  0.6–4.1s**  "Okay, so this is the invoices page in Ledgerline."
- 1.6s said "this" with the pointer at 733,316

**m2  4.0–7.1s**  "This one here is showing paid, but it was never paid."
- 4.0s said "This" with the pointer at 486,558, on: INV-41558  Tidewater Group  Nov 20  Dec 20
- 4.4s said "here" with the pointer at 340,572, on: INV-41 566  Saltmarsh Foods  Nov 14
- 5.0s drew s1 around 215,471,971,141. Under it (read by OCR): INV-41558  Tidewater Group  Nov 20  Dec 20  $12.744.05  Paid

**m3  8.6–10.9s**  "No, sorry, not that one."
- 9.2s drew s2 around 218,327,975,141. Under it (read by OCR): INV-41506  Riverstone Ltd  Nov 21  Dec 21  $7,851.91  Paid
- 10.1s said "that" with the pointer at 654,411, on: Riverstone Ltd  Nov 21  Dec 21  $7,851.91

**m4  10.9–11.7s**  "This one."
- 10.9s said "This" with the pointer at 1081,388, on: $7,851.91

**m5  12.4–13.8s**  "It should say overdue."

**m6  15.4–18.8s**  "Then when I click this filter, look at the total at the top."
- 16.3s said "this" with the pointer at 642,237, on: Paid  Overdue  Open  Draft
- 17.2s clicked c1 at 534,229 on: Overdue
- 17.3s small area changed at 300,40,1230,980 (x1)

**m7  18.8–21.0s**  "It changes, and it doesn't add up."

**m8  22.5–24.4s**  "Also, did you see that?"
- 23.8s said "that?" with the pointer at 1700,110, on: Total of shown invoices

**m9  24.4–27.0s**  "Something flashed up in the corner for a second."
- 26.9s clicked c2 at 342,229 on: AII
- 27.0s small area changed at 300,40,1230,980 (x2)

**m10  27.0–27.9s**  "What was that?"
- 27.4s said "that?" with the pointer at 450,320

**m11  28.5–32.5s**  "And if I scroll down, this one, the amount is formatted wrong."
- 29.6s scrolled 792 px (x3)
- 29.9s said "this" with the pointer at 900,700, on: Nov 25  Dec 25  Draft

**m12  35.5–39.0s**  "And in the terminal I get this error every time I open the page."
- 34.6s pressed cmd+tab
- 35.0s switched to Terminal (ledgerline — npm run dev — 160×48) (x4)
- 36.7s said "this" with the pointer at 510,570, on: TypeError: Cannot read properties of undefined (reading 'currency')

**m13  41.5–43.0s**  "Can you fix those things?"
- 42.2s said "those" with the pointer at 915,594, on: at renderWithHooks (node_modules/react-dom/cjs/react-dom.development.js:16305:18)

## Brief changes nobody pointed at

- **f1** 19.90–20.13s at 1490,200,400,80: Sync failed (E-1760) / Retrying in 30 s

Apps on screen: Safari → Terminal. Screen 1920×1080, 30 fps.
