I couldn't change any code, but the recording (46 s, 1920x1080) shows four things to fix. Two items are less certain than the rest: which invoice "this one" is, and the Overdue-filter numbers, which I read off a contact sheet and not checked at full size.

## 1. What the user wants fixed

**a. An invoice shows Paid but should say Overdue.** The invoice is **INV-41506, Riverstone Ltd**: issued Nov 21, due Dec 21, **$7,851.91**, badge "Paid".
- **Medium-high confidence.** At 5.2–6.5 s the pen circles **INV-41558, Tidewater Group, $12,744.05, Paid**. That matches "No, sorry, not that one." At 9.3–10.7 s the pen circles the Riverstone row, and the cursor stays on its Paid badge from 11 to 13 s.
- **Caveat:** the screen never shows today's date, only "Tue 14:32". So I can't confirm from the screen that Dec 21 has passed.

**b. The total on the Overdue filter doesn't add up.**
- On **All**, the page shows "Showing 40 invoices" and a "Total of shown invoices" of **$316,518.53**.
- At about 17.3 s they click **Overdue**. The URL becomes `/invoices?status=overdue`, the page lists 9 invoices, and the total reads **$70,099.62**.
- The 9 rows add up to **$57,355.57**. The gap is **$12,744.05**, which is exactly Tidewater INV-41558's amount. It looks like the total counts that Paid invoice as overdue while the list leaves it out.
- **Confidence:** high on the gap, but I read the 9 row amounts from a contact sheet, not at full size.

**c. What flashed in the corner.** A red toast in the top-right corner, for about 6 frames (20.0–20.2 s): **"Sync failed (E-1760)" / "Retrying in 30 s"**.
- **High confidence.** I extracted 12 frames of that corner, enlarged them and read the text. The toast showed only on the Overdue filter in this recording.

**d. Amount formatted wrong.** **INV-41986, Glacier Water**, issued Nov 25, due Dec 25, Draft, shows **"$763,7.61"**. The comma is misplaced; it probably should be $7,637.61 or $763.71.
- **High confidence.** After scrolling (29.6–31.5 s), the cursor rests on that amount from about 32 s to 34.5 s. I confirmed the text in a full-size frame and an enlarged crop.

**e. The terminal error.** The terminal window is titled "ledgerline — npm run dev", running Vite v6.2.0 on port 5173.
```
TypeError: Cannot read properties of undefined (reading 'currency')
    at statusFor (src/invoices/status.ts:89:21)
    at InvoiceRow (src/invoices/Row.tsx:31:9)
    at renderWithHooks (node_modules/react-dom/cjs/react-dom.development.js:16305:18)
```
- **High confidence.** I read it at full size at 45.5 s. It is the only error on screen, among many `[hmr] update` lines.
- The crash is in `statusFor`, the code that works out an invoice's status. It reads a `.currency` field from something that is missing. That may be the common cause of the wrong status (a) and the wrong total (b), but I haven't verified that.

**Also seen, not raised by the user:**
- **INV-41548** appears twice, once for Delta Optics and once for Acme Robotics.
- **INV-41758** also appears twice, for Velvet Coffee and Atlas Mechanical.

## 2. My process
Earlier steps are known to me only as condensed notes, so the first part of this list is less exact than the rest.
1. `ls -la` of the recording folder: found recording.mp4. One command in this early part exited with code 1; my notes don't say which one or why.
2. `ffprobe`: 46.0 s, 30 fps, h264 video, with an AAC audio track. I never listened to the audio.
3. `ffmpeg` dumped all 1,380 frames at 480 px wide into tmp/f/.
4. A Python frame-diff script printed the time and box of each change. It gave the timeline: the filter click at 17.3 s, the flash box at 20.0 s, the return to All at 27.0 s, the scroll at 29.6 s and the terminal at 35.0 s.
5. I read some full-size frames and a contact sheet, `tmp/sheet1.png`, which I read twice; the first read didn't stick in my notes. From these I got the All total, the duplicate ID, and the two pen circles (Tidewater, then Riverstone).
6. Read `t18.png`: the Overdue filter, 9 invoices, $70,099.62.
7. Python sum of the 9 amounts: $57,355.57, a gap of $12,744.05, which equals Tidewater's amount.
8. `ffmpeg` cropped 12 frames of the top-right corner from 19.95 s into `flash.png`. Reading it gave the toast text.
9. `ffmpeg` extracted frames at 32, 34.5, 40 and 45.5 s. The 40 s frame was a wasted step; I never read it.
10. Read `s34.5.png`: Glacier Water shows "$763,7.61" with the cursor on it.
11. Python crop into `amt.png`, read to confirm the text and that the cursor stayed on that row.
12. Read `s45.5.png`: the full terminal stack trace.

Where I guessed: what "it should say overdue" relies on (I assumed the due date has passed), and the intended value for $763,7.61.

## 3. What would have made this faster or more certain
- **A transcript of the speech with timestamps.** It would tie each "this one" to a moment directly, instead of inferring it from pen circles and where the cursor rests.
- **Click and pen events with timestamps**, so I wouldn't have to reconstruct them by diffing frames.
- **Today's date on screen**, to confirm Riverstone is really overdue.
- **The terminal error copied as text**, instead of read from pixels.
- **An automatic full-size capture of short-lived elements like toasts.** I only found the 6-frame flash because the frame-diff caught it.

All scratch files are in `blind/A/tmp/`.
