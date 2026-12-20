I've worked out what each "this" points to, except one: the Ironbark Tools row looks normal on screen, so I can't tell what's wrong with it without asking. The app is Ledgerline's invoice list in Safri (`app.ledgerline.io/invoices`) and, at the end, its `npm run dev` terminal.

## 1. What the user wants fixed

**A. "So this one's wrong. No, not that. This." (4–10.6s)**
- He first circled **INV-66261 Hollow Oak** (Nov 26 / Dec 26, $13,788.53, Paid), then said "No, not that."
- He then circled **INV-66149 Ironbark Tools**: issued Nov 12, due Dec 12, **$8,365.47**, **Paid**. The pointer was on that row and it was the highlighted row.
- **Certainty:** high that the row is Ironbark Tools; low on what's wrong with it. ID, name, dates, amount and the green Paid badge all look normal, and it never shows up in the Overdue view. This is the one thing to ask him.
- The row just above it, **INV-66145 Atlas Mechanical**, has the same ID as **INV-66145 Pioneer Print**. That's a real duplicate. The ellipse's top edge crosses the Atlas row, but the pointer and the row highlight were on Ironbark.

**B. "And then this. Look at that number." (15.4–17.4s)**
- He moved the pointer up to just below the "Total of shown invoices" card, which showed **$313,856.01**. He then clicked the **Overdue** filter (17.2s).
- The view became `?status=overdue`, "Showing 5 invoices", total **$61,682.08**. He stayed on it silently for about 10 seconds.
- **The total doesn't add up.** The five rows are:
  - INV-66281 Ashford Partners: $9,390.36
  - INV-66180 Quartz Legal: $14,846.90
  - INV-66337 Tidewater Group: $1626,9.71 (assumed to be $16,269.71)
  - INV-66357 Wren & Co: $3,970.03
  - INV-66409 Glacier Water: $3,416.55
- They sum to **$47,893.55**. The gap of **$13,788.53** is exactly Hollow Oak's amount. So the Overdue total seems to include the Paid Hollow Oak invoice, which may explain why he circled it first.
- **Certainty:** medium-high that "that number" is the total card; high on the arithmetic.
- I couldn't check the All total of $313,856.01. Row 40 is never visible; the 39 rows I could read sum to $298,098.11, which implies row 40 would be $15,757.90.

**C. "And this one too." (28.5–29.6s)**
- He had just returned to All. When he said "this", the pointer was at 900,700, on the highlighted row **INV-66185 Northwind Traders** (Nov 04 / Dec 04, $8,506.82, Draft). The recording tool's summary said Jasper Motors; the image shows Northwind.
- **But:** right after speaking he scrolled 756 px without moving the pointer. The scroll stopped with **INV-66337 Tidewater Group**'s broken amount **"$1626,9.71"** exactly under the pointer, and he held it there about 3s before switching apps.
- **Certainty:** medium. My best guess is the badly formatted Tidewater amount (likely $16,269.71), because it's the only visibly broken value. The literal reading is Northwind, which looks normal.

**D. "And this keeps happening." (35–43s, in Terminal)**
- Window: `ledgerline — npm run dev — 160×48` (ledgerline@2.4.1, Vite v6.2.0). The pointer moved along these lines:
  ```
  TypeError: Cannot read properties of undefined (reading 'currency')
      at formatStatus (src/invoices/status.ts:23:15)
      at InvoiceRow (src/invoices/Row.tsx:31:9)
      at renderWithHooks (node_modules/react-dom/cjs/react-dom.development.js:16305:18)
  ```
- **Certainty:** high. The error is printed only once in the visible log, so "keeps happening" probably means it comes back on every reload. It's after six `[hmr] update /src/invoices/Summary.tsx` lines (14:33:11–14:33:51). `formatStatus` reading `currency` suggests status display and money formatting are tangled together, which could link it to C.

**"Can you sort all of that out?"** means all of the above.

**Wrong things he didn't mention:**
- **Sync error:** a red toast, **"Sync failed (E-7835) / Retrying in 30 s"**, appeared for 0.27s (20.40–20.67s) under the total card. It appeared only that once.
- **Duplicate ID:** INV-66145 is used for both Pioneer Print and Atlas Mechanical.
- **Status inconsistency:** Ashford Partners (due Dec 25) is Overdue, but many invoices due earlier are still "Open": Pioneer Print (Dec 11), Indigo Labs (Dec 11), Cedar Point (Dec 09), Riverstone Ltd (Dec 13), Copperline Inc (Dec 13), Lumen Analytics (Dec 14), Silverleaf Farms (Dec 16) and Acme Robotics (Dec 22). Today's date isn't on screen; the clock only shows "Tue 14:32".
- **Number formatting:** "$1626,9.71" is broken in both the All and Overdue views.
- **Log order:** the HMR timestamps in the terminal are out of order.

## 2. My process, in order
1. `ls` + `cysms --help`: saw the recording files and how the tool works.
2. `cat README.md`, `ls data`: got the timeline, the words, and the pointer, click and flash events.
3. Read `overview.png`: got the story (Safari list, two circles, Overdue filter, scroll, Terminal).
4. `cysms look . 10.3 full` + `transcript.txt` + `events.json`: read the full table by OCR and the click/scroll/key times; noticed the duplicate INV-66145.
5. `cysms look` on the Ironbark area: the circle is on Ironbark, but the crop cut off the amount and status.
6. ffmpeg frame at 8.0s, cropped left and right halves; the first crop also missed the status column (wasted step). The right-side crop gave the statuses; nothing visibly wrong with Ironbark.
7. `cysms look` at 15.7s on the total card, plus a strip of 9–16s. The strip box was off by a row and didn't help (wasted).
8. Read `pointer.json` for 13–17s: the pointer passed just below the total card, then went to Overdue.
9. `cysms find "Sync failed"` / `"Retrying"`, `screens.json`: the toast shows only at 20.4–20.67s.
10. `cysms look 20.5`: read the Overdue rows and the "$1626,9.71" amount.
11. Python red-pixel scan of the toast area over all frames: confirmed it appeared only once.
12. `cysms look 28.6` + an image read: the highlighted row is Northwind, not the Jasper Motors the tool reported.
13. Pointer at 27–31.6s and 34–44s, plus word timings: the pointer stayed still through the scroll, then moved across the error lines.
14. Pixel scan of row separators at x=1100: useless, because that column is the status badges (wasted).
15. `cysms look 38 full`: read the terminal by OCR.
16. `cysms look 36.0` with a guessed box: wrong area (wasted). An ffmpeg crop at 40s, enlarged 2×, gave the exact stack trace.
17. `cysms look 33.5 full`, then three frames (30.2 / 30.8 / 33.5) side by side: read rows 18–39, and saw Tidewater land under the pointer after the scroll.
18. Python sums: the Overdue total is off by exactly $13,788.53 (Hollow Oak); the All total can't be checked (row 40 never visible).
19. `cysms find "TypeError"`/`"currency"`, `screens.json` segments: the terminal didn't change from 35.2 to 46.0s.

**Guesses:** the problem with Ironbark; that "that number" means the total card; Northwind vs Tidewater for C; Tidewater's real value being $16,269.71.

## 3. What would have made this faster or more certain
- **His reason in words:** one sentence such as "Ironbark should be Unpaid" or "the overdue total is wrong" would settle A and B.
- **Row lookup from the tool:** if `cysms` reported which row was highlighted instead of guessing from coordinates, I'd have avoided the Jasper/Northwind mistake.
- **Gestures after speech:** if the timeline noted that a scroll after "this one too" ended with a new row under a still pointer, C would be clearer.
- **Full table data:** a way to read the whole table (or a recording that showed row 40) would let me check the All total.
- **Simpler boxes:** `look`/`strip` boxes in row terms, or a full-width default, would have saved three wasted crops.

Everything I made is in `blind/D/look/`; the stack trace is clearest in `f40_err.png`.
