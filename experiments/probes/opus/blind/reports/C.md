I worked out five of the six things you point at. The one I can't pin down is what's actually wrong with the row you circled second. The app is Ledgerline in Safari (`app.ledgerline.io/invoices`), followed by the `ledgerline — npm run dev` terminal. You speak in seven short bursts, and I lined each one up with what the cursor or pen does at that moment. I had no speech-to-text tool, so I'm assuming your pasted message is what you said.

## 1. What you want fixed

| # | What you said (time) | What it points at | How sure |
|---|---|---|---|
| A | "So this one's wrong." (4.0–5.3s) then "No, not that. This." (8.6–10.4s) | The first circle (5.2–8.0s) goes around **INV-66261 Hollow Oak**: Nov 26 / Dec 26, $13,788.53, Paid. You take that back. The second circle (9.2–12.2s) goes around **INV-66149 Ironbark Tools**: Nov 12 / Dec 12, **$8,365.47**, Paid. | **High** that Ironbark Tools is the row you mean. I measured the pen marks: the second circle is centred on Ironbark's row, not on Atlas Mechanical above it. **Low** on what is wrong with it. Nothing on screen looks wrong in that row. |
| B | "And then this." (15.4–17.2s) | You click the **Overdue** filter at 17.3s and the cursor stays by the total card until about 26s. The page shows "Showing 5 invoices" and a total of **$61,682.08**. The five rows add up to **$47,893.55** (reading Tidewater's amount as $16,269.71). The difference is **exactly $13,788.53**, which is Hollow Oak's amount. So the Overdue total counts a paid invoice that the table doesn't show. | **High** on the wrong total. **Medium** that this is what "this" means: you only pointed, without saying. |
| C | "Look at that number." (28.5–29.4s) | You switch back to All, scroll (29.6–31.5s), and the cursor stops on **INV-66337 Tidewater Group**, whose amount reads **"$1626,9.71"**. The comma is in the wrong place, so it is probably $16,269.71. The same bad number shows in the Overdue view. | **Medium-high.** The other possibility is the Overdue total from B. |
| D | "And this one too." (35.5–36.7s) | In the terminal, the cursor moves onto the red error at 37–41s: `TypeError: Cannot read properties of undefined (reading 'currency')` `at formatStatus (src/invoices/status.ts:23:15)` `at InvoiceRow (src/invoices/Row.tsx:31:9)` `at renderWithHooks (node_modules/react-dom/cjs/react-dom.development.js:16305:18)` | **High.** |
| E | "And this keeps happening." (41.5–42.9s) | During this, the cursor drifts down from the error onto a block of six `[hmr] update /src/invoices/Summary.tsx` lines (14:33:11–14:33:51). Two other things also "keep happening". The red toast **"Sync failed (E-7835) — Retrying in 30 s"** appears at 20.4s, though only for about 0.3s. And the TypeError above may repeat. | **Low-medium.** My best guess is that Summary.tsx keeps reloading. The terminal doesn't change at all during this stretch, so nothing new happens while you say it. |
| — | "Can you sort all of that out?" | Not found in the audio. I'm assuming it is part of your typed message. | — |

**Other things on screen that look wrong but you didn't mention:**
- **The same invoice ID is used twice.** INV-66145 belongs to both Pioneer Print ($17,099.26, Open) and Atlas Mechanical ($5,542.78, Paid). Atlas is the row just above Ironbark, so it may be what you meant in A.
- **Overdue status doesn't match the due dates.** Ashford Partners (due Dec 25) is marked Overdue. But several Open invoices due earlier are not: Cedar Point (Dec 09), Pioneer Print (Dec 11), Indigo Labs (Dec 11), Riverstone (Dec 13), Copperline (Dec 13), Lumen (Dec 14), Silverleaf (Dec 16).
- **I couldn't check the All total.** It shows $313,856.01. The 39 rows I could read add up to $298,098.11, so the 40th row, which never came fully into view, would need to be $15,757.90.
- **The terminal's update timestamps are out of order**, for example 14:32:33, then 14:30:44, then 14:32:35.
- **The terminal is a local dev server** (`localhost:5173`, ledgerline@2.4.1, Vite 6.2.0), but the browser is on `app.ledgerline.io`. So the browser and the terminal may be running different code.
- **The sync-failed toast is gone after about 0.3s**, too quickly to read.

## 2. What I did

1. `ls` of the folder: one file, `recording.mp4`.
2. `ffprobe`: 46s, 1920x1080 at 30fps, with an audio track.
3. Checked for whisper: none installed. Extracted one frame per second into `tmp/`. Checked the audio level: there is speech.
4. Made a contact sheet of all frames and ran silence detection. That gave seven speech bursts and the rough storyline: table, two pen circles, Overdue filter, red toast, scroll, terminal.
5. Read the sheet. This was enough to plan where to zoom in.
6. Read the frames at 7s and 10s: the circles are around Hollow Oak and Ironbark. I spotted the duplicate INV-66145 here.
7. My first try at a 4-frames-per-second sheet with timestamps failed, because this ffmpeg build has no text-drawing filter. A wasted step.
8. Made the 4-frames-per-second sheet for 2–18s without timestamps and read it. Circle timing lined up with the speech.
9. Read the frame at 20s: Overdue view, $61,682.08, the toast, and "$1626,9.71".
10. Cropped and read the table, total card and toast at full resolution: confirmed "Sync failed (E-7835) / Retrying in 30 s".
11. Wrote a Python script to scan every 0.1s for red toast pixels, blue pen pixels and frame changes. This gave the exact times: circles 5.2–8.0s and 9.2–12.2s, Overdue click 17.3s, toast only 20.4–20.6s, back to All 27.0s, scroll 29.6–31.5s, terminal 35.0s. The first filter command broke on spacing and I had to redo it.
12. Read a grid of frames from 17–29.5s: where the cursor was before and after "Look at that number".
13. Read full-resolution table crops at 33s and 28.9s: cursor resting on Tidewater's amount, and the first 18 rows.
14. Read a zoom of the Atlas, Ironbark, Bluebird and Hollow Oak rows: nothing wrong in Ironbark's row.
15. Read the table mid-scroll at 30.4s to fill in the middle rows.
16. Measured where the two circles sit and added up the amounts in Python. This found the $13,788.53 match with Hollow Oak and the implied $15,757.90 for row 40.
17. Compared terminal frames at 36s and 42s: only the cursor moves.
18. Read the terminal frame at 36s. The cursor covered the react-dom line number.
19. Tracked the cursor through the terminal section and cropped the stack trace at 42s: line `16305:18`.

**Where I guessed:** I matched your words to the screen by timing alone. B, C and E are inferences. I never found anything wrong with Ironbark Tools.

## 3. What would have made this faster or more certain

- A transcript with timestamps, or a speech-to-text tool installed, so I wasn't assuming your message matches the audio.
- One word on what's wrong with Ironbark Tools, such as "it should be overdue", "wrong amount" or "wrong ID".
- Saying the number for "Look at that number", or circling it with the pen as you did in A.
- Holding the toast on screen, or scrolling to show the last row, so the "keeps happening" item and the All total could be checked.

The scratch frames, crops and scan scripts are in `blind/C/tmp/`.
