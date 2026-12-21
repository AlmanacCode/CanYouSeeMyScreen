# Reading a recording

The writer publishes the movie, three JSON files, plain transcript and timeline
together. The timeline starts at “indexing”. The pointer trace stores changes
in position, display or display size. Each position holds until the next one.
Old traces still work. A background pass samples video brightness on a 120×68
grid, saves native PNGs in `frames/`, then replaces the timeline atomically.
Only the finished frame list says “index ready”. The app checks the state line,
the age of the sidecars and the presence of every listed image. On launch it
repairs unfinished takes newest first, one at a time in the background.
The CLI also repairs an unfinished index on demand. In the app, concurrent
requests share one writer per folder. Deletion calls `await Index.stop(folder)`
to cancel that writer and wait for it to finish. A moved folder stays moved.

The [comparison](agent-reading/matrix.md) tested selected frames and local
extraction together. We kept the prototype's eight images under 65 seconds
and twelve otherwise to bound PNG work and storage. These caps, the priority
order and the thresholds are estimates. Start and end get slots first, then
drawings, spoken pointing and brief reversals, clicks and other changes.
A return near the previous image within 0.6 seconds suggests a flash. Small
changes can be missed. The scan decodes sequentially and keeps only a few
small samples and the strongest events. Its cost grows with the movie.

[All five readers](agent-reading/image-legibility.md) recovered covered text
with a clear view. A hollow ring shows the pointer or event location.
The original movie has no pointer, so a clean view uses the very same time.
Drawing ink stays in the movie.

- `cysms` lists recordings. Existing paths take precedence over library names and `latest`.
- `show DIR [--grep TEXT]` reads the timeline. `status DIR` reports
  movie and index readiness separately. It decodes a small frame even if a
  missing sidecar prevents indexing.
- `words DIR` prints timed words. Some word times are estimated.
- `frame DIR TARGET...` accepts seconds or drawing, click and rest IDs.
  `--clean` removes the ring. `--box X,Y,W,H` uses native pixels from the
  top left. `--focus` crops around the pointer. `--compare` stacks times
  using the final focus area or one explicit box throughout.
- `grid DIR START..END [--cols N] [--rows N]` samples evenly.
  `motion DIR START..END [--top N] [--strip]` lists changes or shows
  before, during and after. Labels are inspection times in seconds.
  Use sheets to find a time and individual crops to read small text.
- `clip DIR START..END [--audio]` exports video or audio only.
  `audio DIR` exports the full audio. Derived files stay in `.cache/`.

**Tested locally.** `swift build` finished without warnings and `scripts/test.sh`
passed 41 tests. A silent two-second synthetic movie exercised a one-frame
reversal, old-folder indexing, repeat indexing, native crop reuse, comparison,
grid, strip and clip output. Temporary folders also exercised launch repair,
cancellation, a moved recording and the built CLI with a relative path containing
spaces, a missing frame, a missing sidecar and an unreadable movie. These tests
did not measure live capture or reader accuracy.
