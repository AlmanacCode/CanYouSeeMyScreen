# Gemini Neon opens video directly, but sees one frame a second

Tested, by Neon on itself in the Antigravity harness. Its file-reading tool opened MP4, M4A, WAV and Opus. Video came back at exactly 1.0 frame a second and shrunk: 12 px text was misread, a 267 ms flash between samples was missed, and a 100 ms flash was missed. Files over about 20 MB returned `omitted: unavailable` (16.6 MB opened, 21.5 MB did not), so a five-minute 1080p recording cannot be opened at all. Speech inside the video was heard exactly.

This corrects the earlier belief that only Astra can watch video. Not yet tested: the Gemini CLI, which has no sign-in on this Mac.

Reproduce. `python3 experiments/probes/neon/make_test_recordings.py`, then have Neon open `probes/flicker_probe.mp4` and the two `cutoff_*.mp4` files.

Recommendation. Treat native video as a way to get the gist and the voice. Read exact text and short flashes from full-size frames.

[Neon's reading report](../drafts/agent-reading/neon/how-i-read.md)
