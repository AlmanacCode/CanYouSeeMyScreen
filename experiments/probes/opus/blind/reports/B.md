I worked out all five things from the recording and checked each one in a full-size frame, not only from the tool's text recognition. Ledgerline's code wasn't available, so nothing is fixed yet.

## 1. What the user wants fixed

**A. Wrong status on an invoice (sure).** The invoice is **INV-41506, Riverstone Ltd**, issued Nov 21, due Dec 21, **$7,851.91**. Its badge says **Paid** and the user says it should say **Overdue**.
- He first circled INV-41558, Tidewater Group ($12,744.05, Paid) at 5.0s. Then he said "No, sorry, not that one," circled the Riverstone row at 9.2s, and said "This one" with the pointer on its amount at 10.9s.
- I confirmed the green "Paid" badge in a zoomed frame at 13.0s.

**B. The Overdue filter total doesn't add up (sure about the numbers; the cause is a strong inference).**
- With **All** selected the page says "Showing 40 invoices" and "Total of shown invoices" is **$316,518.53**.
- He clicks **Overdue** at 17.2s. The address becomes `app.ledgerline.io/invoices?status=overdue`, the page says "Showing 9 invoices", and the total says **$70,099.62**.
- The 9 rows, which I read in the image, are:

| Invoice | Customer | Amount |
|---|---|---|
| INV-41548 | Delta Optics | $122.79 |
| INV-41566 | Saltmarsh Foods | $1,317.05 |
| INV-41590 | Jasper Motors | $12,758.83 |
| INV-41578 | Meridian Air | $14,088.39 |
| INV-41646 | Juniper Health | $4,190.53 |
| INV-41727 | Silverleaf Farms | $5,293.58 |
| INV-41596 | Northwind Traders | $7,576.98 |
| INV-41598 | Copperline Inc | $1,116.06 |
| INV-41842 | Wren & Co | $10,891.36 |

- These rows add up to **$57,355.57**. The gap is **$12,744.05**, which is exactly the amount of **INV-41558, Tidewater Group**. That is the row he circled first, and it shows "Paid".
- So the total seems to count Tidewater as overdue while the table leaves it out. Tidewater's real status may be overdue too. Then the bug would be in how statuses are worked out, not just in how the total is summed.
- I did not check the $316,518.53 "All" total, because he only complained about the filtered total.

**C. What flashed in the corner (sure).** A red toast appeared at the top right (around 1490,200) from about **19.93s to 20.13s**, so roughly 0.2 seconds. It said:
- **"Sync failed (E-1760)"**
- **"Retrying in 30 s"**

It appeared once, about 2.7s after he clicked Overdue. He didn't say whether he wants it fixed or explained. It probably needs both: say what is failing, and keep the message on screen long enough to read.

**D. An amount formatted wrong (sure).** After scrolling, the row is **INV-41986, Glacier Water**, Nov 25 / Dec 25, Draft. It shows **"$763,7.61"**, which is presumably $7,637.61 with the comma in the wrong place.
- At 29.9s, when he said "this one," the pointer was on that row's "Nov 25 / Dec 25 / Draft". At 32.4s it settled on the amount.
- Every other visible amount is formatted correctly. The tool read Atlas Mechanical as "$1.716.14", but the image shows "$1,716.14".

**E. The terminal error (sure).** It's in the Terminal tab "ledgerline — npm run dev", running Vite 6.2.0 on localhost:5173:
```
TypeError: Cannot read properties of undefined (reading 'currency')
    at statusFor (src/invoices/status.ts:89:21)
    at InvoiceRow (src/invoices/Row.tsx:31:9)
    at renderWithHooks (node_modules/react-dom/cjs/react-dom.development.js:16305:18)
```
The error comes from the status function, so it may be related to A and B. That is a guess until I see the code.

**Things he didn't mention:** some invoice IDs appear on two different rows: INV-41548 (Delta Optics and Acme Robotics) and INV-41758 (Velvet Coffee and Atlas Mechanical). Delta Optics is marked Overdue even though it is due Dec 26, so status isn't decided by due date alone. If the code matches status or amounts by invoice ID, that could explain A and B.

## 2. Process

1. `ls` and `cysms --help`: the folder holds README.md, overview.png, recording.mp4 and data/, and I learned the tool's commands.
2. `cat README.md` and listed data/: the timeline of what he said, his two circles, the clicks, the flash f1 at 19.9s, the switch to Terminal, and the error line. This was the most useful single step.
3. Read overview.png: got the overall story; the text was too small to read, as the README warned.
4. `cysms look m3 full` and `look 13.0 full`: the tool read all the rows, including Riverstone as Paid.
5. `look 13.0` cropped to the top row, then read the image: confirmed the "Paid" badge on INV-41506.
6. `look 21.0 full`: the Overdue view with 9 rows and $70,099.62. I added the rows in Python and got $57,355.57.
7. Read a crop of the Overdue view: confirmed the amounts and the total, but the ninth row was cut off.
8. Cropped the last two rows, plus a `strip` from 19.8s to 20.3s over the flash area. I read both: Wren & Co confirmed, and the toast text read clearly from 19.93s to 20.06s and gone by 20.13s.
9. `find "Sync failed"` and `look 32.0 full`, and checked the pointer data: the toast appeared only once; the tool read "$763,7.61"; the pointer settled on the amount at 32.4s.
10. Printed the pointer path and zoomed into rows at 32.0s, then read that image: confirmed "$763,7.61" with the pointer on it.
11. `look 39.0 full` and a crop of the full scrolled table: got the terminal text. Reading the table image showed the Atlas Mechanical problem was a misread.
12. Zoomed into the error lines and read the image: confirmed the exact error text, file and line.

Wasted steps: one `head -0` that failed and did nothing, and the pointer printout was more than I needed. I didn't get stuck. I guessed about two things: that Tidewater is the extra invoice in the total (the amounts match to the cent, so this is strong), and that the error is linked to A and B.

## 3. What would have made this faster or more certain

- A `cysms` command to scroll back through the terminal, or the dev server's log itself. Then I could see whether the error really repeats "every time I open the page"; only one copy is on screen.
- Recognised table rows as structured data for each moment. That would have made the sum check one step.
- The flash showing up in a moment's text output without asking. The README listing it already did most of this work.
- The pointer's final settled position for "this one" when he says it while scrolling. The position at the spoken word (29.9s) pointed at the date and status cells, not the amount.
