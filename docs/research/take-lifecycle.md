# Take lifecycle at the owner-requested pause

## Done and verified

- `swift build` and `scripts/test.sh` completed with zero warnings. All 21 tests passed. The new legacy test decodes an events file with a keys array and checks that encoding drops it. The existing publication test covers a locked staging directory, rename collisions and explicit discard.
- B. Source inspection found no remaining keyboard field in the recording, trace, Archive or CLI. The monitor forwards pointer input only. Both keyboard taps check secure input before extracting keys. The posted-event harness no longer relies on recorded key data.
- Before the pause, one baseline terminal capture took 302 ms from chord to first frame and 461 ms from release to publication. Load averages were 6.22, 6.21 and 6.65. There is no comparable after measurement.
- A synthetic AVAssetWriter experiment wrote 180 changing solid frames at 320 × 240 and 30 fps with HEVC. Exiting without finish left the ordinary MP4 without a moov atom. ffprobe could read 5 of 6 seconds with a one-second movieFragmentInterval. Completed files were 14,323 bytes ordinary and 16,624 bytes fragmented. The extra 2,301 bytes on this tiny video do not estimate real screen overhead. Production still uses ordinary MP4. A hard kill before finalization can lose the entire take.

## Implemented, verification incomplete

- A. Recording → sealing → durable movie → published folder. Explicit cancellation branches to discard during sealing. Stream shutdown and writer completion run independently, with one-shot deadlines. A stop timeout quarantines the stream until relaunch. Sidecar or rename failures leave staging in place. Interruption requests a normal stop with a manifest reason. Secure input seals immediately because the app can no longer reliably observe release. A display change currently gets the generic shortcut interruption reason. Quit waits up to 12 seconds. Microphone notifications mark the last audio time and leave video running.
- Launch recovery checks UUID staging directories, an exclusive lock, regular files, positive duration, a video track and image decoding at zero. It publishes usable movies with an interruption reason and reconstructs missing metadata. Missing movies and recognized invalid media are removed. Other read failures leave staging intact. Recovery, writer timeout, concurrent access, OS interruption and mic unplug still need dedicated tests.
- C. Publication prepares the item first. Repair requires the observed helper paste count, a single plain item and the bare dictation. It no longer matches arbitrary prepublication or old clipboard text. A failed system write after clearing can still lose the clipboard. A restore of the old clipboard can still replace the recording paste. The private-board regression and full live matrix remain open.
- D. The filter checks helper PID and adopted UUID, expires on an observed successor, and waits up to eight seconds after collection for a late paste. Flow can clear its UUID before inserting. A 150 ms grace period leaked A in the first experiment. The current version also checks for a concealed item when the UUID is absent. That is weaker than a positive UUID match. Four forced-timeout attempts blocked the late paste before focus was lost. The adjacent A/B proof, ten timeout runs, 22-take run and seven branches remain incomplete. The adjacent harness starts B when A returns its result. Starting B on UUID clearance alone did not reliably start B.
- E. The pill stays in finishing during publication. Shortcut admission runs before claiming input. Partial Apple results, lost speech chunks and mic loss propagate to optional transcript and manifest partial fields. Manifest also exposes interruption and audioEndedAt in seconds. Live UI, interruption playback, admission and partial-result checks remain open. No signed app verification in this pass.

## Not started

- Owner decision. Every Wispr-to-Apple fallback must visibly identify Apple and give the reason, including stopped, signed out, history unreadable, timeout or busy. Save the reason with the recording. The existing issue field retains failures, but the visible explanation is outstanding.
- Owner decision. No additional warning about Wispr sending audio to its servers is requested. People using Wispr already opted into that service.
- Dedicated lifecycle fault-injection tests and the remaining app-wide quiet-failure review are outstanding. Fragmented production writing has not been enabled.

## Changes outside assigned paths

- `Sources/App/Tray/WindowCheck.swift:51` removed only the `keys: [],` argument from the events initializer, as explicitly authorized. No other outside-path edits.
