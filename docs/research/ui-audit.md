# Notch, Recordings and Settings audit

Read the window and rendering paths on December 21. No input events, real
windows or user recordings were used in this pass.

## Findings from the code

* After a take, the app ordered out every notch click surface until its
  confirmation expired. The user could see “Copied” for 3.5 seconds or a
  failure notice for four seconds and clicking did nothing. The visible
  confirmation now opens the tray across its own width. Expiry of a previous
  message leaves the open menu alone. The locked recording's stop action
  remains separate.
* A hidden display skips the Metal draw. When it becomes visible again it
  now requests a fresh frame. This matters when a recording crosses displays
  and the previous screen changes to idle while hidden.
* The tray formatted the full transcript on every animation frame and every
  hover. The visible title and accessibility label now use a bounded prefix.
  The line fit uses binary search instead of measuring after removing each
  character. The copy operation still reads the full transcript.
* Still images, backgrounds and failed loads used the path alone. A new
  recording can reuse a minute-based path after a deletion. The cache now
  includes the directory and movie identity used by the archive, so an
  asynchronous completion from an old recording cannot populate the new one.
* The ink overlay waited for Metal scheduling on the main thread on each
  drawing frame. It now presents on the command buffer like the pill does.
  The platform SDK's CAMetalLayer header says nextDrawable can still block
  if all drawables are busy. This change removes the explicit scheduling
  wait. It does not establish a bound on frame time.

## Checks and limits

The native tests cover tray hit geometry, camera occlusion during motion,
confirmation states, and recording lifecycle. These are not measurements of
the time to open a live window. A physical test should click the completed
message before it expires, open both windows, switch displays while drawing
and verify that only the current display shows activity. Inspect the movie
for stale or missing strokes. Neither the exact cause of historical UI stalls
nor GPU saturation has been established by this static review.

Ran `scripts/test.sh` after the changes. All 118 tests passed. `git diff --check` reported no whitespace errors.
