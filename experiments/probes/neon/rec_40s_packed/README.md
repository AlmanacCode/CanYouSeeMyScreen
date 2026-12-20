# Screen Recording — rec_40s_packed

- **Duration:** 0:40.0 (40.0s) · **Video:** 1920x1080 @ 30 fps (10.3 MB)
- **Apps:** Google Chrome (`Billing & Usage — ACME Cloud`), Cursor (`billing_table.tsx — acme-web`)
- **Signals:** 1 stroke (s1), 1 click (c1), 1 fast flicker (m1), 3 pointer dwell (d1, d2, d3), 1 scroll
- **Files:** `overview.jpg` (3x3 event-snapped scan), `recording.mp4` (< 20 MB, direct watch OK (1 fps, low-res)), `audio.m4a`, `events.json`
- **Index status:** complete

## Fused Timeline

- **0:00.0** `[window]` Google Chrome — `Billing & Usage — ACME Cloud`
- **0:00.6–0:05.4** `"`Hey, look at this billing dashboard. First, the badge on the left card wait no,`"`
- **0:05.4–0:10.8** `"`not the left card, the right one, API Quota, make that badge match the teal accent.`"`
  - **0:05.4–0:06.8** `[stroke s1]` region `(949,185..1085,237)`
- **0:09.2–0:12.6** `"`Also when I click refresh, did you see that quick flash up top?`"`
  - **0:09.8** `[click c1]` left-click at `(1195,66)`
  - **0:10.30–0:10.57** `[motion m1]` 267 ms spike (peak `10.37s`, hotspot `720,0..1320,120`)
- **0:12.6–0:15.8** `"`Something jumps and flashes an error for a split second.`"`
- **0:16.0–0:18.4** `"`Now let me scroll down through the invoices.`"`
  - **0:16.5–0:21.5** `[scroll]` dy=-720 at `(680,620)`
- **0:20.5–0:24.9** `"`Compare the very first invoice at the top with this overdue one near the bottom.`"`
  - **0:22.0–0:26.4** `[dwell d1]` pointer pauses at `(620,675)`
- **0:24.9–0:33.9** `"`Same amount, same merchant ID, we need to dedupe them. And over there in the code editor on line 48, this padding looks too tight next to the icon, bump it from 4 to 8.`"`
- **0:27.5** `[window]` Cursor — `billing_table.tsx — acme-web`
  - **0:29.0–0:34.4** `[dwell d2]` pointer pauses at `(1540,332)`
- **0:34.5–0:34.8** `"`Oh and`"`
- **0:34.8–0:37.7** `"`update the tiny build label down in the bottom left footer.`"`
- **0:34.8** `[window]` Google Chrome — `Billing & Usage — ACME Cloud`
  - **0:36.6–0:39.8** `[dwell d3]` pointer pauses at `(110,1050)`

## Inspect closer (`cysms`)

Do not read small text from `overview.jpg` or `recording.mp4`. Fetch 1:1 PNGs with `cysms`:

```sh
cysms frame  <dir> s1 --focus                 # sharp 1:1 crop of stroke/click/dwell/motion id
cysms frame  <dir> d3 --focus --clean         # sharp crop around pointer + clean unoccluded view
cysms frame  <dir> @word:"line 48" --focus --clean
cysms frame  <dir> 1.0 d1 --compare --focus   # one 1:1 image comparing two moments
cysms motion <dir> 9.5..11.5 --strip          # before / peak / after native strip for a flicker
cysms grid   <dir> 16..24                     # 3x3 contact sheet for any time range
cysms clip   <dir> 0..90                      # <15 MB playable clip (for long videos)
```
