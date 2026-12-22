# A movie can hide its own pictures behind an edit list

**What happened.** Three recordings from 2026-12-21 (1643, 1645 and 1647) say they are 0.9 seconds,
0.4 seconds and 37 hours long. They really last 35, 18 and 3 seconds. The first picture is stamped 0. All
the others are stamped with the Mac's uptime (133,462 seconds), and so are the clicks, strokes and words.

**Why players show nothing.** The movie's edit list says to play only the first 0.9 seconds. The other
1,025 pictures are still in the file.

**What does not work.** Renaming the `edts` boxes to `free` satisfies `ffprobe -ignore_editlist 1`, but not
AVFoundation: it still takes the length from the track header, and `AVAssetImageGenerator` fails with
-11832 "Cannot Open" for the later times (tested on a copy of 1643).

**What works.** `AVSampleCursor` steps through every stored sample and ignores edits. `Footage` in
`Sources/Recording` copies the compressed samples into a new movie with their times moved back to zero.
Nothing is decoded, and 35 seconds take about 0.2 seconds. Two details matter:

- Keep the first picture. The later ones are stored as changes to it.
- Move the decode times as well as the display times. Without them the writer refuses a movie whose
  pictures are stored out of order (-16364).

**How it is told apart from a microphone that stopped early.** Both have video and sound of different
lengths. Only the broken clock has a gap after the first picture that is longer than the recording itself,
and only the other one has `audioEndedAt` in its manifest.

**How to reproduce.** `aBrokenClockIsRepaired` in `Tests/ScreenTests/SeeTests.swift` writes such a movie.
