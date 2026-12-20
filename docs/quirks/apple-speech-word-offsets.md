# Apple speech markers count bytes

A Swift AVSpeechSynthesizer probe for “Hello there” returned the marker for
“there” at offset 32560 with 22,050 Hz audio and four bytes per frame. Dividing
by 22,050 alone would put it at 1.48 seconds. Divide by both values to put it
at 0.37 seconds. Word marker text spans use UTF-16 indices. The builder uses
those indices to recover each word and preserves audio in a separate WAV.
