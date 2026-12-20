# Apple speech word markers can arrive before the audio format

The first regeneration of the long fixture failed with
`ValueError: too many values to unpack (expected 3)`. Its first stdout
line was a speech marker, rather than the format line emitted by the
PCM buffer callback. Find the line labeled `format` and parse word
markers independently of where it appears. The long fixture regenerated
with 403 timed words after that change.
