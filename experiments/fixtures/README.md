# Scripted screen recordings

These are synthetic captures of fictional operations software and a terminal.
All locations, displayed data, UI changes and voice lines are scripted.

To regenerate on macOS, install Pillow in a Python environment and run
`python experiments/fixtures/build.py`. The builder also needs `swiftc`,
FFmpeg with VideoToolbox, and the Samantha system voice. Pass fixture names
to regenerate a subset.

Every folder contains `recording.mp4`, `audio.wav`, `truth.json`, `task.md`
and `questions.json`. Truth times are seconds from the first frame. Positions
are top-left-origin pixels in the stored video. Pointer positions are sampled
at the recording frame rate. Stroke points have individual timestamps. The
stroke's end is when the user finishes drawing. Its visible-until timestamp is
when the overlay clears. Click and key records are events, and foreground
records are intervals.

Apple's synthesizer supplies word onset markers in PCM bytes. Onsets are
converted to seconds in the muxed audio. Each word interval runs to the next
onset or the end of its spoken cue. This includes any intervening silence. The
synthesizer does not supply phonetic word ends.

Do not share truth, the question keys or the fixture generator with an agent
under test. The staged condition defines the assets the agent sees.
