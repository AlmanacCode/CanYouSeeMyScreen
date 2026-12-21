# Recording correctness audit

Reviewed Swift sources at commit `0f555a2`. Findings are ordered by impact and likelihood. The clipboard harness used a uniquely named pasteboard. Framework and Wispr timing findings below identify where live confirmation is still missing.

## Findings

### 1. A save failure can erase a finished movie

**High · read from code.** Record a take, release, and let the MP4 finish. If the volume fills while writing the transcript or event sidecar, or the final folder rename fails while the staging directory remains writable, publication throws. The catch recursively removes the staging directory, including the completed MP4. The alert gives the user no way to recover it. A quit after movie finalization but before publication also leaves a hidden take that the library never lists.

**Evidence.** `Sources/App/Coordinator.swift:198–212,225–234`, `Sources/Recording/Library.swift:24–54,60–65`.

**Fix.** Make movie completion a durable, recoverable checkpoint. Preserve a playable staged movie across sidecar and rename failures, surface its location and a retry, and discover incomplete publications on launch. Reserve recursive discard for explicit cancellation or failed media that has no recoverable output.

### 2. A fresh clipboard copy can be overwritten twice

**High · reproduced.** Release a recording and copy something while the app is still saving. Publication overwrites that copy. If Wispr was selected and succeeded, copying the same thing again right after “Copied” can also lose it. The watcher treats any string present just before publication as a Wispr-owned temporary value. It also treats matching original text as provenance, so rich clipboard items with the same plain text are vulnerable. A failing `setString` occurs after the old contents were cleared.

**Evidence.** `Sources/App/Coordinator.swift:115–118,212–219`, `Sources/App/RecordingPaste.swift:10–49`. In a temporary directory, compile a harness alongside a copy of the publisher with `swiftc RecordingPaste.swift Check.swift -o check && ./check`. On a private pasteboard, set “original”, construct `RecordingPaste`, copy a different string, call `publish(..., wispr: true)`, wait 30 ms, copy the different string again and wait 100 ms. Both independent copies were overwritten. No Wispr process was involved.

**Fix.** Publish against the clipboard state the user authorized at release after the matched Wispr transaction ends. Treat ambiguous changes as user-owned and expose an explicit Copy action for the saved take. Remove the post-publication text-matching repair task.

### 3. Locked recording saves key codes for everything you type

**High · read from code.** Start a recording, press Space, release the chord, and type in any app while the recording is locked. The monitor forwards every key-down, key-up and modifier event while its active timer exists. The trace writes raw key codes, modifier bits and timestamps into the recording folder. This is enough to reconstruct many typed sequences, independent of what appears in the video. The normal tap callback extracts key codes even before the secure-input check. The separate Wispr tap has no such check.

**Evidence.** `Sources/Shortcut/ShortcutMonitor.swift:192–198,270–285,328–336`, `Sources/App/Coordinator.swift:70–79`, `Sources/App/Trace.swift:22–31`, `Sources/Recording/Library.swift:39–41`, `Sources/Transcription/FlowPaste.swift:12–29`.

**Fix.** Keep keyboard inspection at the shortcut boundary and emit semantic gesture events only. Remove raw keyboard events from new recordings. Disable both taps across secure input and session suspension, with a recovery path that does not depend on receiving keyboard events. Whether the OS delivers any physical password keystrokes to these callbacks was not tested.

### 4. A new Fn-only dictation can lose its paste while the preceding take winds down

**High · read from code, timing unverified.** Release a Wispr-backed take and immediately start and finish another Fn-only dictation. The first take's filter can still be installed during collection, cancellation, or delayed teardown. If the new dictation's Command-V arrives inside that window, the filter swallows it based only on helper PID and key. The new dictation is a different UUID, but the event filter never checks ownership of the insertion. In the reverse direction, if the first take times out or fails its history read before the helper sends its paste, the filter goes away and the late bare transcript can land in the current editor. A fallback result does not run the Wispr clipboard watcher.

**Evidence.** `Sources/Transcription/FlowPaste.swift:10–33`, `Sources/Transcription/WisprFlow.swift:144–208`, `Sources/App/Dictation.swift:41–50`, `Sources/App/Coordinator.swift:214–215`. PID matching excludes ordinary user Command-V under the observed helper behavior.

**Fix.** Use a Wispr integration with a per-take result and no automatic insertion. Where the current integration cannot establish ownership of an insertion or tell when it is over, use local transcription instead of extending a process-wide filter.

### 5. Quit, sleep, or display changes can lose a long take

**High · read from code.** A regular Command-Q terminates directly with no application termination handler to drain capture or publish a staged movie. Sleep or session inactivity cancels the active shortcut, and changing display configuration explicitly interrupts it. Even a long take with valid media takes the discard branch and reports cancellation without an ordinary UI message. A ScreenCaptureKit stream error also stops with discard. An unplug during activity can take either route. A microphone device failure after some valid audio has arrived has a different failure mode. There is no runtime error, interruption, or device-disconnect observer for the session and the writer only checks whether any audio arrived, so a take can publish with a silent tail.

**Evidence.** `Sources/App/Tray/AppWindows.swift:51–58`, `Sources/App/main.swift:39–110`, `Sources/Shortcut/ShortcutMonitor.swift:259–267,317–325`, `Sources/App/Coordinator.swift:169–174,195–234`, `Sources/Capture/Samples.swift:53–59,109–151`, `Sources/Capture/Movie.swift:171–176`.

**Fix.** Separate explicit discard from interrupted capture. Seal and preserve playable media with an interruption notice. Hook normal application termination into the same bounded finalization path. Observe capture device failure and mark what was lost. Crash recovery for incomplete MP4s requires a media format or writer strategy that can recover partial output.

### 6. An error from stopping the stream can delete a successfully finalized movie

**High · read from code.** Release a take while the framework is stopping the display stream, or hit the eight-second stop deadline. Sample finalization runs concurrently and may complete successfully. The stop error still wins before the coordinator reaches publication, and the error path deletes the MP4. The recorder clears its stream reference and permits the next take even when a stop timeout left the OS stream state unknown.

**Evidence.** `Sources/Capture/Recorder.swift:176–189`, `Sources/Capture/CaptureDeadline.swift:22–32,61–66`, `Sources/App/Coordinator.swift:197–201,225–231`.

**Fix.** Track the writer result independently of stream shutdown. Preserve a completed movie even if shutdown failed. Keep ownership of an unresolved stream until confirmed stopped, with a clear recovery state if the framework cannot settle.

### 7. Repeated shortcuts during saving disappear without feedback

**Medium · read from code.** Release a take and press the chord again while the first is transcribing or publishing. The monitor accepts the chord and starts its active event routing. The coordinator then discards the new take and interrupts the monitor. For the short window before that asynchronous interruption, it can consume a Space or mouse drag despite taking no recording. Setup repeats the same rejection before routing to the lesson. The first take can wait for Wispr and the writer, but the coordinator requests the idle indicator as soon as the user releases. A cancel signal during this period cannot change the outcome.

**Evidence.** `Sources/Shortcut/ShortcutMonitor.swift:115–134,283–305,328–336`, `Sources/App/Coordinator.swift:36–37,83–85,115–129`, `Sources/App/Gesture.swift:12–20`, `Sources/App/Setup/SetupServices.swift:115–126`.

**Fix.** Give the shortcut router the coordinator's acceptance state before it claims input. Show the finishing state until publication and define whether cancellation is possible before that commit point.

### 8. The app can stay stuck finishing if AVAssetWriter never calls back

**Medium · suspected.** Release a take after AVAssetWriter enters finalization. If the completion callback never arrives, there is no timeout for the writer. The eight-second ScreenCaptureKit deadline cannot unblock the structured child task awaiting that continuation. Every subsequent chord is rejected. The code has no demonstrated callback-loss reproduction on this Mac.

**Evidence.** `Sources/Capture/Samples.swift:76–104`, `Sources/Capture/Recorder.swift:185–188`, `Sources/App/Coordinator.swift:83–85,197–212`.

**Fix.** Give finalization a single owner with a bounded wait and a one-shot settlement mechanism. Keep unresolved output out of the published library and retain it for recovery until its writer settles.

### 9. A partial transcript can look complete

**Medium · read from code.** Record with Apple speech, or let Wispr fail and fall back to Apple. If Apple returns some words and then errors, or times out after reporting partial words, the actor still returns those words as a successful transcript. Separately, failed audio conversion is swallowed and the stream drops chunks once its bounded buffer fills. The coordinator puts the resulting text on the clipboard as normal. A saved take with a transcript and a fallback issue only logs the issue.

**Evidence.** `Sources/Transcription/AppleSpeech.swift:80–108,121–130`, `Sources/Capture/Movie.swift:136–139`, `Sources/App/Coordinator.swift:143–149,203–219`.

**Fix.** Track audio-feed loss and final versus partial recognition explicitly. Preserve the MP4 and any partial text, with a visible transcription status and retry from recorded audio.

## Checked and found sound

- An ordinary release after startup has entered the recorder seals the sample gate, stops the mic, and waits for startup and display switching before finalization. A release before startup enters prevents it from starting. A tap timeout cancels the gesture, and active reconciliation detects missing key releases.
- SQLite opens read-only and queries formatted text for a bound session UUID. There is no “latest row” fallback or history write. Missing app, signed-out state, known history-disabled policy, schema mismatch and busy reads have explicit fallback paths. The query assumes Wispr's UUID-to-row relationship observed in the supplied harness.
- Automatic retention validates direct children, rejects symlinks and unknown contents, re-reads the current clip and uses Trash. The player grid honors the moving reservation, and retention checks the current player, selection and confirmation before each move. I found no ordinary path that targets an unrelated folder or one already playing in this app.
- Capture samples and movie mutations use a serial queue. The ScreenCaptureKit deadline continuation settles under a lock, and the speech delegate converts framework data in a nonisolated callback. I found no ordinary double-resume path in those implementations.

## Verification limits

`swift build` and `scripts/test.sh` passed in a temporary source copy. All 20 tests passed. The private-pasteboard reproduction ran separately.

No live capture, key injection, general-pasteboard mutation, or access to the real Wispr database. The supplied harness evidence covers one Wispr version and synthetic shortcuts. Physical Fn ordering, sleep and lock delivery, display and mic unplugging, permission revocation in a signed build, restart recovery after hard termination, late Wispr insertion, and live framework callback loss remain unverified.
