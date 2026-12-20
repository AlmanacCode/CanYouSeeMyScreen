# Screen Recording — rec_flicker_miss_packed

- **Duration:** 0:06.0 (6.0s) · **Video:** 1920x1080 @ 30.0 fps (0.1 MB)
- **Apps:** Unknown
- **Signals:** 1 fast flicker (m1)
- **Files:** `overview.jpg` (3x3 event-snapped scan), `recording.mp4` (< 20 MB, direct watch OK (1 fps, low-res)), `audio.m4a`, `events.json`
- **Index status:** complete

## Fused Timeline

  - **0:02.00–0:02.27** `[motion m1]` 267 ms spike (peak `2.10s`, hotspot `480,360..1440,720`)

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
