# The system cursor image is not a dependable playback asset

On this Mac, reading the deprecated system cursor and converting its image to TIFF took about a quarter millisecond. A controlled attempt to set arrow, I-beam and hand only returned the exact expected image for the hand. The current application's cursor is a different API and is not a global shape probe.

Reproduce with `capture-spike cursor-shape-probe`. Log position on the host clock during the recording. Use a known marker on request so the reader can still retrieve clean text. The raw MP4 with `showsCursor=false` cannot display the separate trace without a player or export step.
