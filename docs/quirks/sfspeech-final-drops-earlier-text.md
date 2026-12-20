# SFSpeechRecognizer's final result can hold only the last sentence

A 68 s clip was fed to on-device `SFSpeechRecognizer` as fast as possible.
The result marked `isFinal` contained only the last sentence. The same clip fed
at real-time pace did not show this, and there was no one-minute cut-off on
device. This was tested on macOS 27.2.1, 2026-12-20, in `spikes/foundations/speech`
(`scripts/run.sh --fast`); see `results/long-70s.txt`.

The recognizer splits long audio into segments after pauses, and a later
result can replace the text before it (guess).

Avoid: do not trust the last callback to hold the whole transcript. Keep the
text of each segment when it settles, and join them in order. The engine
interface's `settled` words exist for this.
