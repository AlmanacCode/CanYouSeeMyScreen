# From the shortcut to the editor

## Admission and shutdown

The coordinator accepts a chord when preparation is complete, the app is staying open, the previous take is idle or published, and the recorder is available. A rejected start reports one sentence. A second chord during shutdown tells the person to wait for the previous recording. An accepted take ends with one saved, too-short, cancelled or failed report.

Release seals the audio gate, stops the pointer sampler and starts movie shutdown. The stream retires separately. The recorder becomes available again when its display stream has stopped. A normal save keeps the coordinator in the finishing phase through publication and paste confirmation.

An unlocked hold under 300 ms is a slip. A slip or cancellation closes and discards the movie, cancels speech and resets the coordinator without joining the cancelled speech task. That task owns its own sessions. Explicit cancellation still dismisses the matching Wispr UUID. A slip releases an adopted Fn session naturally. A new Fn gesture invalidates pending work for the old one. The second chord that stops a locked recording belongs to the same gesture.

**Measured with the signed development app.** Before removing the join, release to the coordinator's final log took 1,018 ms for a slip and 887 ms for cancellation. Normal silent and spoken examples took 327 and 535 ms. In three successive short holds after removal, the coordinator reset in 57, 79 and 90 ms. The display stream finished retiring at 92, 95 and 105 ms. A separate cancellation reset in 17 ms, with the recorder ready at 39 ms. One measured second chord arrived 301 ms after the first release and started successfully. These are samples from posted key events. The screen recorder still has to stop safely.

## What survives

A writer publishes the recording and sidecars by renaming a private folder. Only a requested discard removes a take in that state machine. A playable remainder can be published with a warning. An unfinished movie can be recovered at launch if enough valid data survived. Hard termination before MP4 finalization can still lose a recording.

A missing audio track takes priority over a transcription failure. Silence with working audio is normal. The notch and transcript carry the fallback reason. Later interruption and clipboard failures join the manifest after publication. The update checks folder identity and waits for stream shutdown. A failed disk write can prevent saving the warning itself.

The initial timeline estimates missing times in proportion to text length. Apple recognition runs alongside Wispr. Real word intervals replace estimates where available. A zero-duration segment has no timing information. Interpolated sentences are labelled estimated. Final word alignment and indexing happen independently of paste. Normal quit drains pending manifests for up to twelve seconds.

## Delivery and checks

See [Wispr and the clipboard](wispr-flow.md). The notch reports Pasted only after reading a changed text value containing the insertion. Copied means the combined text is on the clipboard. Saved means only the recording is confirmed.

Run `scripts/test.sh` for the state machine, missing callbacks, private pasteboard, recovery, fallback and timing checks. The signed-app exercise in `Tests/Wispr/run.sh slip` posts a 40 ms hold, then attempts another chord 300 ms after release. It requires an authorized live session. Check the take and shortcut logs for reset, availability and the next chord.
