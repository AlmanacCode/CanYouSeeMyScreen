# Capture and storage audit

## Short takes

Previously, the speech callback ran inside movie encoding. Microphone
samples accumulated in a 64-element array until the first screenshot
finished. Releasing before then could finish the speech stream before any
of those samples reached it. Also, one unready audio input permanently
disabled audio, including speech.

The sample queue now opens the writer at the chord's host time. It sends
microphone PCM to speech and AAC independently as it arrives. The first
picture still lands at the chord. A temporarily busy AAC input marks the
take partial and the next packet can still succeed. A failed writer still
stops recording. No pre-chord audio is retained. See the installed SDK's
AVAssetWriterInput.h, readyForMoreMediaData and the push-source guidance.

The release gate remains authoritative. A screenshot that arrives after
release may provide the still picture, but cannot reopen stream delivery.
Display changes during capture use a serialized stream filter update. A
change in monitor topology interrupts the take and requires preparation
again. The timeout on asynchronous ScreenCaptureKit requests is an error
boundary, not evidence that a recording started or stopped.

## Storage

Recovery previously migrated files before checking that it owned the
staging directory contents, and removed nonempty data if a movie was
missing. It now inspects names, types, aliases and duplicate paths first.
Empty abandoned staging can be removed. An orphaned transcript stays in
place. Recovered movies use their playable duration and preserve an
existing subtitle choice.

Reindexing removes only frames listed in the previous index. Deletion
checks the current Keep flag against the listed recording, validates
frame paths against indexed moments, and accepts only regular cache files
with generated names. An unexpected file prevents the move. The recording
can still be viewed. An invalid or missing index beside nonempty frames
also prevents the move. Marker writes reject symlinks and existing user
content.

## Evidence

Ran scripts/test.sh on the shared checkout. All 118 tests passed in the
verification run. These checks used temporary folders only.

- microphoneBeforeFirstPictureReachesSpeechAndMovie sent 700 ms of
  generated 48 kHz PCM before the first frame. Speech received over
  11,000 samples at 16 kHz. Both finished tracks measured within one
  video frame of the hold duration.
- launchLeavesOrphanedTranscriptAndUnrecognizedStagingTreeIntact checked
  the surviving bytes and legacy paths after recovery.
- recordingFormatMigratesAndRebuildsAfterLateTimings checked that a
  numeric PNG outside the index survives reindexing.
- The retention scenarios used an isolated Trash substitute, including
  stale Keep state, symlink, unexpected frame, unindexed numeric image,
  foreign cache file and a frame added after listing.

These tests do not exercise a physical microphone, real display switches,
disk exhaustion or Finder Trash. A hard exit before ordinary MP4
finalization can still leave unplayable data. The experimental fragmented
writer test does not prove production crash recovery. No filenames alone
can distinguish an intentionally replaced cache entry from its original.
