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

## Follow-up after the fast-round review

- The monitor reconciles both tap ports on a disabled callback, each tick, resume and gesture transition. Suspension disables both. Resume restores the keyboard and only enables the mouse if a gesture is live. Secure input is checked before reading a key. A stop already handled by the coordinator releases the gesture without generating another interruption.
- The helper Command-V path uses the event PID and edge, a cached eligibility bit, a cached clipboard count and the pending key pair. It queues a main-actor task and returns. A separate observer reads the session ID off the main actor. Clipboard reads, comparison with the formatted result, verification of a concealed item and repair all run outside the callback. The cache can lag an external session change. A new Fn gesture still revokes ownership synchronously. A clipboard count alone cannot establish who restored a prior value.
- Stream teardown uses the existing eight-second deadline. On failure the retired output is detached, its stream is dropped and a replacement is prepared. If preparation fails the next start tries fresh configuration. A blocked attempt explains the next step in the notch. The writer and clipboard do not wait for teardown.
- A single post-publication update merges interruption messages received during the rename with the shutdown result. It checks the folder identity before replacing the manifest atomically. Normal termination drains that work within the existing quit budget. Indexing waits for the manifest and final word timings. A forced exit or failed disk write can still prevent a late update.
- Both outcomes clear the old take before admitting another shortcut, reporting to Setup or opening a modal alert. Setup receives a saved folder URL and copy status. It opens replay directly from that folder. When copying fails in the simulated composer, Setup proceeds to the send step without requesting an unrelated paste.

The follow-up tests exercise paused and resumed port policy, deferred helper repair on a private pasteboard, a failed stop and a missing stop callback, admission after each failure, late interruption messages on disk, and each lesson destination with and without clipboard success. The two helper tests are serialized because they exercise the same process-wide gesture. Native event delivery, stream restarts, notch rendering and modal reentrancy were reviewed in code only.

## First practice take and short holds

The reported 130 ms take ended at about the first 100 ms reconciliation tick. The previous monitor inferred an interruption whenever the required flags disappeared without a key-up. Missing flags alone cannot distinguish release from an alert taking focus. Reconciliation now emits one ordinary release through the same lesson route as key-up. A confirmed keyboard tap disable by macOS or secure-input restriction can still interrupt a take. Neither is evidence of a specific dialog.

Unlocked holds below 300 ms use the discard path. The threshold uses gesture timestamps before any writer or transcription wait. A locked take is exempt. The app does not publish a clipboard item on this path. A cancelled start can still adopt a pending Fn session for dismissal but does not request a fresh hands-free dictation.

The microphone starts on a separate queue while the first screenshot is requested. Sealing closes the audio gate immediately. If no sample has reached the movie by then, the writer records zero for the audio end time. This can happen during microphone startup, a device failure or an interruption. The reported zero cannot establish which occurred. Video can continue without audio.

The writer’s missing-audio fact takes precedence over engine errors. The saved transcript issue and notch share one action. A missing permission takes priority over a secondary transcription failure. Setup receives a typed outcome for a saved transcript, a saved movie without words, a short hold, cancellation or failure. The no-speech outcome includes the folder, copy status and reason.

Unit tests exercise the missed-release path, the nanosecond before, at and after the threshold, a short locked hold, speech permissions, missing audio, Wispr state, Apple returning empty text and the saved report variants. No live recording or input was used.
