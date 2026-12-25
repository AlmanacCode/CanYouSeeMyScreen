Each local minute gets a folder named yyyy-MM-dd-HHmm, then -2, -3 and so on.
The writer publishes the hidden working directory in one move after encoding.

* recording.mp4 holds H.264 video and AAC microphone audio. The drawings are in its pictures.
* overview.jpg is one sheet of the moments that matter, in order.
* README.md holds the exact words `see REC` prints: the date, what happened, the transcript and the path of
  overview.jpg. Its last line is a hash of the folder's path and the three files below. When it no longer
  matches, `see` and the app make both files again.
* data/manifest.json gives ISO 8601 start date, duration in seconds and video pixel dimensions. Optional interruption, partial and audioEndedAt fields record the stop reason, incomplete speech and final audio time.
* data/transcript.json holds text and words with start and end times. partial marks incomplete speech. When joinedDictation is true, text covers the full dictation, including speech before video capture. Only words heard by Apple during video capture are timed. Missing words never imply the full dictation occurred on screen.
* data/events.json holds pointer samples, clicks, and strokes. Each point gives a display ID, local x and y from top left and
  display width and height in logical points. Fit that rectangle centrally into
  the video canvas. All times are seconds from the chord.
  * apps, when present, lists the app in front and its window title from each time on.
  * actions, when present, lists what the person did in this app while recording. `copy` is the only one, and
    verified says whether the pasteboard held the copy afterwards.
* data/kept is an empty file. While it exists, automatic deletion skips the recording.
* data/.cache/ holds the pictures `see` was asked for, and a repaired copy of a movie with a broken clock.
* frames/ and data/index.json come from version 0.3 and earlier. Nothing makes or reads them now, except that
  deleting a recording checks the index before it takes the frames.
