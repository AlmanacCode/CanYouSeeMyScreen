# Recording lifecycle

## What happens at release

The shortcut stops forwarding mouse input immediately. The pill stays in Finishing and the next shortcut cannot claim input. Capture seals the sample queue, stops the microphone and starts display shutdown independently of movie completion. An unresolved stream prevents another capture. A writer callback can settle only once and has an eight-second deadline. Normal quit allows twelve seconds for publication.

Only cancellation calls discard in the take state machine. A stopped writer with readable video can publish its remaining duration. An unsettled writer stays in staging because it may still change the file. Sidecar or rename errors also leave staging intact. The alert offers Show in Finder. Launch recovery checks the staging lock and decodes a frame before publishing. The separate Recording module still removes empty or recognized invalid media during recovery.

A lost microphone marks the last audio time. Dropped input or incomplete recognition marks a partial transcript. If Apple supplies the text after a Wispr failure, the pill and saved issue give the same reason. A successful fallback can finish the setup lesson.

## Movie decision

Production writes ordinary H.264 MP4. The test explicitly turns on one-second fragments for one synthetic writer. It copies the bytes before finish, recovers the copy from staging, opens both files with AVAssetReader and AVAssetImageGenerator and checks that the recovered frame index completes. This proves a recovery option for these video-only files. It does not prove compatibility in every player or with live microphone audio.

The [controlled container comparison](capture.md) measured 81, 72 and 103 ms to finish ordinary movies of 5, 60 and 300 seconds. Fragmentation took 87, 82 and 163 ms. With no evidence of equal release latency, keep ordinary MP4. A hard kill before finalization can still lose the take.

## Clipboard and Wispr

The release change count protects intervening copies. Publication prepares the new item and snapshots old representations before clearing. A failed write attempts rollback only while the cleared count is still ours. macOS provides no atomic compare-and-replace operation. Another writer can still race the check, and even rollback can fail.

The keyboard monitor routes the helper's Command-V. A candidate requires the helper PID and the owned active UUID. If Flow has already cleared the UUID, it requires the exact formatted result from that UUID and a concealed clipboard item. A new Fn-only gesture retires the candidate synchronously. One attempted pair consumes it. A timeout can continue collecting evidence for the owned row. Elapsed time never authorizes suppression. Only an intercepted helper write can authorize repair. There is no text-based polling of later clipboard contents.

Two guarantees remain unavailable. A restoration of the prior clipboard has no writer identity and can look identical to a fresh user copy. Leave it alone. The helper event itself carries no session ID. If the UUID has cleared before the row is readable, a new gesture intervenes or secure input prevents interception, a late insertion can escape. Identical concealed texts without an observed successor are also ambiguous. A per-session no-insertion interface would resolve this. See [the measured clipboard behavior](../quirks/wispr-clipboard-restore.md) and [session identity](../quirks/wispr-session-uuid.md).

## Work off the critical path

Apple preparation is cached by locale. Only Apple selection warms the microphone on Fn alone. Writer setup overlaps the screenshot. SQLite opens on a detached task and queries run on the history actor. A ready Wispr result returns immediately. The clipboard receives the published folder before the background task awaits Apple timings, aligns words, atomically rewrites the transcript and builds the index. Quitting during that task can leave an unindexed recording.

The mouse tap is disabled at idle. Empty ink clears submit no GPU work. Clearing or fading the trail shrinks the drawable pool. The sample queue releases its buffered samples, preparing writer and movie. The stream output is detached after shutdown. Hardware and framework caches remain unmeasured. The earlier 28 to 260 MB increase cannot be attributed fully by reading code. Video bitrate scales with pixel count and frame rate, retaining 8 Mb/s for 1080p at 30 fps.

## Verification

The unit suite uses fake transcription engines, a private pasteboard, temporary directories, a missing callback and generated pixels. It exercises failure retention, cancellation, publication with interruption reasons, shortcut admission, clipboard races, fallback reasons, deferred timings and fragment recovery. OS notification delivery, actual memory, end-to-end speed and the notch are checked by reading only. No app launch, real input, screen capture, microphone capture or Wispr session was used.

First live check when authorized: release a Wispr recording and immediately dictate normally into a scratch editor. Check the recording text never enters the editor and the next dictation does. Repeat with a late result. Then check a stopped-Wispr fallback, interruption playback and memory after two takes.
