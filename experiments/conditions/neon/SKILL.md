---
name: see-my-screen
description: Read screen recordings made with "Can You See My Screen?" (folders under ~/Movies/CanYouSeeMyScreen/ pasted after "Here's my screen recording:"). Use whenever the user shares a recording folder path.
---

# Reading a "Can You See My Screen?" recording

When the user pastes a path to a recording folder:

1. **Start with `README.md`** in that folder. It merges the spoken transcript with exact timestamps for windows, pointer dwells (`d1`), clicks (`c1`), drawings (`s1`), scrolls, and fast visual spikes (`m1`).
2. **Get visual context fast:**
   - If you can read video directly and `recording.mp4` is **under 20 MB**, you may open `recording.mp4` for the big picture — **but remember:** native video is 1 fps and downscaled. Never trust it for small text (`<= 14 px`) or sub-second flickers.
   - Otherwise (image-only agents, or videos `>= 20 MB`), open `overview.jpg` first. For 5-minute recordings, filter `README.md` with `cysms show <dir> --grep "<topic>"` or slice a segment with `cysms clip <dir> <from..to>`.
3. **Never read exact small text from `overview.jpg`, grids, or `recording.mp4`.** Always fetch a 1:1 native PNG with `cysms frame`:
   - Around a drawing, click, dwell, or spike: `cysms frame <dir> s1 --focus`
   - Around the cursor when the user says "this" or "there": `cysms frame <dir> @word:"<phrase>" --focus --clean`
   - `--clean` adds an unoccluded view from just before the pointer covered the text. Use it whenever reading code, IDs, or labels.
   - Batch multiple timestamps in one call: `cysms frame <dir> 1.0 23.0 30.0 --focus`
4. **For flickers, jumps, or glitches under 1 second:** Run `cysms motion <dir> <from..to> --strip` (or `cysms frame <dir> m1 --focus` if already listed in `README.md`).
5. **For comparing two moments never on screen together:** Run `cysms frame <dir> <t1> <t2> --compare` (add `--box x,y,w,h` or `--focus` to compare specific regions at 1:1 pixels in one image).
6. **Watch for spoken self-corrections** ("wait no, not that one, this one"): trust the later timestamp and stroke/dwell in `README.md`.
