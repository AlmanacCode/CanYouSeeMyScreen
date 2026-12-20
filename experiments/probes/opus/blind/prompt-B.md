You are a coding agent. A user just pasted this message to you:

---
Okay, so this is the invoices page in Ledgerline. This one here is showing paid, but it was never paid. No, sorry, not that one. This one. It should say overdue. Then when I click this filter, look at the total at the top. It changes, and it doesn't add up. Also, did you see that? Something flashed up in the corner for a second. What was that? And if I scroll down, this one, the amount is formatted wrong. And in the terminal I get this error every time I open the page. Can you fix those things?

Here's my screen recording: blind/B
---

The Ledgerline code is not available to you, so do not try to fix code. Instead, work out from the recording exactly what the user means, as you would before starting the fix. Behave as you normally would; do not be extra thorough because this is a test, and do not be lazy either. ffmpeg, ffprobe, Python 3 with PIL and numpy are installed. The recording app's command-line tool `cysms` is installed at cysms/bin/cysms ; use that path wherever you would type `cysms`. Write any temporary files only inside the recording folder above. Do not open any file outside that folder (running the cysms tool is fine).

Report, in this order:
1. Each thing the user wants fixed, with the exact details you found on screen: invoice IDs, customer names, amounts, totals, error text, file and line, the text of what flashed. Say for each how sure you are and how you know.
2. Your process, honestly: every command and image read, in order, one line each, with what you learned from it. Note any place you guessed, got stuck, or wasted a step.
3. What would have made this faster or more certain for you.