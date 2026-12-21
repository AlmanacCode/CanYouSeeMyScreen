# Candidate A · reading a recording

For evaluation only. See [the evidence and open questions](agent-reading/candidate-a.md).

Open README.md, then open its listed PNGs together. Each numbered moment gives
the words since the previous moment. Corrections stay in order. The movie has
the original screen, ink and microphone. The pointer comes from the event trace.
The brief and pictures work without a skill.

Publication renames one private folder containing the movie, a text-only brief
and data/{manifest,transcript,events}.json. Only pointer moves, clicks and
drawings enter the event trace. Older takes move each sidecar and cache into
data/ on first read or indexing. The manifest moves last so a stopped move
can resume. Only an exact duplicate plain transcript is removed.

## How pictures are picked

The [reader study](agent-reading/matrix.md) supported full frames and local
extraction. The new budget, ranking and wording are design choices. Aim for
one frame per six seconds, at least one and at most twelve. Drawings can
raise the count. Favor completed drawings, timed pointing words, sentence
ends, brief reversals and clicks followed by a change. Spread the choices
across the take. With mostly estimated times, favor pointer rests near
evenly spaced samples. A small change can escape the brightness scan.

Each picture keeps the original pixels at the top left. A hollow ring marks
the pointer. Time, moment number and nearby speech sit below the video.
A narrow crop gets extra space to the right for a readable caption. Use
`--plain` for the exact rectangle without either addition. See the
[legibility measurements](agent-reading/image-legibility.md).

## Repair

Call `try await Index.build(folder)` after writing new word times. It checks
a fingerprint of all three source files against data/index.json. The app
and CLI serialize writers. Each PNG is published atomically before the new
README replaces the old one. Obsolete timestamped frames are then removed
and the index state is committed last. Launch resumes unfinished takes
newest first. CLI reads repair on demand. Deletion awaits `Index.stop(folder)`.

## Local command

`cysms` lists recordings. REC can be a path, a library name, `.` or `latest`.
Existing paths win. Derived media stays under data/.cache/.

- `cysms REC` prints the brief.
- `cysms REC 12.5`, `cysms REC 0:12.5` or `cysms REC '#3'` prints an image path.
- Append `pointer` or `400,300,600,200` for a close-up in native video pixels.
- `cysms REC 10..14` prints a few image paths. Append `--video` for an MP4.
- `cysms REC "retry"` prints matching speech times.

## Verification

Tests use temporary folders and a silent synthetic movie. They cover migration,
late timings, removal of stale frames, launch repair, cancellation, crops,
caption canvas size, a brief flash, clip export, and the built CLI.
Release timing on this Mac over 31 separate warm subprocesses gave a median
6.50 ms for help, 7.14 ms for a six-second indexed brief and 9.16 ms for a
66-second indexed brief. The slowest brief read took 22.06 ms. These are
process wall times. They do not measure cold starts or agent response time.
