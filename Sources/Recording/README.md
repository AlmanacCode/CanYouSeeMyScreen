Each local minute gets a folder named yyyy-MM-dd-HHmm, then -2, -3 and so on.
The writer publishes the hidden working directory in one move after encoding.

* recording.mp4 holds H.264 video and AAC microphone audio.
* README.md is the complete spoken brief. frames/ holds the captioned images it lists.
* data/index.json records the source fingerprint and numbered moments. data/.cache/ holds on-demand extractions.
* data/manifest.json gives ISO 8601 start date, duration in seconds and video pixel dimensions. Optional interruption, partial and audioEndedAt fields record the stop reason, incomplete speech and final audio time.
  subtitles is false when the words were left off the saved frames.
* data/kept is an empty file. While it exists, automatic deletion skips the recording.
* data/transcript.json holds text and words with start and end times. partial marks incomplete speech.
* data/events.json holds pointer samples, clicks, and strokes. Each point gives a display ID, local x and y from top left and
  display width and height in logical points. Fit that rectangle centrally into
  the video canvas. All times are seconds from the chord.
